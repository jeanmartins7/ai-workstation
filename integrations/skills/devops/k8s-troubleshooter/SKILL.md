---
name: k8s-troubleshooter
description: "Systematic Kubernetes troubleshooting, debugging and incident response with kubectl. Use this skill whenever the user mentions Kubernetes, K8s, kubectl, pods, containers, or clusters. Triggers include diagnosing CrashLoopBackOff, ImagePullBackOff, OOMKilled, or Pending pods, stuck deployment rollouts, service DNS or connectivity failures, network policies and ingress, node NotReady or DiskPressure, PVC or storage mount failures, ConfigMap/Secret/RBAC problems, performance degradation, cluster health checks, Helm release issues, production incidents, and post-incident reviews."
---

# Kubernetes Troubleshooter & Incident Response

Safety-first, deterministic workflow for diagnosing and fixing Kubernetes workloads,
networking, storage and clusters, plus a structured incident response process.

## Prerequisites

Required:
- `kubectl` installed, with an active context.
- Read access to namespaces, pods, events, services and nodes.

Optional: `jq` (finer filtering in `cluster_health.sh`), `metrics-server` (for
`kubectl top`), debug tools inside the container (`nslookup`, `getent`, `curl`,
`wget`, `ip`) for deep network tests. Without them the scripts continue with
warnings and reduced output; without `kubectl top`, use `kubectl describe` and events.

Paths below are relative to this skill's directory.

Preflight:
```bash
kubectl config current-context
kubectl auth can-i get pods -A
kubectl auth can-i get events -A
kubectl get ns
```
If preflight fails, stop and fix access or context first.

## Safety Rules for Disruptive Commands

Diagnose read-only first. Run a disruptive command only after the user confirms
the blast radius and the rollback plan:
- `kubectl delete pod ... --force --grace-period=0`
- `kubectl drain ...`
- `kubectl rollout restart ...` / `kubectl rollout undo ...`
- `kubectl debug ... --copy-to=...`
- `kubectl apply` / `kubectl edit` / `helm upgrade` / `helm rollback` in production

Snapshot before any disruptive action:
```bash
kubectl get deploy,rs,pod,svc -n <namespace> -o wide
kubectl get pod <pod-name> -n <namespace> -o yaml > before-<pod-name>.yaml
kubectl get events -n <namespace> --sort-by='.lastTimestamp' > before-events.txt
```

## Core Workflow

### 1. Gather Context
- Observed symptom, and when it started.
- What changed recently (deployments, config, infrastructure)?
- Scope: single pod, service, namespace, node, or cluster?
- Business impact (severity, see Incident Response).

### 2. Identify the Problem Layer
- **Application**: crashes, errors, bugs
- **Pod**: not starting, restarting, pending
- **Service**: connectivity, DNS
- **Node**: NotReady, resource exhaustion
- **Cluster**: control plane, API problems
- **Storage**: volume mount failures, PVC issues
- **Configuration**: ConfigMap, Secret, RBAC

### 3. Triage and Gather Diagnostics

Pick the script by scope:

| Scope | Command |
|---|---|
| Whole cluster | `./scripts/cluster_health.sh > cluster-health-$(date +%Y%m%d-%H%M%S).txt` |
| One namespace | `python3 scripts/check_namespace.py <namespace>` (`--json`, `--events 20`) |
| One pod | `python3 scripts/pod_diagnostics.py <pod-name> -n <namespace> [-o diagnostics.txt]` |
| Pod network / DNS | `./scripts/network_debug.sh [--strict] [--insecure] [namespace] <pod-name>` |

Without scripts, minimal triage:
```bash
kubectl get nodes
kubectl get pods -A --field-selector status.phase!=Running
kubectl top nodes
kubectl get events -A --sort-by='.lastTimestamp' | tail -20
```

### 4. Identify Root Cause

Load only the reference section that matches the symptom:

| Symptom / need | Open | Start at |
|---|---|---|
| End-to-end diagnosis path | `references/troubleshooting_workflow.md` | `General Debugging Workflow` |
| `Pending`, `CrashLoopBackOff`, `ImagePullBackOff` | `references/troubleshooting_workflow.md` | `Pod Lifecycle Troubleshooting` |
| Service reachability or DNS | `references/troubleshooting_workflow.md` | `Network Troubleshooting Workflow` |
| PVC / PV / StorageClass | `references/troubleshooting_workflow.md` | `Storage Troubleshooting Workflow` |
| Stuck rollout | `references/troubleshooting_workflow.md` | `Deployment and Rollout Workflow` |
| Quick symptom-to-fix lookup | `references/quick_fixes.md` | matching issue heading |
| Detailed causes, remediation and prevention (pods, nodes, networking, storage, quotas, RBAC, security) | `references/common_issues.md` | Table of Contents |
| Latency, CPU throttling, memory leaks, network or disk I/O | `references/performance_troubleshooting.md` | matching section |
| Helm release stuck, failed upgrade or rollback, values, hooks | `references/helm_troubleshooting.md` | matching section |
| Production incident | `references/incident_response.md` | severity and phases |

### 5. Apply Targeted Fixes
- Follow the remediation for the identified root cause.
- Respect the Safety Rules above; test in non-production first when possible.
- Document every action taken and keep the rollback plan ready.

### 6. Verify and Close
```bash
kubectl get pods -n <namespace> -o wide
kubectl get events -n <namespace> --sort-by='.lastTimestamp' | tail -20
kubectl rollout status deployment/<name> -n <namespace>
```
Done when user-visible behavior is healthy and no new critical warning events
appear. For production fixes, monitor 15-30 minutes for recurrence.

