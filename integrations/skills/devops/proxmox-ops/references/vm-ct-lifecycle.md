# VMs (qemu) e contêineres (lxc)

`<t>` = `qemu` para VM, `lxc` para contêiner. Na CLI: `qm` para VM, `pct` para CT.

## Leitura (Nível 0)

| O quê | API (`scripts/pve-api.sh GET ...`) | SSH (`scripts/pve-ssh.sh -- '...'`) |
|---|---|---|
| Todos os guests do cluster | `/cluster/resources type=vm` | `qm list`; `pct list` |
| Guests de um nó | `/nodes/<node>/<t>` | idem |
| Estado atual | `/nodes/<node>/<t>/<id>/status/current` | `qm status <id> --verbose`; `pct status <id> --verbose` |
| Config | `/nodes/<node>/<t>/<id>/config` | `qm config <id>`; `pct config <id>` |
| Config pendente (aplica no próximo boot) | `/nodes/<node>/<t>/<id>/pending` | `qm pending <id>`; `pct pending <id>` |
| IPs (VM precisa do qemu-guest-agent) | `/nodes/<node>/qemu/<id>/agent/network-get-interfaces` | `qm guest cmd <id> network-get-interfaces` |
| Interfaces do CT | `/nodes/<node>/lxc/<id>/interfaces` | `pct exec <id> -- ip -brief addr` (só se pedido) |
| Próximo VMID livre | `/cluster/nextid` | `pvesh get /cluster/nextid` |

## Energia

| Ação | Nível | API (`--write POST`) | CLI |
|---|---|---|---|
| Ligar | 1 | `/nodes/<node>/<t>/<id>/status/start` | `qm start <id>` / `pct start <id>` |
| Desligar graceful | 1 | `/nodes/<node>/<t>/<id>/status/shutdown timeout=120` | `qm shutdown <id> --timeout 120` / `pct shutdown <id> --timeout 120` |
| Reboot graceful | 2 | `/nodes/<node>/<t>/<id>/status/reboot` | `qm reboot <id>` / `pct reboot <id>` |
| Parar forçado | 2 | `/nodes/<node>/<t>/<id>/status/stop` | `qm stop <id>` / `pct stop <id>` |
| Reset (VM) | 2 | `/nodes/<node>/qemu/<id>/status/reset` | `qm reset <id>` |
| Suspender/retomar (VM) | 1 | `/nodes/<node>/qemu/<id>/status/suspend` / `resume` | `qm suspend <id>` / `qm resume <id>` |

Shutdown graceful de VM depende de ACPI ou do qemu-guest-agent. Se expirar,
mostre o estado e pergunte antes de partir para `stop`.

## Config (Nível 2)

1. Leia `config` e `pending`; mostre o valor atual e o novo.
2. Snapshot antes (`references/backup-restore.md`).
3. Aplique:
   - VM: `scripts/pve-api.sh --write PUT /nodes/<node>/qemu/<id>/config memory=8192`
     ou `qm set <id> --memory 8192`
   - CT: `scripts/pve-api.sh --write PUT /nodes/<node>/lxc/<id>/config memory=4096`
     ou `pct set <id> --memory 4096`
4. Confira `pending`: muitas mudanças só valem após reboot do guest.

Aumentar disco é irreversível no Proxmox (não encolhe):
`qm disk resize <id> scsi0 +10G` / `pct resize <id> rootfs +10G` (Nível 3 para
o tamanho; depois o SO do guest precisa expandir a partição).

## Clonar e criar (Nível 1, não afeta guests existentes)

- Clone de template: `qm clone <template-id> <novo-id> --name <nome> --full 1`.
- Criar do zero: peça ao usuário SO, CPU, RAM, disco, storage, bridge; use
  `GET /cluster/nextid` e mostre o comando completo antes de rodar.

## Migração (Nível 2)

- Pré-checagem: `GET /nodes/<node>/qemu/<id>/migrate target=<destino>` (lista
  discos locais e bloqueios).
- VM online: `--write POST /nodes/<node>/qemu/<id>/migrate target=<destino> online=1`
  (`with-local-disks=1` se houver disco local).
- CT: `--write POST /nodes/<node>/lxc/<id>/migrate target=<destino> restart=1`
  (reinicia o contêiner).
- Com HA, a migração passa pelo `ha-manager` (`references/cluster-ha.md`).

## Destruir (Nível 3)

Só com o usuário digitando o VMID, depois de backup verificado
(`references/backup-restore.md`):
`qm destroy <id> --purge 1` / `pct destroy <id> --purge 1`. `--purge` remove o
guest de jobs de backup, replicação e HA.
