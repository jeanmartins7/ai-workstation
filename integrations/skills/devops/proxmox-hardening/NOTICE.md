# Origem

Skill escrita para o aiws. Inspirada, sem copiar texto, em:

- [danielrosehill/Proxmox-Mgmt-Plugin](https://github.com/danielrosehill/Proxmox-Mgmt-Plugin)
  (MIT, commit `b4c23ab`): ideia de config por host fora da skill e referência ao
  segredo em vez do segredo.
- [im-xiangda-li/ProxmoxMCP-Plus](https://github.com/im-xiangda-li/ProxmoxMCP-Plus)
  (MIT, v0.7.5, commit `fdf512a`): lista de ferramentas MCP mapeada em
  `references/mcp-hardened-config.md` (auditoria e configuração endurecida).

Diferenças deliberadas: o segredo do token nunca passa pelo agente
(`scripts/pve-api.sh`), TLS e chave SSH do host verificados por padrão, e níveis de
risco com confirmação para toda ação que muda estado.
