---
name: proxmox-hardening
description: "Preparar acesso seguro de um agente a hosts Proxmox VE e auditar a segurança deles: usuário e token de API com privilégio mínimo (pveum), papéis só leitura e de operação, usuário SSH sem root com sudoers restrito, CA/TLS e known_hosts, hosts.json da skill proxmox-ops, configuração endurecida do MCP ProxmoxMCP-Plus e checklist de segurança do host (firewall, 2FA, repositórios, SSH). Use quando o usuário pedir \"configurar proxmox\", \"onboard proxmox\", \"criar token do proxmox\", \"acesso do agente ao proxmox\", \"instalar/configurar ProxmoxMCP\", \"hardening do proxmox\", \"auditar segurança do proxmox\"."
---

# Proxmox VE: acesso seguro e hardening

Objetivo: o agente enxerga o Proxmox com o menor poder que resolve a tarefa, e
o próprio Proxmox (não só o agente) impõe esse limite.

Princípios:
- Comece só leitura (`PVEAuditor`). Dê mais papéis apenas quando o usuário
  pedir operações, e no menor caminho de ACL possível (`/vms/<id>`, `/pool/<pool>`).
- Nada de `root@pam` para o agente: nem senha, nem token, nem SSH como root.
- O agente nunca vê segredos: o usuário cria o token e guarda o segredo; a
  config só tem a referência (`env:`, `file:`, `op://`).
- TLS verificado e chave SSH do host conferida por impressão digital.

Os comandos `pveum`, `pvenode` e `ssh-keygen` abaixo rodam **no host Proxmox**,
pelo usuário (shell do nó na interface web ou SSH dele como admin). Mostre cada
bloco, explique, e deixe o usuário executar: esta skill prepara o acesso que o
agente ainda não tem.

## 1. Entrevista

Pergunte, um item por vez, aceitando padrões quando fizer sentido:

| Item | Padrão |
|---|---|
| Nome curto do host na config | — (ex.: `pve1`) |
| Endereço (IP/nome) e nome do nó | nó = `hostname` do host |
| URL da interface | `https://<host>:8006` |
| Escopo inicial | só leitura |
| Precisa de SSH? (ZFS, journal, apt) | não |
| Onde ficará o segredo do token | variável de ambiente |
| Vai usar o MCP ProxmoxMCP-Plus? | não |

Se já existir `~/.config/proxmox-skills/hosts.json`, mostre o host atual e
ofereça Atualizar / Substituir / Cancelar. Antes de substituir, copie para
`hosts.json.bak`.

## 2. Usuário, papel e token (no host)

Detalhes, papéis prontos e papéis sob medida: `references/least-privilege.md`.
Caminho mínimo, só leitura:

```bash
pveum user add agent@pve --comment "Agente de IA (somente via token)"
pveum acl modify / --users agent@pve --roles PVEAuditor
pveum user token add agent@pve ro --privsep 1 --comment "leitura"
pveum acl modify / --tokens 'agent@pve!ro' --roles PVEAuditor
```

- `agent@pve` sem senha: não loga na interface. Com `--privsep 1`, o token tem
  só a ACL dele, limitada ao que o usuário tem.
- O comando `token add` mostra o segredo **uma vez**. O usuário o guarda direto
  no destino (ex.: `export PVE_PVE1_TOKEN=...` no ambiente do agente, arquivo
  `600`, ou 1Password). Não peça para colar o segredo na conversa.
- Defina expiração quando fizer sentido: `--expire <epoch>`.

## 3. TLS

```bash
# No host: CA do cluster (assina os certificados dos nós)
cat /etc/pve/pve-root-ca.pem
```
O usuário salva em `~/.config/proxmox-skills/<nome>-root-ca.pem`. Teste, sem token:
```bash
curl --proto =https --cacert ~/.config/proxmox-skills/<nome>-root-ca.pem -sS https://<host>:8006/api2/json/version
```
Resposta 401 = TLS ok (falta só autenticar). Erro de certificado: o nome ou IP
usado não está no certificado (`pvenode cert info` mostra os SANs); use o nome
certo ou um certificado ACME. Só aceite `verify_tls: false` com o usuário
ciente de que o token pode ser interceptado na rede.

## 4. SSH (opcional)

Só se a tarefa precisar (ZFS, journal, apt). Usuário sem root, chave dedicada
e sudoers com lista fechada de comandos: `references/least-privilege.md`, seção SSH.

Conferir a chave do host antes de confiar nela:
```bash
# No host Proxmox (fonte confiável):
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
# Na máquina do agente: compare com a impressão digital acima antes de gravar
ssh-keyscan -t ed25519 <host> > /tmp/pve-hostkey
ssh-keygen -lf /tmp/pve-hostkey
cat /tmp/pve-hostkey >> ~/.ssh/known_hosts
```
Se as impressões digitais diferirem, pare.

## 5. hosts.json

Grave `~/.config/proxmox-skills/hosts.json` (esquema na skill `proxmox-ops`,
`references/config.md`) com permissão `600`; mostre o conteúdo final. Teste:

```bash
<dir da proxmox-ops>/scripts/pve-api.sh GET /version
<dir da proxmox-ops>/scripts/pve-api.sh GET /access/permissions   # o que o token pode fazer
```
`/access/permissions` deve listar só os privilégios esperados. Se aparecer
`Sys.Modify`, `Permissions.Modify` ou `Sys.PowerMgmt` sem o usuário ter pedido,
corrija a ACL.

## 6. MCP ProxmoxMCP-Plus (opcional)

Avaliação e configuração endurecida: `references/mcp-hardened-config.md`.
Resumo: versão fixada, token próprio com papel mínimo, `verify_ssl` ligado,
comandos de nó desligados, `tool_denylist` para o que é destrutivo.

## 7. Auditoria do host

Quando o usuário pedir hardening ou auditoria, rode só leitura e entregue um
relatório com risco e correção sugerida para cada item:
`references/host-audit.md`. Não aplique correções sem confirmação.
