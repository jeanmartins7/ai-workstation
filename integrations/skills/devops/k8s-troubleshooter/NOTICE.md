# Origem e licenças

Esta skill junta duas skills de Kubernetes com o mesmo escopo:

| Origem | Commit | Licença | Arquivos |
|---|---|---|---|
| [ahmedasmar/devops-claude-skills](https://github.com/ahmedasmar/devops-claude-skills) `k8s-troubleshooter` | `1489c33ad8829a11219e423327d6b59f8339cee4` | MIT (declarada no README do repositório) | `scripts/check_namespace.py`, `references/common_issues.md`, `references/incident_response.md`, `references/performance_troubleshooting.md`, `references/helm_troubleshooting.md` |
| [akin-ozer/cc-devops-skills](https://github.com/akin-ozer/cc-devops-skills) `k8s-debug` | `276af751e659315aaf56d3ad13d7c26f4e72e28a` | Apache-2.0 (`LICENSES/Apache-2.0-akin-ozer.txt`) | `scripts/pod_diagnostics.py`, `scripts/cluster_health.sh`, `scripts/network_debug.sh`, `references/troubleshooting_workflow.md`, `references/quick_fixes.md` |

Alterações feitas no merge:

- `SKILL.md` foi reescrito a partir dos dois originais (fluxo, regras de segurança, mapa de referências e scripts).
- `references/common_issues.md` do k8s-debug foi renomeado para `references/quick_fixes.md`, para não colidir com o guia de mesmo nome do k8s-troubleshooter.
- Os testes do k8s-debug (`tests/`) não foram incluídos. Scripts e referências foram copiados sem alteração.
