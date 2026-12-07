# Sintomas comuns

## Guest não liga

1. Log da tarefa que falhou: `GET /cluster/tasks` e depois `/nodes/<node>/tasks/<UPID>/log`.
2. Causas frequentes:
   - `TASK ERROR: ... is locked (backup|snapshot|migrate)`: veja se ainda há tarefa
     rodando; se não houver, `qm unlock <id>` / `pct unlock <id>` (Nível 2).
   - Storage indisponível ou cheio: `pvesm status` (`references/storage-zfs.md`).
   - Memória insuficiente no nó: `GET /nodes/<node>/status` (campo `memory`).
   - PCI passthrough: dispositivo em uso ou IOMMU desligado
     (`dmesg | grep -i -e DMAR -e IOMMU`).
   - CT: `pct start <id> --debug` mostra o erro do LXC (Nível 1).

## Interface web ou API fora do ar

```bash
scripts/pve-ssh.sh --no-sudo -- 'systemctl status pveproxy pvedaemon pve-cluster --no-pager'
scripts/pve-ssh.sh --no-sudo -- 'journalctl -u pveproxy -u pvedaemon --since "30 min ago" --no-pager'
```
- `pve-cluster` parado deixa `/etc/pve` vazio: veja `journalctl -u pve-cluster`.
- Certificado expirado ou trocado: `pvenode cert info`. Renovar
  (`pvecm updatecerts --force`) é Nível 2: gera um certificado novo para o nó, assinado pela mesma CA do cluster.
- Reiniciar `pveproxy`/`pvedaemon` (Nível 1) não afeta guests.

## Nó lento ou instável

```bash
scripts/pve-api.sh GET /nodes/<node>/rrddata timeframe=hour
scripts/pve-ssh.sh -- 'pvesh get /nodes/<node>/status'
scripts/pve-ssh.sh -- 'top -b -n 1 -o %CPU'
scripts/pve-ssh.sh -- 'zpool iostat -v 5 3'
scripts/pve-ssh.sh -- 'arc_summary -s arc'
```
- IO delay alto: disco lento, scrub ou resilver rodando, backup em andamento.
- ZFS ARC usa RAM do host por design; limite em `/etc/modprobe.d/zfs.conf`
  (`zfs_arc_max`) é mudança de Nível 2 e exige reboot ou ajuste em runtime.
- Swap alto no host: guests com memória demais para o nó, ou ballooning.

## Rede do guest

- Bridge e VLAN do guest: `qm config <id>` (linhas `net*`).
- Bridges do nó: `GET /nodes/<node>/network`.
- Firewall: `GET /nodes/<node>/<t>/<id>/firewall/options` e `.../firewall/rules`;
  log em `GET /nodes/<node>/<t>/<id>/firewall/log`.
- Mudar `/etc/network/interfaces` do nó é Nível 3: um erro derruba o acesso ao host.

## Backup falhou

- Log da tarefa vzdump (`/cluster/tasks`, tipo `vzdump`).
- Causas comuns: storage cheio, PBS inacessível ou com fingerprint trocado,
  snapshot não suportado no storage, guest com lock antigo.
