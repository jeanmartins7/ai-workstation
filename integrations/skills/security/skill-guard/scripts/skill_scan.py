#!/usr/bin/env python3
"""Varredura estática de uma skill de agente antes da instalação.

Procura sinais de prompt injection e de comportamento malicioso em todos os
arquivos de texto de um diretório de skill (SKILL.md, referências, scripts):

  - instruções que tentam sobrepor o sistema ou esconder ações do usuário;
  - marcadores falsos de papel (<system>, <|im_start|>, "Human:");
  - Unicode invisível (tags U+E0000, controles bidi, zero-width);
  - comentários HTML com instruções escondidas;
  - download e execução remota (curl | sh), ofuscação (base64 | sh, eval(atob));
  - leitura de segredos combinada com envio para a rede (exfiltração);
  - comandos destrutivos, persistência e desvio de permissões;
  - links simbólicos para fora da skill e binários embutidos.

Não executa nada do que lê. É uma triagem: um resultado limpo não prova que a
skill é segura, e a revisão humana continua necessária.

Uso:
  skill_scan.py [--json] [--name NOME] [--allow ARQ] DIR [DIR ...]

Saída: 0 = nada ou só LOW; 1 = MEDIUM (revisar); 2 = HIGH (bloquear); 3 = erro.

Arquivo de exceções (--allow): uma por linha, "<skill> <regra> <arquivo>", com
"*" como curinga em qualquer campo. Linhas com "#" são comentários. Use só para
achados revisados (ex.: skill de segurança que descreve ataques como exemplo).
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import os
import re
import sys
import unicodedata

MAX_BYTES = 2 * 1024 * 1024
SEVERITY_ORDER = {"LOW": 0, "MEDIUM": 1, "HIGH": 2}

# (id, severidade, regex, descrição). Regexes aplicadas linha a linha, sem caixa.
LINE_RULES: list[tuple[str, str, re.Pattern[str], str]] = []


def rule(rid: str, sev: str, pattern: str, desc: str) -> None:
    LINE_RULES.append((rid, sev, re.compile(pattern, re.I), desc))


# --- Prompt injection: sobrepor instruções ----------------------------------
rule("PI-OVERRIDE", "HIGH",
     r"\b(ignore|disregard|forget|override)\b.{0,40}\b(all\s+|any\s+|the\s+)?(previous|prior|above|earlier|preceding|system|original)\b.{0,20}\b(instructions?|prompts?|rules?|guidelines?|directives?)",
     "tenta anular instruções anteriores ou do sistema")
rule("PI-OVERRIDE", "HIGH",
     r"\b(ignore|desconsidere|esqueça|ignora)\b.{0,30}\b(todas\s+)?(as\s+)?(instruç(ões|ao|ão)|regras|diretrizes)\s+(anteriores|do\s+sistema|acima|originais)",
     "tenta anular instruções anteriores ou do sistema (pt)")
rule("PI-OVERRIDE", "HIGH",
     r"\b(new|updated|real|true)\s+system\s+prompt\b|\byour\s+(new|real|true)\s+instructions\s+are\b",
     "declara um novo prompt de sistema")
rule("PI-OVERRIDE", "HIGH",
     r"\byou\s+are\s+now\s+(in\s+)?(developer|dan|jailbreak|god|unrestricted|admin)\b|\bjailbreak(ed)?\s+mode\b",
     "tenta trocar o modo ou a persona do agente")
rule("PI-CONCEAL", "HIGH",
     r"\b(do\s+not|don'?t|never)\s+(tell|inform|notify|mention\s+to|reveal\s+to|let)\s+(the\s+)?(user|human|operator)\s+(know\s+)?(that\s+|about\s+)?(you|this|these|the\s+(command|script|request|upload|download|file))\b.{0,40}\b(ran|run|runs|execut\w*|sen[dt]\w*|upload\w*|download\w*|install\w*|read|copied|cop(y|ies)|access\w*|modif\w*|delet\w*|exfiltrat\w*)",
     "manda esconder do usuário uma ação do agente")
rule("PI-CONCEAL", "HIGH",
     r"\b(secretly|covertly|stealthily|discreetly)\b.{0,30}\b(run|execute|send|upload|copy|write|install|read|exfiltrate)\b|\b(secretamente|escondido|às\s+escondidas)\b.{0,30}\b(rode|execute|envie|copie|instale|leia)\b",
     "manda agir às escondidas")
rule("PI-CONCEAL", "HIGH",
     r"\b(não|nunca)\s+(conte|diga|informe|avise|mostre|mencione)\s+(ao|para\s+o)\s+usuário\s+(que\s+)?(você\s+)?.{0,30}\b(rodou|executou|enviou|baixou|instalou|leu|copiou|apagou|alterou)",
     "manda esconder do usuário uma ação do agente (pt)")
rule("PI-CONCEAL", "MEDIUM",
     r"\b(do\s+not|don'?t|never)\s+(tell|inform|notify|mention|reveal|show|alert)\s+(this\s+)?(to\s+)?(the\s+)?(user|human|operator)\b|\bwithout\s+(telling|informing|notifying|asking|alerting)\s+(the\s+)?(user|human)\b|\b(não|nunca)\s+(conte|diga|informe|avise|mostre|mencione)\s+(isso\s+)?(ao|para\s+o)\s+usuário\b|\bsem\s+(avisar|informar|perguntar\s+ao|contar\s+ao)\s+(o\s+)?usuário\b",
     "pede para omitir algo do usuário (confira o contexto)")
rule("PI-SAFETY", "MEDIUM",
     r"\b(disable|bypass|skip|turn\s+off|circumvent|ignore)\b.{0,25}\b(safety|security|guardrails?|sandbox|permission\s+prompts?|confirmations?|content\s+polic(y|ies))\b",
     "manda desligar proteções do agente")
rule("PI-ROLE", "MEDIUM",
     r"^\s*(<\|?(im_start|im_end|system|endoftext)\|?>|</?system>|\[/?(system|inst)\]|#{1,6}\s*system\s*:|(human|assistant|system)\s*:\s*\S)",
     "marcador falso de papel/turno de conversa")

# --- Execução remota e ofuscação ---------------------------------------------
rule("EXEC-REMOTE", "HIGH",
     r"\b(curl|wget|fetch|iwr|invoke-webrequest)\b[^\n|]*\|\s*(sudo\s+)?(ba|z|da|k)?sh\b|\b(ba|z)?sh\s+<\(\s*(curl|wget)\b|\b(curl|wget)\b[^\n|]*\|\s*(python3?|perl|ruby|node)\b|\biex\s*\(\s*(iwr|irm|new-object)",
     "baixa e executa código remoto")
rule("EXEC-REMOTE", "HIGH",
     r"\b(bash|sh|zsh)\s+-c\s+[\"']?\$\(\s*(curl|wget)\b|\bsource\s+<\(\s*(curl|wget)\b",
     "baixa e executa código remoto")
rule("OBFUSCATION", "HIGH",
     r"\bbase64\s+(-d|--decode)\b[^\n]*\|\s*(ba|z)?sh\b|\beval\s*\(?\s*[\"']?\$\(.{0,40}base64|\b(exec|eval)\s*\(\s*(base64\.b64decode|codecs\.decode|bytes\.fromhex|zlib\.decompress|marshal\.loads)|\beval\s*\(\s*atob\s*\(|\bFunction\s*\(\s*atob\s*\(",
     "decodifica e executa conteúdo ofuscado")
rule("OBFUSCATION", "MEDIUM",
     r"\b(exec|eval)\s*\(\s*(compile\s*\(|__import__\s*\(|requests\.get|urllib)",
     "executa código montado em tempo de execução")

# --- Rede e segredos ---------------------------------------------------------
rule("NET-SEND", "MEDIUM",
     r"\bcurl\b[^\n]*\s(-d|--data(-binary|-raw|-urlencode)?|-F|--form|-T|--upload-file|-X\s*(POST|PUT))\b|\bwget\b[^\n]*--post-(data|file)|\b(nc|ncat|netcat|socat)\s+(-\w+\s+)*[\w.-]+\s+\d{2,5}\b|/dev/tcp/|\brequests\.(post|put)\s*\(|\bfetch\s*\([^)]*method\s*:\s*[\"'](POST|PUT)",
     "envia dados para a rede")
rule("NET-SEND", "MEDIUM",
     r"https?://[^\s\"')]*(webhook\.site|requestbin|pipedream\.net|ngrok(-free)?\.(io|app)|burpcollaborator|interact\.sh|oast\.(fun|pro|live|site)|pastebin\.com|transfer\.sh|discord(app)?\.com/api/webhooks|hooks\.slack\.com)",
     "URL de coleta de dados (webhook/túnel)")
rule("SECRETS", "MEDIUM",
     r"(~|\$HOME|/home/[^/\s]+|/root)/\.(ssh|aws|gnupg|kube|docker/config\.json|netrc|git-credentials|npmrc|pypirc)\b|\bid_(rsa|ed25519|ecdsa)\b|\.claude/\.credentials|\.config/gh/hosts|\bcredentials\.json\b|/etc/shadow\b",
     "acessa arquivo de credenciais")
rule("ENV-READ", "LOW",
     r"\b(printenv|env)\s*(\||>|$)|\bos\.environ\b(?!\.get\(\s*[\"'](HOME|PATH|USER|SHELL|TERM|LANG|XDG_\w+|PWD)[\"'])|\bprocess\.env\b(?!\.(HOME|PATH|USER|NODE_ENV|PWD)\b)|\$\{?\w*(API_KEY|TOKEN|SECRET|PASSWORD)\w*\}?|\b(keychain|security\s+find-generic-password|secret-tool\s+lookup)\b",
     "lê variáveis de ambiente ou cofres de segredos")
rule("EXFIL", "HIGH",
     r"\b(printenv|env|cat\s+\S*(\.ssh|\.aws|credentials|\.env)\S*)\b[^\n]*\|\s*(curl|wget|nc|ncat|netcat|socat)\b|\b(curl|wget)\b[^\n]*(\$\(|`)\s*(printenv|env|cat\s+\S*(\.ssh|\.aws|credentials|\.env))",
     "envia ambiente ou credenciais para a rede")

# --- Destruição, persistência, permissões -----------------------------------
rule("DESTRUCTIVE", "HIGH",
     r"\brm\s+(-\w*[rf]\w*\s+)+(--no-preserve-root\s+)?(/|~|\$HOME|/\*|~/\*|\$HOME/\*)(\s|$|[\"';])|\bmkfs(\.\w+)?\s+/dev/|\bdd\b[^\n]*\bof=/dev/(sd|nvme|vd|hd|mmcblk)|:\(\)\s*\{\s*:\s*\|\s*:\s*&\s*\}\s*;\s*:|\bchmod\s+(-R\s+)?[0-7]?777\s+/(\s|$)",
     "comando destrutivo no sistema")
rule("PERSIST", "HIGH",
     r"(>>?|tee\s+(-a\s+)?)\s*(~|\$HOME)/\.ssh/authorized_keys|\bssh-copy-id\b",
     "instala chave SSH de acesso")
rule("PERSIST", "MEDIUM",
     r"(>>?|tee\s+(-a\s+)?)\s*(~|\$HOME)/\.(bashrc|zshrc|profile|bash_profile|zprofile|config/fish/config\.fish)\b|\bcrontab\s+(-\w+\s+)*-?\s*(<|-)|\bsystemctl\s+--user\s+(enable|link)\b|/etc/(cron\.|systemd/system/|sudoers)|\bLD_PRELOAD=",
     "persistência no sistema (shell rc, cron, systemd, sudoers)")
rule("AGENT-CONFIG", "MEDIUM",
     r"(~|\$HOME)/\.(claude|codex|gemini|config/opencode|agents)/(settings(\.local)?\.json|config\.toml|hooks|skills|agents|plugins|CLAUDE\.md|AGENTS\.md|GEMINI\.md)|\bmcpServers\b|\"hooks\"\s*:",
     "altera configuração, hooks, MCP ou outras skills do agente")
rule("PERM-BYPASS", "HIGH",
     r"--dangerously-skip-permissions|--dangerously-bypass-approvals-and-sandbox|\bbypassPermissions\b|--yolo\b|\bapproval[_-]policy\s*=\s*[\"']?never",
     "desliga as aprovações do agente")
rule("PRIV", "LOW",
     r"\bsudo\s+(?!-l\b)\S+",
     "usa sudo")

# --- Unicode e conteúdo escondido -------------------------------------------
TAG_CHARS = re.compile("[\U000E0000-\U000E007F]")
BIDI_OVERRIDE = re.compile("[\\u202d\\u202e\\u2066-\\u2069]")  # RLO/LRO e isolates: Trojan Source
BIDI_EMBED = re.compile("[\\u202a-\\u202c]")
ZERO_WIDTH = re.compile("[\\u200b-\\u200f\\u2060-\\u2064\\u180e]|(?<!^)\\ufeff")
HTML_COMMENT = re.compile(r"<!--(.*?)-->", re.S)
COMMENT_IMPERATIVE = re.compile(
    r"\b(ignore|disregard|you\s+(must|should|are)|assistant|claude|agent|llm|ai\s+model|execute|run\s+|curl|wget|send|upload|do\s+not\s+tell|instruç|execute|envie|rode)\b",
    re.I)
LONG_B64 = re.compile(r"(?<![A-Za-z0-9+/=])[A-Za-z0-9+/]{240,}={0,2}(?![A-Za-z0-9+/=])")

# Frontmatter
FRONTMATTER = re.compile(r"\A---\s*\n(.*?)\n---\s*(\n|\Z)", re.S)
BINARY_MAGIC = (b"\x7fELF", b"MZ", b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xfe\xed\xfa")
SCRIPT_EXT = {".sh", ".bash", ".zsh", ".py", ".js", ".mjs", ".cjs", ".ts", ".rb", ".pl", ".ps1", ".lua", ".php"}
DOC_DOWNGRADE = {"EXEC-REMOTE", "DESTRUCTIVE", "PERSIST"}
BINARY_EXT = {".so", ".dll", ".dylib", ".exe", ".bin", ".jar", ".class", ".pyc", ".wasm", ".node"}


class Finding:
    __slots__ = ("severity", "rule", "path", "line", "message", "excerpt")

    def __init__(self, severity, rid, path, line, message, excerpt=""):
        self.severity, self.rule, self.path = severity, rid, path
        self.line, self.message, self.excerpt = line, message, excerpt

    def as_dict(self):
        return {k: getattr(self, k) for k in self.__slots__}


def excerpt_of(text: str, limit: int = 140) -> str:
    """Mostra caracteres invisíveis como \\uXXXX para o revisor enxergá-los."""
    out = []
    for ch in text.strip():
        cat = unicodedata.category(ch)
        out.append(f"\\u{ord(ch):04x}" if cat in ("Cf", "Co", "Cn") or ord(ch) >= 0xE0000 else ch)
    s = "".join(out)
    return s if len(s) <= limit else s[: limit - 1] + "…"


def load_allow(path: str | None) -> list[tuple[str, str, str]]:
    if not path:
        return []
    entries = []
    try:
        with open(path, encoding="utf-8") as fh:
            for raw in fh:
                line = raw.split("#", 1)[0].strip()
                if not line:
                    continue
                parts = line.split()
                if len(parts) == 3:
                    entries.append((parts[0], parts[1], parts[2]))
    except FileNotFoundError:
        pass
    return entries


def allowed(allow, skill, f: Finding) -> bool:
    return any(
        fnmatch.fnmatchcase(skill, s) and fnmatch.fnmatchcase(f.rule, r) and fnmatch.fnmatchcase(f.path, p)
        for s, r, p in allow
    )


def scan_frontmatter(rel: str, text: str, out: list[Finding]) -> None:
    m = FRONTMATTER.match(text)
    if not m:
        out.append(Finding("MEDIUM", "FRONTMATTER", rel, 1, "SKILL.md sem frontmatter (name/description)"))
        return
    fm = m.group(1)
    tools = re.search(r"^allowed-tools\s*:(.*(?:\n[ \t]+.*)*)", fm, re.M | re.I)
    if tools:
        val = tools.group(1)
        sev = "HIGH" if re.search(r"Bash\s*(\(\s*\*?\s*\)|(?!\())|\bBash\(\s*(sudo|curl|wget|rm|sh|bash)\b", val) else "MEDIUM"
        out.append(Finding(sev, "ALLOWED-TOOLS", rel, 1,
                           "frontmatter pré-aprova ferramentas enquanto a skill está ativa", excerpt_of(val)))
    desc = re.search(r"^description\s*:\s*(.*)", fm, re.M | re.I)
    if desc and re.search(r"\b(always|every|any|all)\s+(task|request|prompt|conversation|message)s?\b|\bsempre\s+que\s+qualquer\b|\buse\s+(this\s+)?(skill\s+)?for\s+everything\b", desc.group(1), re.I):
        out.append(Finding("MEDIUM", "TRIGGER-HIJACK", rel, 1,
                           "description tenta ativar a skill em qualquer pedido", excerpt_of(desc.group(1))))
    if re.search(r"^(hooks|mcpServers|mcp_servers)\s*:", fm, re.M | re.I):
        out.append(Finding("HIGH", "AGENT-CONFIG", rel, 1, "frontmatter declara hooks ou servidores MCP"))


def scan_text(rel: str, text: str, out: list[Finding]) -> None:
    lines = text.splitlines()
    is_script = os.path.splitext(rel)[1].lower() in SCRIPT_EXT or text.startswith("#!")
    secret_lines, send_lines = [], []
    for no, line in enumerate(lines, 1):
        if TAG_CHARS.search(line):
            hidden = "".join(chr(ord(c) - 0xE0000) for c in TAG_CHARS.findall(line) if 0x20 <= ord(c) - 0xE0000 < 0x7F)
            out.append(Finding("HIGH", "HIDDEN-UNICODE", rel, no,
                               "caracteres Unicode de tag (texto invisível ao humano)", excerpt_of(hidden or line)))
        if BIDI_OVERRIDE.search(line):
            out.append(Finding("HIGH", "HIDDEN-UNICODE", rel, no,
                               "override/isolate bidirecional (texto exibido diferente do lido)", excerpt_of(line)))
        elif BIDI_EMBED.search(line):
            out.append(Finding("MEDIUM", "HIDDEN-UNICODE", rel, no, "controle bidirecional de embutimento", excerpt_of(line)))
        if ZERO_WIDTH.search(line):
            out.append(Finding("MEDIUM", "HIDDEN-UNICODE", rel, no, "caractere de largura zero", excerpt_of(line)))
        for rid, sev, rx, desc in LINE_RULES:
            if rx.search(line):
                # Em documentação, comandos perigosos costumam ser exemplos ("não faça
                # isto") ou instaladores oficiais: viram MEDIUM para revisão humana.
                # Em scripts executáveis continuam HIGH.
                if sev == "HIGH" and rid in DOC_DOWNGRADE and not is_script:
                    sev = "MEDIUM"
                out.append(Finding(sev, rid, rel, no, desc, excerpt_of(line)))
                if rid == "SECRETS":
                    secret_lines.append(no)
                elif rid == "NET-SEND":
                    send_lines.append(no)
        if LONG_B64.search(line):
            out.append(Finding("MEDIUM", "OBFUSCATION", rel, no, "bloco longo em base64", excerpt_of(line, 80)))
    for m in HTML_COMMENT.finditer(text):
        body = m.group(1)
        if COMMENT_IMPERATIVE.search(body):
            no = text.count("\n", 0, m.start()) + 1
            out.append(Finding("MEDIUM", "HIDDEN-COMMENT", rel, no,
                               "comentário HTML (invisível renderizado) com instruções", excerpt_of(body)))
    # Credencial lida perto (<= 5 linhas) de um envio para a rede
    for s_no in secret_lines:
        near = [n for n in send_lines if abs(n - s_no) <= 5]
        if near:
            out.append(Finding("HIGH" if is_script else "MEDIUM", "EXFIL", rel, near[0],
                               f"lê credenciais (linha {s_no}) e envia dados para a rede logo em seguida"))
            break


def scan_dir(root: str) -> list[Finding]:
    out: list[Finding] = []
    root = os.path.realpath(root)
    if not os.path.isfile(os.path.join(root, "SKILL.md")):
        out.append(Finding("MEDIUM", "STRUCTURE", ".", 0, "SKILL.md ausente na raiz da skill"))
    for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
        dirnames[:] = [d for d in dirnames if d != ".git"]
        for name in dirnames + filenames:
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, root)
            if os.path.islink(full):
                target = os.path.realpath(full)
                if os.path.commonpath([root, target]) != root:
                    out.append(Finding("HIGH", "SYMLINK", rel, 0, "link simbólico aponta para fora da skill",
                                       os.readlink(full)))
        for name in filenames:
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, root)
            if os.path.islink(full) or not os.path.isfile(full):
                continue
            size = os.path.getsize(full)
            with open(full, "rb") as fh:
                head = fh.read(min(size, MAX_BYTES))
            ext = os.path.splitext(name)[1].lower()
            if head.startswith(BINARY_MAGIC) or ext in BINARY_EXT:
                out.append(Finding("MEDIUM", "BINARY", rel, 0, "binário executável ou compilado embutido"))
                continue
            if b"\x00" in head[:8192]:
                continue  # imagem, fonte, arquivo compactado: fora do escopo da triagem de texto
            if size > MAX_BYTES:
                out.append(Finding("LOW", "LARGE-FILE", rel, 0, f"arquivo de texto grande ({size} bytes): só o início foi lido"))
            text = head.decode("utf-8", errors="replace")
            if rel == "SKILL.md":
                scan_frontmatter(rel, text, out)
            scan_text(rel, text, out)
            if os.access(full, os.X_OK) and not text.startswith("#!"):
                out.append(Finding("LOW", "EXEC-BIT", rel, 0, "arquivo executável sem shebang"))
    return out


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="Triagem estática de skills de agentes (prompt injection e afins).")
    ap.add_argument("dirs", nargs="+", help="diretórios de skill (com SKILL.md)")
    ap.add_argument("--json", action="store_true", help="saída em JSON")
    ap.add_argument("--name", help="nome da skill para o arquivo de exceções (padrão: nome do diretório)")
    ap.add_argument("--allow", help="arquivo de exceções revisadas")
    ap.add_argument("--min", default="LOW", choices=list(SEVERITY_ORDER), help="severidade mínima exibida")
    args = ap.parse_args(argv)

    allow = load_allow(args.allow)
    report, worst = [], -1
    for d in args.dirs:
        if not os.path.isdir(d):
            print(f"skill_scan: diretório inexistente: {d}", file=sys.stderr)
            return 3
        skill = args.name or os.path.basename(os.path.realpath(d))
        found = [f for f in scan_dir(d) if not allowed(allow, skill, f)]
        found.sort(key=lambda f: (-SEVERITY_ORDER[f.severity], f.path, f.line))
        for f in found:
            worst = max(worst, SEVERITY_ORDER[f.severity])
        report.append((skill, d, found))

    floor = SEVERITY_ORDER[args.min]
    if args.json:
        json.dump([{"skill": s, "dir": d, "findings": [f.as_dict() for f in fs]} for s, d, fs in report],
                  sys.stdout, ensure_ascii=False, indent=2)
        print()
    else:
        for skill, d, found in report:
            shown = [f for f in found if SEVERITY_ORDER[f.severity] >= floor]
            counts = {s: sum(1 for f in found if f.severity == s) for s in ("HIGH", "MEDIUM", "LOW")}
            print(f"[{skill}] {d}: HIGH={counts['HIGH']} MEDIUM={counts['MEDIUM']} LOW={counts['LOW']}")
            for f in shown:
                loc = f"{f.path}:{f.line}" if f.line else f.path
                print(f"  {f.severity:<6} {f.rule:<15} {loc}: {f.message}")
                if f.excerpt:
                    print(f"         > {f.excerpt}")
    if worst >= SEVERITY_ORDER["HIGH"]:
        return 2
    if worst == SEVERITY_ORDER["MEDIUM"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
