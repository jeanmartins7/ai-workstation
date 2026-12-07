# Cluster, HA e Ceph

## Leitura (Nível 0)

```bash
scripts/pve-api.sh GET /cluster/status            # nós, quorum
scripts/pve-api.sh GET /cluster/ha/status/current # estado do HA
scripts/pve-api.sh GET /cluster/ha/resources      # guests sob HA
scripts/pve-api.sh GET /cluster/replication       # jobs de replicação
scripts/pve-ssh.sh -- 'pvecm status'
scripts/pve-ssh.sh -- 'pvecm nodes'
scripts/pve-ssh.sh -- 'ha-manager status'
scripts/pve-ssh.sh -- 'ceph -s'
scripts/pve-ssh.sh -- 'ceph health detail'
scripts/pve-ssh.sh --no-sudo -- 'journalctl -u corosync -u pve-cluster --since "1 hour ago" --no-pager'
```

## Quorum

- Sem quorum, `/etc/pve` fica só leitura: guests continuam rodando, mas nada
  pode ser criado, iniciado ou alterado.
- `pvecm expected 1` força quorum num nó isolado. É Nível 3 e perigoso: com
  dois lados achando que têm quorum, guests sob HA podem subir em dobro e
  corromper discos compartilhados. Só com o usuário entendendo isso e com os
  outros nós comprovadamente desligados.
- Cluster de 2 nós precisa de QDevice para tolerar a queda de um nó.

## HA

- Guest sob HA é controlado pelo `ha-manager`: `qm stop`/`qm start` diretos
  conflitam com ele. Mude o estado desejado:
  `ha-manager set vm:<id> --state stopped|started` (Nível 2).
- Manutenção de nó (PVE 7.3+): `ha-manager crm-command node-maintenance enable <nó>`
  migra os guests de HA para fora (Nível 2); `disable` ao terminar.
- Fencing reinicia nós sem quorum quando há recurso de HA. Não mexa em watchdog
  nem em configuração de fencing sem pedido explícito.

## Ceph

- `HEALTH_WARN` com `noout`/`norebalance` setado durante manutenção é esperado;
  lembre de desfazer (`ceph osd unset noout`) ao final (Nível 2).
- Antes de reiniciar um nó com OSDs: `ceph osd set noout` (Nível 2) e confira que
  o cluster aguenta perder aquele nó (`ceph osd pool ls detail`: `size`/`min_size`).
- Remover OSD, pool ou monitor: Nível 3.

## Proibido sem pedido explícito e janela combinada

`pvecm add`, `pvecm delnode`, editar `/etc/pve/corosync.conf`, trocar rede de
cluster (link0/link1), recriar o cluster.
