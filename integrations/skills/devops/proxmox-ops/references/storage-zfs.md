# Storage, ZFS e discos

## Leitura (Nível 0)

```bash
scripts/pve-api.sh GET /nodes/<node>/storage                  # uso de cada storage no nó
scripts/pve-api.sh GET /storage                               # definição dos storages do cluster
scripts/pve-api.sh GET /nodes/<node>/storage/<s>/content      # volumes, ISOs, templates, backups
scripts/pve-api.sh GET /nodes/<node>/disks/list               # discos físicos, SMART resumido
scripts/pve-api.sh GET /nodes/<node>/disks/zfs                # pools ZFS
```

Por SSH (`scripts/pve-ssh.sh -- '...'`, um comando por chamada):
- `pvesm status`
- `zpool status -x` (só pools com problema), `zpool status -v <pool>`
- `zpool list -v`
- `zfs list -o name,used,avail,refer,compressratio,mountpoint`
- `zfs list -t snapshot -o name,used,creation -s creation`
- `lvs`, `vgs` (LVM-thin: olhe `Data%` e `Meta%`)
- `df -h`
- `smartctl -H /dev/<disco>` e `smartctl -a /dev/<disco>`

## Sinais de alerta

| Sinal | Significado | Próximo passo |
|---|---|---|
| `zpool status` DEGRADED / FAULTED | disco falhou ou saiu | identifique o disco por `/dev/disk/by-id`; troca é Nível 3 |
| Erros READ/WRITE/CKSUM > 0 | disco, cabo ou controladora | SMART, cabos; `zpool clear` só depois de entender a causa |
| Pool > 80% | ZFS perde desempenho | apague snapshots antigos (Nível 3) ou amplie |
| LVM-thin `Data%`/`Meta%` > 90% | ao encher, guests travam ou corrompem | pare de criar snapshots; libere espaço ou amplie |
| `local` cheio | ISOs, templates, backups antigos, logs | liste `content` e proponha o que apagar |

## Ações

| Ação | Nível |
|---|---|
| `zpool scrub <pool>` | 1 (carga de I/O; prefira fora do horário de pico) |
| `zpool clear <pool>` | 2 |
| Apagar snapshot ZFS, ISO, template ou backup | 3 |
| `zpool replace`, `zpool attach/detach`, `zpool export`, `zfs destroy` | 3 |
| Adicionar ou remover storage em `/etc/pve/storage.cfg` (`pvesm add/remove`) | 3 |

Nunca rode `zpool create`, `zpool add`, `wipefs`, `sgdisk`, `mkfs` ou
`dd` em disco sem o usuário pedir e confirmar o caminho `/dev/disk/by-id/...`
exato. `zpool add` de um disco solto num pool não tem volta.
