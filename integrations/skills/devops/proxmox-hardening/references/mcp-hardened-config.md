# ProxmoxMCP-Plus endurecido

Projeto: https://github.com/im-xiangda-li/ProxmoxMCP-Plus (pacote PyPI
`proxmox-mcp-plus`, licença MIT; o repositório antigo `RekklesNA/ProxmoxMCP-Plus`
redireciona para ele). Auditado na versão 0.7.5, commit `fdf512a`.

## O que o padrão do servidor faz e não faz

| Configuração | Padrão | Comentário |
|---|---|---|
| `proxmox.verify_ssl` | `true` | bom |
| transporte | stdio, HTTP só em `127.0.0.1`; HTTP sem autenticação recusado | bom |
| `ssh.strict_host_key_checking` | `true` | bom |
| `ssh.allow_node_commands` | `false` | bom: `execute_node_command` desligado |
| `command_policy.mode` | `deny_all` | bom: `execute_*` bloqueados até liberar padrões |
| `command_policy.high_risk_mode` | `audit_only` | **fraco**: delete, rollback, restore e migrate rodam, só ficam registrados |
| lista `high_risk_operations` | sem `stop_vm`, `reset_vm`, `shutdown_vm`, `stop_container` | essas nem são classificadas como risco |
| `logging.level` no exemplo | `DEBUG` | gera muito log; use `INFO` |
| `code_mode` | `false` | mantenha desligado |

O approval token do servidor protege pouco contra o próprio agente quando o
agente consegue ler o arquivo de config do MCP (mesmo usuário do sistema). O
limite que vale é o do Proxmox: o papel do token de API e o `tool_denylist`.

## Configuração recomendada

1. Token próprio para o MCP (`agent@pve!mcp`), com `PVEAuditor` para começar
   (`least-privilege.md`). Para operar, `AgentOps` restrito a um pool.
2. Config em `~/.config/proxmox-mcp/config.json`, permissão `600`:

```json
{
  "proxmox": { "host": "pve1.lan", "port": 8006, "verify_ssl": true, "service": "PVE" },
  "auth": { "user": "agent@pve", "token_name": "mcp", "token_value": "<preenchido pelo usuário>" },
  "logging": { "level": "INFO", "file": "/home/<usuario>/.local/state/proxmox-mcp/proxmox_mcp.log" },
  "mcp": {
    "transport": "STDIO",
    "tool_denylist": [
      "delete_vm", "delete_container", "delete_snapshot", "delete_backup", "delete_iso",
      "execute_node_command", "execute_vm_command", "execute_container_command",
      "update_container_ssh_keys", "restore_backup"
    ]
  },
  "security": { "dev_mode": false },
  "command_policy": {
    "mode": "deny_all",
    "high_risk_mode": "enforce",
    "high_risk_require_approval_token": true,
    "high_risk_approval_token": "<valor aleatório que só o usuário digita>",
    "high_risk_operations": [
      "stop_vm", "reset_vm", "stop_container", "restart_container", "rollback_snapshot",
      "migrate_vm", "migrate_container", "update_vm_config", "update_container_network",
      "update_container_resources", "configure_vm_serial_console", "import_cloud_image",
      "download_template"
    ]
  },
  "ssh": { "strict_host_key_checking": true, "allow_node_commands": false }
}
```
Confira os nomes dos campos com o `proxmox-config/config.example.json` da
versão instalada: o esquema muda entre versões.

3. `ca_file`: o servidor usa `requests`; aponte `REQUESTS_CA_BUNDLE` para a CA do
   Proxmox no ambiente do MCP, em vez de desligar `verify_ssl`.
4. Versão fixada no cliente MCP: `uvx proxmox-mcp-plus==0.7.5` (nunca sem
   versão: cada início baixaria o que estiver no PyPI naquele momento).
5. Registro no cliente (exemplo Claude Code; o usuário roda):
   ```bash
   claude mcp add --scope user proxmox \
     -e PROXMOX_MCP_CONFIG="$HOME/.config/proxmox-mcp/config.json" \
     -e REQUESTS_CA_BUNDLE="$HOME/.config/proxmox-skills/pve1-root-ca.pem" \
     -- uvx proxmox-mcp-plus==0.7.5
   ```
6. Para atualizar: leia o changelog (`docs/releases/`) e o diff da versão nova,
   depois troque o número fixado.

## O que foi verificado na auditoria (0.7.5)

- Sem telemetria e sem chamadas de rede fora do Proxmox configurado (os únicos
  domínios no código são github.com e pve.proxmox.com em textos).
- Comandos em contêiner usam `shlex.quote` e `pct exec ... sh -c`; SSH com
  verificação de chave do host; OAuth com PKCE e comparação de token em tempo
  constante.
- Sanitização de segredos nos logs; CI com CodeQL, gitleaks e pip-audit.
- `code_mode` executa Python gerado pelo modelo num interpretador restrito
  (`pydantic-monty`) com acesso às ferramentas: amplia o que o agente faz numa
  chamada; deixe desligado.
