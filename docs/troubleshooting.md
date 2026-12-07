# Troubleshooting

Comece sempre por `aiws doctor` e `aiws verify`.

## Pré-requisitos

| Sintoma | Causa provável | Correção (feita por você) |
|---|---|---|
| `node [incompatible]` | Node < 22 ativo | `nvm install 22 && nvm use 22`, ou ajuste a versão no seu gerenciador |
| "NVM não detectado" | Node vem de asdf/mise/sistema ou o NVM não foi carregado neste shell | só informativo. Para usar o NVM, carregue `~/.nvm/nvm.sh` no shell rc |
| `pipx [missing]` | pipx não instalado | Arch `sudo pacman -S python-pipx`, Debian `sudo apt-get install pipx`, Fedora `sudo dnf install pipx`; depois `pipx ensurepath` |
| `pipx [warn] PIPX_BIN_DIR fora do PATH` | `~/.local/bin` fora do PATH | `pipx ensurepath` e abra um novo shell |
| `uv [warn]` | uv ausente | Arch `sudo pacman -S uv`, Fedora `sudo dnf install uv`, Debian/Ubuntu: instalador oficial (https://docs.astral.sh/uv/) |
| `aws [missing]` | AWS CLI ausente | pacote da distro ou instalador oficial da AWS (o aiws não instala) |

## npm

- **"Prefixo global do npm não é gravável"**: o npm ativo é o do sistema (`/usr`). Use o Node do NVM
  ou configure `npm config set prefix ~/.local`. Nunca use `sudo npm install -g`.
- **"Há arquivos de root em ~/.npm"**: alguém rodou `sudo npm`. Corrija com `sudo chown -R "$USER": ~/.npm`.
- **Binário instalado, mas "comando não encontrado" (asdf)**: rode `asdf reshim nodejs`.

## Binários duplicados (`aiws doctor`)

O mesmo comando em vários lugares do PATH (ex.: `~/.local/bin/claude` e um shim do mise) faz
o primeiro vencer. Mantenha uma instalação por ferramenta. Remova as outras pelo mesmo
gerenciador que as instalou (`mise uninstall`, `npm rm -g`, `pacman -R`). O aiws não remove nada.

## Ferramentas específicas

| Ferramenta | Problema | Solução |
|---|---|---|
| copilot-cli | `copilot --version` trava (timeout) | o CLI pode checar atualização/login na primeira execução. Rode `copilot` uma vez de forma interativa |
| cursor-cli | `--version` lento (~5 s) | normal. O `aiws list` faz a detecção em paralelo |
| opencode / kimi-code | "fora do PATH" | adicione `~/.opencode/bin` / `~/.kimi-code/bin` ao PATH |
| rtk | `rtk gain` falha | outro binário `rtk` (Rust Type Kit) vem antes no PATH. Veja `type -a rtk` |
| rtk-claude-init | `--global` não anunciado | a interface do `rtk init` mudou. Leia `rtk init --help` e aplique manualmente |
| devin-cli | `~/.local/bin/devin` "não pertence ao aiws" | o instalador oficial já criou o link. Use-o ou remova o link e rode `aiws install devin-cli` |
| devin-cli | checksum divergente | não continue. Tente de novo mais tarde (manifesto em atualização) ou reporte ao fornecedor |
| spec-kit | "instalado externamente" (`~/venv/bin/specify`) | instalação antiga via pip. Para migrar: `pip uninstall specify-cli` no venv e `aiws install spec-kit` |
| zed | `zed` não encontrado após instalar pelo pacman | o pacote do Arch fornece `zeditor` |
| vscode / vscode-oss | conflito | os pacotes `code` e `visual-studio-code-bin` são mutuamente exclusivos. Remova um manualmente |
| windsurf | "sem método verificável" | instalação manual (veja `aiws list` → notes) |
| AUR | "Nenhum AUR helper" | `git clone https://aur.archlinux.org/<pkg>.git && cd <pkg> && less PKGBUILD && makepkg -si` |

## Pacotes do sistema

- **"Há atualizações pendentes"** (Arch): rode `sudo pacman -Syu` antes. Instalar pacotes novos sobre
  uma base desatualizada pode causar atualização parcial.
- **`404` ao baixar pacote** (Arch): o banco de sincronização está velho. A correção é `sudo pacman -Syu`, nunca `-Sy` sozinho.
- **"Fora dos repositórios configurados"** (Debian/Ubuntu): índice velho (`sudo apt update`) ou a
  versão da distro não empacota a ferramenta (ex.: `rust-analyzer` no Ubuntu 24.04). Veja a alternativa mostrada.
- **"Sem pacote do sistema para …"**: a entrada não tem `pkg_<família>` para a sua distro. Use a
  alternativa oficial mostrada (`install_hint`); o aiws detecta o binário depois de instalado.
- **Distro não reconhecida**: rode `AIWS_DISTRO=debian aiws …` (ou `arch`/`fedora`) se a sua é
  compatível com uma das famílias e o `/etc/os-release` não declara `ID_LIKE`.

## Restaurar um backup

```bash
ls ~/.local/state/aiws/backups/
cp -a ~/.local/state/aiws/backups/<timestamp>/.claude/settings.json ~/.claude/settings.json
```

## Logs

`~/.local/state/aiws/logs/aiws-<cmd>-<timestamp>.log`. Use `-v` para mais detalhes na tela.
