# Privilégio mínimo

## Papéis prontos (pveum role list)

| Papel | Uso para o agente |
|---|---|
| `PVEAuditor` | só leitura de tudo: comece aqui |
| `PVEVMUser` | ligar/desligar, console, backup e CD-ROM dos guests do caminho |
| `PVEVMAdmin` | administração completa de guests (inclui config e remoção) |
| `PVEDatastoreUser` | alocar espaço e fazer backup em storage |
| `PVEAdmin`, `Administrator` | não use para agente |

## Papel sob medida para operação comum

```bash
pveum role add AgentOps --privs "VM.Audit VM.PowerMgmt VM.Snapshot VM.Snapshot.Rollback VM.Backup Datastore.Audit Datastore.AllocateSpace Sys.Audit"
```
Sem `VM.Allocate` (criar/remover guest), `VM.Config.*` (mudar hardware),
`Sys.Modify`, `Sys.PowerMgmt` (reiniciar nó) e `Permissions.Modify`. Acrescente
só o que o usuário pedir.

## Token de operação separado do de leitura

```bash
pveum user token add agent@pve ops --privsep 1 --comment "operação"
# O usuário precisa ter pelo menos o que o token terá:
pveum acl modify /vms --users agent@pve --roles AgentOps
pveum acl modify /storage --users agent@pve --roles AgentOps
pveum acl modify /vms --tokens 'agent@pve!ops' --roles AgentOps
pveum acl modify /storage --tokens 'agent@pve!ops' --roles AgentOps
```

Limitar a um conjunto de guests com pool:
```bash
pveum pool add agent-lab --comment "Guests que o agente pode operar"
pveum pool modify agent-lab --vms 110,111
pveum acl modify /pool/agent-lab --tokens 'agent@pve!ops' --roles AgentOps
```
(e a ACL equivalente para `--users agent@pve` no mesmo caminho).

Conferir e revogar:
```bash
pveum user permissions agent@pve --path /
pveum user token permissions agent@pve ops
pveum user token remove agent@pve ops        # revoga na hora
```

Na config, use um host por token (ex.: `pve1-ro` e `pve1-ops` apontando para o
mesmo endereço) e deixe `default` no de leitura.

## SSH sem root

```bash
# No host Proxmox, como root
useradd -m -s /bin/bash agent
install -d -m 700 -o agent -g agent /home/agent/.ssh
# Chave pública gerada na máquina do agente: ssh-keygen -t ed25519 -f ~/.ssh/proxmox_agent_ed25519
# Restrinja origem e recursos na linha do authorized_keys:
#   from="192.168.1.50",no-agent-forwarding,no-port-forwarding,no-X11-forwarding ssh-ed25519 AAAA... agent
```

Sudoers só leitura (`visudo -f /etc/sudoers.d/agent`):
```
Cmnd_Alias PVE_RO = /usr/bin/pveversion, /usr/sbin/qm list, /usr/sbin/qm status *, /usr/sbin/qm config *, \
                    /usr/sbin/pct list, /usr/sbin/pct status *, /usr/sbin/pct config *, \
                    /usr/sbin/pvesm status, /usr/sbin/zpool status *, /usr/sbin/zpool list *, /usr/sbin/zfs list *, \
                    /usr/bin/apt list --upgradable, /usr/sbin/smartctl -H *, /usr/sbin/smartctl -a *
agent ALL=(root) NOPASSWD: PVE_RO
```

Logs sem sudo: `usermod -aG systemd-journal agent` e rode `journalctl` com
`pve-ssh.sh --no-sudo`. Não ponha `journalctl` no sudoers: o pager dele
(`less`) abre um shell de root com `!sh`.
- Confira os caminhos no host (`command -v qm zpool smartctl`) antes de salvar.
- Curingas `*` aceitam qualquer argumento. Mantenha a lista só com comandos de
  leitura que não abram pager, editor ou shell.
- Nunca libere `ALL`, shells, editores, pagers (`less`, `more`, `journalctl`,
  `systemctl status`), `apt` sem subcomando fixo, `qm`/`pct` sem subcomando
  fixo, `tee`, `cp`: qualquer um deles vira root completo.
- Na config: `"ssh_user": "agent", "use_sudo": true`.