## Diagnostic Scripts

| Script | Purpose | Args | Output / fallback |
|---|---|---|---|
| `scripts/cluster_health.sh` | Cluster snapshot: version, nodes, pods in all namespaces, failed/pending pods, recent events, deployments, statefulsets, daemonsets, PVC/PV, component health, CrashLoopBackOff/ImagePullBackOff | `--strict`; env `K8S_REQUEST_TIMEOUT` | Sectioned report on stdout; continues on check failures and reports them in the summary and exit code |
| `scripts/check_namespace.py` | Namespace health: pods (running, pending, failed, crashlooping, image pull errors), services and endpoints, deployments, PVCs, resource quotas, events, recommendations | `<namespace>`, `--json`, `--events N` | Human-readable or JSON |
| `scripts/pod_diagnostics.py` | Deep pod dump: status, describe, YAML, events, logs per container (current and previous), node context, resource usage | `<pod-name>`, `-n/--namespace`, `-o/--output` | Stdout or file; fails fast on missing access, skips optional metrics/log blocks with a message |
| `scripts/network_debug.sh` | Pod network config, DNS setup and resolution, service endpoints, network policies, API connectivity, CoreDNS logs | `[namespace] <pod-name>` (namespace defaults to `default`), `--strict`, `--insecure` | Secure API probe by default; insecure TLS only with explicit `--insecure` |

Exit codes of `cluster_health.sh` and `network_debug.sh`:
- `0`: no check failed (warnings allowed unless `--strict`).
- `1`: a check failed, or a warning occurred with `--strict`.
- `2`: blocked precondition (no `kubectl`, no context, namespace or pod not accessible).

`network_debug.sh` reads the pod's service account token inside the pod to probe
the API server from there; the token is never printed. Use `--insecure` only when
the user explicitly accepts skipping TLS verification.

## Incident Response

For production incidents, follow `references/incident_response.md`.

Severity:
- **SEV-1** (Critical): complete outage, data loss, security breach
- **SEV-2** (High): major degradation, significant user impact
- **SEV-3** (Medium): minor impairment, workaround available
- **SEV-4** (Low): cosmetic, minimal impact

Phases: **Detection** → **Triage** → **Investigation** → **Resolution** →
**Post-Incident** (document and improve). Playbooks cover complete cluster outage,
service degradation, node failure, storage issues and security incidents.

## Example Flows

CrashLoopBackOff in `payments`:
```bash
python3 scripts/pod_diagnostics.py payments-api-7c97f95dfb-q9l7k -n payments -o payments-diagnostics.txt
kubectl logs payments-api-7c97f95dfb-q9l7k -n payments --previous --tail=100
kubectl get deploy payments-api -n payments -o yaml | grep -A 8 livenessProbe
```
Then apply the `CrashLoopBackOff` fixes in `references/quick_fixes.md`, and the
deeper causes in `references/common_issues.md` if those do not resolve it.

Service DNS or connectivity failure in `checkout`:
```bash
./scripts/network_debug.sh checkout checkout-api-75f49c9d8f-z6qtm
kubectl get svc,endpoints checkout-api -n checkout
kubectl get networkpolicies -n checkout
```
Then follow `Service Connectivity Workflow` in `references/troubleshooting_workflow.md`.

## Quick Reference Commands

Cluster:
```bash
kubectl cluster-info
kubectl get nodes
kubectl get pods -A | grep -v Running
kubectl get events -A --sort-by='.lastTimestamp' | tail -20
```

Pods:
```bash
kubectl describe pod <pod> -n <namespace>
kubectl logs <pod> -n <namespace> [--previous] [-c <container>]
kubectl get events -n <namespace> --field-selector involvedObject.name=<pod>
kubectl exec -it <pod> -n <namespace> -- /bin/sh
kubectl get pod <pod> -n <namespace> -o yaml
```

Nodes:
```bash
kubectl describe node <node>
kubectl top nodes
kubectl top pods -A
ssh <node> "systemctl status kubelet"
ssh <node> "journalctl -u kubelet -n 100"
```

Service and network:
```bash
kubectl describe svc <service> -n <namespace>
kubectl get endpoints <service> -n <namespace>
kubectl get networkpolicies -A
kubectl exec <pod> -n <namespace> -- nslookup kubernetes.default
```

Storage:
```bash
kubectl get pvc,pv -A
kubectl describe pvc <pvc> -n <namespace>
kubectl get storageclass
```

Resources and configuration:
```bash
kubectl describe resourcequota -n <namespace>
kubectl describe limitrange -n <namespace>
kubectl get rolebindings,clusterrolebindings -n <namespace>
kubectl top pod <pod> -n <namespace> --containers
```

Emergency operations (Safety Rules apply):
```bash
kubectl rollout restart deployment/<name> -n <namespace>
kubectl rollout undo deployment/<name> -n <namespace>
kubectl delete pod <pod> -n <namespace> --force --grace-period=0
kubectl cordon <node>
kubectl drain <node> --ignore-daemonsets --delete-emptydir-data
```

## Completion Criteria

- [ ] Cluster context and namespace confirmed.
- [ ] Relevant diagnostic output captured.
- [ ] Root cause identified and tied to evidence (events, logs, config, state).
- [ ] Every disruptive action preceded by a snapshot and a rollback plan.
- [ ] Verification commands show a healthy state.
- [ ] Reference used is recorded in the notes; for incidents, post-incident review scheduled.

## Related Tools

stern (multi-pod logs), kubectx/kubens, k9s, Lens, kubectl-debug,
Prometheus/Grafana, Jaeger/Zipkin.
