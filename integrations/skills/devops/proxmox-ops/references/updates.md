# Atualizações

## Checagem (Nível 0 e 1)

```bash
scripts/pve-ssh.sh -- 'pveversion -v'
scripts/pve-ssh.sh -- 'apt update'                 # Nível 1: só atualiza índices
scripts/pve-ssh.sh -- 'apt list --upgradable'
scripts/pve-ssh.sh -- 'uname -r'                   # kernel rodando
```

Pela API: `GET /nodes/<node>/apt/update` lista pacotes atualizáveis;
`GET /nodes/<node>/apt/repositories` mostra os repositórios.

Repositórios:
- Sem assinatura, o repositório `enterprise` dá erro 401 no `apt update`. O
  usuário escolhe: assinatura ou repositório `no-subscription`. Não troque sem
  pedir.
- Arquivos em `/etc/apt/sources.list.d/` (`.list` ou `.sources` no formato
  deb822, padrão a partir do PVE 9).

## Aplicar (Nível 2)

1. Mostre a lista de pacotes. Destaque `proxmox-kernel-*`, `pve-manager`,
   `qemu-server`, `zfsutils-linux`, `ceph-*`, `corosync`.
2. Backup ou snapshot dos guests críticos; em cluster, um nó por vez.
3. Use sempre:
   ```bash
   apt full-upgrade
   ```
   Nunca `apt upgrade` sozinho: no Proxmox ele pode deixar o sistema
   inconsistente (dependências novas não entram). Rode o comando como o usuário
   pedir: no terminal interativo dele é melhor, porque o apt pode fazer perguntas.
4. Kernel novo instalado exige reboot do nó (Nível 3): planeje a janela, migre ou
   desligue os guests antes, e só reinicie quando o usuário mandar.
5. Depois: `pveversion -v`, `uname -r`, `systemctl --failed`, guests de volta.

## Upgrade de versão maior (ex.: 8 → 9)

Não comece sem o usuário pedir explicitamente. Siga o guia oficial de upgrade
da versão e rode antes o verificador dela (`pve8to9 --full` para 8 → 9,
`pve7to8 --full` para 7 → 8). Corrija todos os FAIL antes de trocar
repositórios. Em cluster com Ceph, atualize o Ceph na ordem que o guia indica.
