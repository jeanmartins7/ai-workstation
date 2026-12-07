# Snapshots, backups e restauração

Snapshot não é backup: fica no mesmo storage e some com ele. Antes de qualquer
Nível 3, exija um backup em outro storage (de preferência PBS) e verificado.

## Snapshots

| Ação | Nível | CLI (`scripts/pve-ssh.sh -- '...'`) | API |
|---|---|---|---|
| Listar | 0 | `qm listsnapshot <id>` / `pct listsnapshot <id>` | `GET /nodes/<node>/<t>/<id>/snapshot` |
| Criar | 1 | `qm snapshot <id> <nome> --description '<motivo>'` (`--vmstate 1` inclui RAM) / `pct snapshot <id> <nome>` | `--write POST /nodes/<node>/<t>/<id>/snapshot snapname=<nome> description=<motivo>` |
| Voltar | 2 | `qm rollback <id> <nome>` / `pct rollback <id> <nome>` | `--write POST /nodes/<node>/<t>/<id>/snapshot/<nome>/rollback` |
| Apagar | 3 | `qm delsnapshot <id> <nome>` / `pct delsnapshot <id> <nome>` | `--write DELETE /nodes/<node>/<t>/<id>/snapshot/<nome>` |

- Nome do snapshot: letras, números, `_` e `-`; comece por letra
  (ex.: `pre_upgrade_20261201`).
- Rollback descarta tudo o que mudou depois do snapshot. Mostre a data dele antes.
- Snapshot depende do storage: ZFS, LVM-thin, Ceph RBD e qcow2 suportam; LVM
  comum e raw em diretório não.

## Backup (vzdump)

Listar backups (Nível 0):
```bash
scripts/pve-api.sh GET /nodes/<node>/storage/<storage>/content content=backup
scripts/pve-api.sh GET /cluster/backup          # jobs agendados
```

Criar (Nível 1):
```bash
scripts/pve-api.sh --write POST /nodes/<node>/vzdump vmid=<id> storage=<storage> mode=snapshot compress=zstd
# ou via SSH
vzdump <id> --storage <storage> --mode snapshot --compress zstd --notes-template '{{guestname}}'
```

Modos: `snapshot` (sem parar o guest), `suspend`, `stop` (mais consistente, para
o guest: Nível 2). Num PBS, `compress` é ignorado (o PBS deduplica e comprime).

Verificação mínima de um backup:
- A tarefa terminou com `exitstatus` = `OK`.
- O arquivo aparece no `content` com tamanho coerente.
- No PBS, há verify job recente ou rode a verificação pela interface do PBS.
- Teste real: restaurar num VMID novo, isolado, de vez em quando.

## Restauração

Sempre restaure num VMID **novo** primeiro (Nível 1); sobrescrever o guest
original é Nível 3.

```bash
# VM: arquivo local ou volume do PBS (volid de 'content')
qmrestore <volid-ou-arquivo> <novo-id> --storage <storage> --unique 1
# CT
pct restore <novo-id> <volid-ou-arquivo> --storage <storage> --unique 1
```

- `--unique 1` gera MACs novos: evita conflito de rede com o original.
- Antes de ligar a cópia, desconecte a rede ou mude a bridge se o original ainda
  estiver no ar (IP e hostname duplicados).
- Para sobrescrever o original (Nível 3): o guest precisa estar parado, e
  `qmrestore ... <id-original> --force 1` apaga os discos atuais.

## Proxmox Backup Server

- Storage tipo `pbs` aparece em `pvesm status`.
- Retenção e prune ficam no PBS (ou em `prune-backups` do storage). Apagar
  backup é Nível 3.
- Não mexa em datastore, namespace ou chave de criptografia do PBS sem pedido
  explícito. Sem a chave, backup criptografado é irrecuperável.
