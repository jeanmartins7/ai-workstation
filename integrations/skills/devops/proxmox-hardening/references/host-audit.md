# Auditoria de segurança do host (só leitura)

Rode com `scripts/pve-ssh.sh` e `scripts/pve-api.sh` da skill `proxmox-ops`
(ou peça ao usuário para rodar no host). Para cada item: resultado, risco
(alto/médio/baixo) e correção sugerida. Não corrija sem confirmação.

| # | Verificação | Comando | Esperado |
|---|---|---|---|
| 1 | Versão e suporte | `pveversion -v` | versão maior ainda suportada; sem pacotes `pve-*` muito atrasados |
| 2 | Atualizações pendentes | `apt list --upgradable` | nenhuma de segurança pendente há semanas |
| 3 | Repositórios | `GET /nodes/<node>/apt/repositories` | enterprise com assinatura ou no-subscription; nenhum repositório de terceiros desconhecido |
| 4 | Contas | `GET /access/users` | só contas conhecidas; nenhuma conta sem uso com `enable=1` |
| 5 | 2FA | `GET /access/tfa` | `root@pam` e administradores com TOTP/WebAuthn |
| 6 | Tokens | `GET /access/users/<user>/token` para cada usuário | tokens com `privsep=1`, comentário e expiração; nenhum token esquecido |
| 7 | ACLs | `GET /access/acl` | nenhum `Administrator`/`PVEAdmin` em `/` além dos admins humanos |
| 8 | Firewall do datacenter | `GET /cluster/firewall/options` | `enable=1` com regras que liberem 8006/22 só da rede de gestão |
| 9 | Firewall dos nós | `GET /nodes/<node>/firewall/options` | `enable=1` |
| 10 | Interface exposta | `ss -tlnp` | 8006, 22, 3128 (spiceproxy) e 111 (rpcbind) não acessíveis da internet |
| 11 | SSH | `sshd -T` | `permitrootlogin prohibit-password` ou `no`; `passwordauthentication no` |
| 12 | Certificado | `pvenode cert info` | não expirado; ACME se a interface for acessada por nome |
| 13 | Backups | `GET /cluster/backup` | job ativo cobrindo os guests importantes; destino fora do nó |
| 14 | Fail2ban na interface | `systemctl is-active fail2ban` | ativo com filtro para `pvedaemon` (opcional, recomendado se 8006 alcançável de redes não confiáveis) |
| 15 | Notificações | `GET /cluster/notifications/targets` | alvo configurado para falhas de backup e de disco |

Prioridades:
- Interface 8006 exposta na internet sem VPN: alto.
- `root@pam` sem 2FA: alto.
- Sem backup fora do nó: alto.
- Firewall desligado num host em rede compartilhada: médio.
- Tokens sem `privsep` ou sem expiração: médio.

Mudanças de firewall são Nível 3: uma regra errada tranca o acesso à interface
e ao SSH. Antes de ativar, confirme que há regra liberando a rede de gestão e
que o usuário tem acesso ao console físico ou IPMI.
