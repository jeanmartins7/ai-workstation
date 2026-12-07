# hosts.json

Caminho: `${PROXMOX_SKILLS_CONFIG:-${XDG_CONFIG_HOME:-~/.config}/proxmox-skills/hosts.json}`,
permissão `600`. Criado pela skill `proxmox-hardening`. Vários hosts no mesmo
arquivo; `default` escolhe o usado sem `--host`.

```json
{
  "schema_version": 1,
  "default": "pve1",
  "hosts": {
    "pve1": {
      "host": "192.168.1.10",
      "node": "pve1",
      "web_url": "https://192.168.1.10:8006",
      "verify_tls": true,
      "ca_file": "~/.config/proxmox-skills/pve1-root-ca.pem",
      "api": {
        "token_id": "agent@pve!ops",
        "secret_ref": "env:PVE_PVE1_TOKEN"
      },
      "ssh_user": "agent",
      "ssh_port": 22,
      "ssh_key": "~/.ssh/proxmox_agent_ed25519",
      "use_sudo": true,
      "notes": "ZFS mirror rpool; GPU passthrough na VM 110"
    }
  }
}
```

| Campo | Obrigatório | Notas |
|---|---|---|
| `host` | sim | IP ou nome no LAN |
| `node` | sim | nome do nó no Proxmox (`hostname` no host) |
| `web_url` | não | padrão `https://<host>:8006`; precisa ser https |
| `verify_tls` | não | padrão `true`; `false` só com aceite explícito do usuário |
| `ca_file` | não | CA do cluster (`/etc/pve/pve-root-ca.pem`); sem ela, usa as CAs do sistema |
| `api.token_id` | para API | `usuario@realm!token` (identificador, não é segredo) |
| `api.secret_ref` | para API | só a referência: `env:NOME`, `file:/caminho` ou `op://cofre/item/campo` |
| `ssh_user` | para SSH | ausente = SSH desligado para o host |
| `ssh_port`, `ssh_key` | não | padrão 22 / agente SSH |
| `use_sudo` | não | `true` para usuário não-root com sudoers restrito |
| `notes` | não | contexto livre do host |

Regras:
- O segredo do token nunca entra no arquivo nem na conversa.
- Antes de mudar o arquivo, mostre o diff e faça backup (`hosts.json.bak`).
