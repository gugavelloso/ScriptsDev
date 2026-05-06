#!/usr/bin/env bash
# =============================================================================
# test-github-ssh.sh — Suite de testes para validar o ambiente Git/SSH/GitHub
# Executa sem modificar nenhuma configuração (somente leitura)
# =============================================================================

set -euo pipefail

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

PASS=0; FAIL=0; WARN=0

ok()   { echo -e "  ${GREEN}[PASS]${NC} $*"; ((PASS++)); }
fail() { echo -e "  ${RED}[FAIL]${NC} $*"; ((FAIL++)); }
warn() { echo -e "  ${YELLOW}[WARN]${NC} $*"; ((WARN++)); }
section() { echo -e "\n${BOLD}${CYAN}▶ $*${NC}"; }

echo -e "${BOLD}${CYAN}══════════════════════════════════════════════${NC}"
echo -e "${BOLD}${CYAN}   Auditoria: Git + GitHub CLI + SSH — Ubuntu  ${NC}"
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════${NC}"

# ── 1. Pacotes instalados ─────────────────────────────────────────────────────
section "1. Pacotes instalados"
for pkg in git gh curl jq openssh-client shellcheck; do
    if command -v "$pkg" &>/dev/null; then
        ok "$pkg instalado: $($pkg --version 2>/dev/null | head -1 || echo 'ok')"
    else
        fail "$pkg NÃO encontrado no PATH"
    fi
done

# ── 2. Versões mínimas ────────────────────────────────────────────────────────
section "2. Versões mínimas recomendadas"
GIT_VER=$(git --version | grep -oP '\d+\.\d+' | head -1)
GIT_MAJOR=$(echo "$GIT_VER" | cut -d. -f1)
GIT_MINOR=$(echo "$GIT_VER" | cut -d. -f2)
if [[ "$GIT_MAJOR" -ge 2 && "$GIT_MINOR" -ge 39 ]]; then
    ok "Git versão $GIT_VER (≥ 2.39 recomendado)"
else
    warn "Git versão $GIT_VER (recomenda-se ≥ 2.39)"
fi

# ── 3. Configuração global do Git ─────────────────────────────────────────────
section "3. Configuração global do Git"
GIT_NAME=$(git config --global user.name  2>/dev/null || echo "")
GIT_EMAIL=$(git config --global user.email 2>/dev/null || echo "")
GIT_BRANCH=$(git config --global init.defaultBranch 2>/dev/null || echo "")

[[ -n "$GIT_NAME"   ]] && ok "user.name  = '$GIT_NAME'"   || fail "user.name não configurado"
[[ -n "$GIT_EMAIL"  ]] && ok "user.email = '$GIT_EMAIL'"  || fail "user.email não configurado"
[[ "$GIT_BRANCH" == "main" ]] && ok "init.defaultBranch = main" || warn "init.defaultBranch = '$GIT_BRANCH' (recomendado: main)"

# Valida formato do email
if echo "$GIT_EMAIL" | grep -qE '^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$'; then
    ok "Formato do email válido"
else
    fail "Formato do email inválido: '$GIT_EMAIL'"
fi

# ── 4. Chaves SSH ─────────────────────────────────────────────────────────────
section "4. Chaves SSH"
SSH_DIR="$HOME/.ssh"
KEY_PATH="$SSH_DIR/id_ed25519"

# Diretório .ssh
if [[ -d "$SSH_DIR" ]]; then
    SSHDIR_PERM=$(stat -c "%a" "$SSH_DIR")
    [[ "$SSHDIR_PERM" == "700" ]] \
        && ok "~/.ssh permissão: $SSHDIR_PERM (correto)" \
        || fail "~/.ssh permissão: $SSHDIR_PERM (deve ser 700)"
else
    fail "Diretório ~/.ssh não existe"
fi

# Chave privada
if [[ -f "$KEY_PATH" ]]; then
    KEY_PERM=$(stat -c "%a" "$KEY_PATH")
    [[ "$KEY_PERM" == "600" ]] \
        && ok "id_ed25519 permissão: $KEY_PERM (correto)" \
        || fail "id_ed25519 permissão: $KEY_PERM (deve ser 600)"

    # Verificar tipo da chave
    KEY_TYPE=$(ssh-keygen -lf "$KEY_PATH.pub" 2>/dev/null | awk '{print $4}' || echo "")
    [[ "$KEY_TYPE" == "(ED25519)" ]] \
        && ok "Tipo de chave: ED25519 (recomendado pelo GitHub)" \
        || warn "Tipo de chave: $KEY_TYPE"

    FINGERPRINT=$(ssh-keygen -lf "$KEY_PATH.pub" 2>/dev/null | awk '{print $2}')
    ok "Fingerprint: $FINGERPRINT"
else
    fail "Chave SSH $KEY_PATH não encontrada"
fi

# Chave pública
if [[ -f "$KEY_PATH.pub" ]]; then
    PUB_PERM=$(stat -c "%a" "$KEY_PATH.pub")
    [[ "$PUB_PERM" == "644" ]] \
        && ok "id_ed25519.pub permissão: $PUB_PERM (correto)" \
        || warn "id_ed25519.pub permissão: $PUB_PERM (deve ser 644)"
else
    fail "Chave pública $KEY_PATH.pub não encontrada"
fi

# ~/.ssh/config
if grep -q "Host github.com" "$SSH_DIR/config" 2>/dev/null; then
    ok "~/.ssh/config: bloco 'Host github.com' presente"
    CONFIG_PERM=$(stat -c "%a" "$SSH_DIR/config")
    [[ "$CONFIG_PERM" == "600" ]] \
        && ok "~/.ssh/config permissão: $CONFIG_PERM (correto)" \
        || warn "~/.ssh/config permissão: $CONFIG_PERM (deve ser 600)"
else
    warn "~/.ssh/config: bloco 'Host github.com' ausente"
fi

# ── 5. ssh-agent ─────────────────────────────────────────────────────────────
section "5. ssh-agent"
if [[ -n "${SSH_AUTH_SOCK:-}" ]] && ssh-add -l &>/dev/null; then
    ok "ssh-agent ativo e com chaves carregadas:"
    ssh-add -l | while IFS= read -r line; do
        echo -e "    ${CYAN}$line${NC}"
    done
else
    warn "ssh-agent não ativo ou sem chaves carregadas"
fi

# ── 6. Conectividade de rede ─────────────────────────────────────────────────
section "6. Conectividade com GitHub"
GITHUB_HTTP=$(curl -s --max-time 10 -o /dev/null -w "%{http_code}" https://github.com || echo "ERR")
[[ "$GITHUB_HTTP" =~ ^(200|301|302)$ ]] \
    && ok "HTTPS github.com: HTTP $GITHUB_HTTP" \
    || fail "HTTPS github.com: falhou (HTTP $GITHUB_HTTP)"

# Teste porta SSH 22
if nc -z -w 5 github.com 22 2>/dev/null; then
    ok "Porta 22 (SSH) para github.com: acessível"
else
    fail "Porta 22 (SSH) para github.com: bloqueada (firewall/proxy?)"
fi

# ── 7. Teste de autenticação SSH ─────────────────────────────────────────────
section "7. Autenticação SSH com GitHub"
SSH_RESULT=$(ssh -T git@github.com \
    -o StrictHostKeyChecking=accept-new \
    -o ConnectTimeout=10 2>&1 || true)

if echo "$SSH_RESULT" | grep -q "successfully authenticated"; then
    ok "SSH autenticado com sucesso: $SSH_RESULT"
else
    fail "SSH não autenticado. Resposta: $SSH_RESULT"
fi

# ── 8. GitHub CLI ─────────────────────────────────────────────────────────────
section "8. GitHub CLI (gh)"
if command -v gh &>/dev/null; then
    GH_AUTH=$(gh auth status 2>&1 || true)
    if echo "$GH_AUTH" | grep -q "Logged in"; then
        ok "gh CLI autenticado:"
        echo "$GH_AUTH" | grep -E "Logged|Token|Git protocol|Account" | while IFS= read -r line; do
            echo -e "    ${CYAN}${line// /}${NC}"
        done
    else
        warn "gh CLI não autenticado. Execute: gh auth login"
    fi

    # Listar chaves SSH registradas
    info_keys=$(gh ssh-key list 2>/dev/null || true)
    if [[ -n "$info_keys" ]]; then
        ok "Chaves SSH registradas no GitHub:"
        echo "$info_keys" | while IFS= read -r line; do
            echo -e "    ${CYAN}$line${NC}"
        done
    else
        warn "Nenhuma chave SSH registrada ou sem autenticação gh."
    fi
fi

# ── 9. NTP / Relógio ─────────────────────────────────────────────────────────
section "9. Sincronização de horário (NTP)"
if command -v timedatectl &>/dev/null; then
    NTP_SYNC=$(timedatectl show --property=NTPSynchronized --value 2>/dev/null || echo "unknown")
    SYS_TIME=$(date -u '+%Y-%m-%d %H:%M:%S UTC')
    if [[ "$NTP_SYNC" == "yes" ]]; then
        ok "NTP sincronizado. Hora do sistema: $SYS_TIME"
    else
        fail "NTP NÃO sincronizado. Hora: $SYS_TIME — pode causar falha em SSL"
    fi
    timedatectl status 2>/dev/null | grep -E "Local time|Universal|RTC|NTP|Time zone" | while IFS= read -r line; do
        echo -e "    ${CYAN}$line${NC}"
    done
else
    warn "timedatectl não disponível"
fi

# ── 10. ShellCheck no script de setup ────────────────────────────────────────
section "10. Análise estática com ShellCheck"
SETUP_SCRIPT="$(dirname "$0")/github-full-setup.sh"
if [[ -f "$SETUP_SCRIPT" ]] && command -v shellcheck &>/dev/null; then
    if shellcheck -S warning "$SETUP_SCRIPT" 2>/dev/null; then
        ok "ShellCheck: nenhum warning crítico em github-full-setup.sh"
    else
        warn "ShellCheck encontrou avisos em github-full-setup.sh"
    fi
else
    warn "github-full-setup.sh não encontrado ao lado deste script, ou shellcheck ausente."
fi

# ── Resultado final ───────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}══════════════════════════════════════════════${NC}"
echo -e "${BOLD}  Resultado da Auditoria${NC}"
echo -e "${BOLD}══════════════════════════════════════════════${NC}"
echo -e "  ${GREEN}PASS: $PASS${NC}   ${RED}FAIL: $FAIL${NC}   ${YELLOW}WARN: $WARN${NC}"
echo ""

if [[ "$FAIL" -eq 0 ]]; then
    echo -e "${GREEN}✅ Ambiente validado com sucesso!${NC}"
else
    echo -e "${RED}❌ $FAIL teste(s) falharam. Corrija antes de usar.${NC}"
    exit 1
fi
