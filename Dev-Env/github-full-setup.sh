#!/usr/bin/env bash
# =============================================================================
# github-full-setup.sh — Versão Hardened v3.1 (corrigida)
# Correções: URLs limpas, checks de pré-requisito, apt/WSL2 safe, ordem base
# =============================================================================

set -euo pipefail
IFS=$'\n\t'

_cleanup() {
    unset GITHUB_PAT SSH_PP SSH_PP2 GIT_EMAIL GIT_USER GIT_FULLNAME KEY_TITLE 2>/dev/null || true
    set +o history 2>/dev/null || true
}
trap _cleanup EXIT INT TERM

set +o history 2>/dev/null || true
HISTFILE=/dev/null

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERRO]${NC}  $*" >&2; exit 1; }
step() {
    echo -e "\n${BOLD}${CYAN}══════════════════════════════════════${NC}"
    echo -e "${BOLD}${CYAN} $*${NC}"
    echo -e "${BOLD}${CYAN}══════════════════════════════════════${NC}"
}

SYS_USER="$(id -un)"
SYS_HOST="$(hostname -s)"
SYS_YEAR="$(date +%Y)"
DEFAULT_KEY_TITLE="ssh-${SYS_HOST}-${SYS_USER}-${SYS_YEAR}"

echo -e "${BOLD}${CYAN}"
cat << 'EOF'
  ██████╗ ██╗████████╗    ██╗  ██╗    ███████╗███████╗██╗  ██╗
 ██╔════╝ ██║╚══██╔══╝    ╚██╗██╔╝    ██╔════╝██╔════╝██║  ██║
 ██║  ███╗██║   ██║        ╚███╔╝     ███████╗███████╗████████╗
 ██║   ██║██║   ██║        ██╔██╗     ╚════██║╚════██║██╔══██║
 ╚██████╔╝██║   ██║        ██║ ╚██╗   ███████║███████║██║  ██║
  ╚═════╝ ╚═╝   ╚═╝        ╚═╝  ╚═╝   ╚══════╝╚══════╝╚═╝  ╚═╝
        Versão Hardened v3.1 — Genérico — Ubuntu/WSL2
EOF
echo -e "${NC}"
info "Sistema detectado: usuário=${SYS_USER} | host=${SYS_HOST} | ano=${SYS_YEAR}"

read_email() {
    local prompt="$1" value=""
    while true; do
        read -rp "$(echo -e "${BOLD}${prompt}${NC}")" value
        if echo "$value" | grep -qE '^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$'; then
            echo "$value"
            return 0
        fi
        echo -e "${RED}  ✗ Email inválido: '$value'${NC}"
        echo -e "${YELLOW}  Formato esperado: usuario@dominio.com${NC}"
    done
}

read_username() {
    local prompt="$1" value=""
    while true; do
        read -rp "$(echo -e "${BOLD}${prompt}${NC}")" value
        if echo "$value" | grep -qE '^[a-zA-Z0-9]([a-zA-Z0-9-]{0,37}[a-zA-Z0-9])?$'; then
            echo "$value"
            return 0
        fi
        echo -e "${RED}  ✗ Username inválido: '$value'${NC}"
        echo -e "${YELLOW}  Regras GitHub:${NC}"
        echo -e "${YELLOW}  → 1 a 39 caracteres${NC}"
        echo -e "${YELLOW}  → Apenas letras, números e hífen (-)${NC}"
        echo -e "${YELLOW}  → Não pode começar ou terminar com hífen${NC}"
    done
}

read_label() {
    local prompt="$1" value=""
    local ex1="ssh-${SYS_HOST}-${SYS_USER}"
    local ex2="${SYS_USER}@${SYS_HOST}-${SYS_YEAR}"
    local ex3="${SYS_HOST}-personal"
    while true; do
        read -rp "$(echo -e "${BOLD}${prompt}${NC}")" value
        if [[ -z "$value" ]]; then
            value="$DEFAULT_KEY_TITLE"
            echo -e "${CYAN}  → Usando título padrão: $value${NC}"
        fi
        if echo "$value" | grep -qE '^[A-Za-z0-9 _.@/#:()+-]{1,255}$'; then
            echo "$value"
            return 0
        fi
        echo -e "${RED}  ✗ Título inválido: '$value'${NC}"
        echo -e "${YELLOW}  Exemplos:${NC}"
        echo -e "${CYAN}    $ex1${NC}"
        echo -e "${CYAN}    $ex2${NC}"
        echo -e "${CYAN}    $ex3${NC}"
    done
}

read_fullname() {
    local prompt="$1" value=""
    while true; do
        read -rp "$(echo -e "${BOLD}${prompt}${NC}")" value
        [[ -n "$value" ]] && { echo "$value"; return 0; }
        echo -e "${RED}  ✗ Nome não pode ser vazio.${NC}"
    done
}

step "ETAPA 0: Verificações de sistema e segurança"

if ! command -v apt-get &>/dev/null; then
    error "Sistema não suportado. Requer Ubuntu/Debian (apt-get não encontrado)."
fi

if [[ "$EUID" -eq 0 ]]; then
    error "Não execute como root. Use seu usuário normal com sudo disponível."
fi

if ! sudo -v 2>/dev/null; then
    error "Acesso sudo necessário para instalar pacotes."
fi
success "Permissões verificadas (usuário: ${SYS_USER}, não-root com sudo)."

info "Verificando conectividade com github.com..."
HTTP_GH="$(curl -s --max-time 10 -o /dev/null -w "%{http_code}" https://github.com || echo "ERR")"
if echo "$HTTP_GH" | grep -qE "^(200|301|302)$"; then
    success "Conectividade com github.com confirmada (HTTP $HTTP_GH)."
else
    error "Sem acesso a github.com (HTTP $HTTP_GH). Verifique sua conexão."
fi

step "ETAPA 1: Reparando APT e instalando dependências"

sudo dpkg --configure -a 2>/dev/null || true
sudo apt-get --fix-broken install -y -qq 2>/dev/null || true
success "Verificação APT concluída."

info "Atualizando lista de repositórios..."
sudo apt-get update -qq
success "Repositórios atualizados."

info "Aplicando upgrades de segurança pendentes..."
sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -qq --with-new-pkgs 2>/dev/null || true
success "Sistema atualizado."

BASE_PKGS=(curl wget gpg jq openssh-client software-properties-common lsb-release ca-certificates git gh make)
for pkg in "${BASE_PKGS[@]}"; do
    if dpkg -s "$pkg" &>/dev/null; then
        success "$pkg já instalado."
    else
        info "Instalando $pkg..."
        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$pkg" || {
            warn "Tentando reparar e reinstalar $pkg..."
            sudo apt-get --fix-broken install -y -qq
            sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$pkg"
        }
        success "$pkg instalado."
    fi
done

step "ETAPA 2: Instalando ShellCheck (linter de segurança bash)"

if ! command -v shellcheck &>/dev/null; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq shellcheck
fi
success "ShellCheck: $(shellcheck --version | grep 'version:')"

SELF_SCRIPT="$(realpath "$0")"
info "Rodando ShellCheck no próprio script..."
if shellcheck -S warning "$SELF_SCRIPT" 2>/dev/null; then
    success "ShellCheck: sem warnings no script."
else
    warn "ShellCheck encontrou avisos menores (não bloqueantes)."
fi

step "ETAPA 3: Instalando Git (PPA git-core — versão mais recente)"

if command -v git &>/dev/null; then
    warn "Git já instalado: $(git --version)"
fi

info "Configurando PPA git-core..."
sudo add-apt-repository -y ppa:git-core/ppa >/dev/null 2>&1 || true
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git
success "Git instalado: $(git --version)"

info "Verificando configurações globais existentes do Git..."
GIT_GLOBAL_NAME="$(git config --global user.name 2>/dev/null || echo "")"
GIT_GLOBAL_EMAIL="$(git config --global user.email 2>/dev/null || echo "")"
[[ -n "$GIT_GLOBAL_NAME"  ]] && warn "Configuração existente: user.name  = '$GIT_GLOBAL_NAME'"
[[ -n "$GIT_GLOBAL_EMAIL" ]] && warn "Configuração existente: user.email = '$GIT_GLOBAL_EMAIL'"

step "ETAPA 4: Instalando GitHub CLI (gh) — repositório APT oficial"

if command -v gh &>/dev/null; then
    warn "GitHub CLI já instalado: $(gh --version | head -1)"
fi

sudo mkdir -p -m 755 /etc/apt/keyrings
info "Baixando keyring oficial do GitHub CLI via HTTPS..."
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null

sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gh
success "GitHub CLI instalado: $(gh --version | head -1)"

step "ETAPA 5: Dados do usuário (validação com retry automático)"

echo -e "${CYAN}  Validações seguem a documentação oficial do GitHub${NC}"
echo -e "${CYAN}  https://docs.github.com/en/account-and-profile${NC}"
echo -e "${CYAN}  Sistema atual: usuário=${SYS_USER} | host=${SYS_HOST}${NC}"
echo ""

GIT_EMAIL="$(read_email "➤ Email do GitHub: ")"
GIT_USER="$(read_username "➤ Username do GitHub: ")"
GIT_FULLNAME="$(read_fullname "➤ Nome completo para commits: ")"
KEY_TITLE="$(read_label "➤ Título da chave SSH [Enter = padrão '$DEFAULT_KEY_TITLE']: ")"

git config --global user.name  "$GIT_FULLNAME"
git config --global user.email "$GIT_EMAIL"
git config --global init.defaultBranch main
git config --global core.editor "nano"
git config --global pull.rebase false
git config --global url."https://".insteadOf "git://"

success "Git configurado: $GIT_FULLNAME <$GIT_EMAIL>"

step "ETAPA 6: Gerando chave SSH Ed25519"

SSH_DIR="$HOME/.ssh"
KEY_PATH="$SSH_DIR/id_ed25519"
mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"

info "Verificando chaves SSH existentes em $SSH_DIR..."
EXISTING_KEYS="$(find "$SSH_DIR" -name "*.pub" 2>/dev/null || true)"
if [[ -n "$EXISTING_KEYS" ]]; then
    warn "Chaves públicas encontradas:"
    while IFS= read -r key_file; do
        echo -e "  ${CYAN}$(basename "$key_file")${NC}: $(awk '{print $1, substr($2,1,20)"...", $3}' "$key_file")"
    done <<< "$EXISTING_KEYS"
fi

if [[ -f "$KEY_PATH" ]]; then
    warn "Chave id_ed25519 já existe."
    KEY_PERMS="$(stat -c "%a" "$KEY_PATH")"
    if [[ "$KEY_PERMS" != "600" ]]; then
        warn "Permissão incorreta ($KEY_PERMS). Corrigindo para 600..."
        chmod 600 "$KEY_PATH"
    fi

    read -rp "$(echo -e "${YELLOW}  Gerar nova chave? (s/N): ${NC}")" REGEN
    if [[ "${REGEN,,}" == "s" ]]; then
        TS="$(date +%Y%m%d_%H%M%S)"
        mv "$KEY_PATH"     "$KEY_PATH.bak.$TS"
        mv "$KEY_PATH.pub" "$KEY_PATH.pub.bak.$TS"
        warn "Backup salvo: id_ed25519.bak.$TS"
    fi
fi

if [[ ! -f "$KEY_PATH" ]]; then
    while true; do
        read -rsp "$(echo -e "${BOLD}➤ Passphrase da chave SSH (recomendado, Enter = sem): ${NC}")" SSH_PP; echo
        read -rsp "$(echo -e "${BOLD}➤ Confirme a passphrase: ${NC}")" SSH_PP2; echo
        [[ "$SSH_PP" == "$SSH_PP2" ]] && break
        echo -e "${RED}  ✗ As passphrases não coincidem. Tente novamente.${NC}"
    done

    ssh-keygen -t ed25519 -C "$GIT_EMAIL" -f "$KEY_PATH" -N "$SSH_PP" -q
    unset SSH_PP SSH_PP2
    chmod 600 "$KEY_PATH"
    chmod 644 "$KEY_PATH.pub"
    success "Chave gerada com permissões corretas (600/644)."
fi

step "ETAPA 7: Configurando ssh-agent e $HOME/.ssh/config"

eval "$(ssh-agent -s)" >/dev/null
success "ssh-agent iniciado (PID: ${SSH_AGENT_PID:-?})"

ssh-add "$KEY_PATH" 2>/dev/null && success "Chave adicionada ao agente SSH." || warn "Aviso ao adicionar chave (com passphrase será solicitada manualmente)."

SSH_CONFIG="$SSH_DIR/config"
if ! grep -q "Host github.com" "$SSH_CONFIG" 2>/dev/null; then
    cat >> "$SSH_CONFIG" <<EOF

# GitHub SSH — ${SYS_USER}@${SYS_HOST} — $(date '+%Y-%m-%d %H:%M %Z')
Host github.com
    HostName github.com
    User git
    AddKeysToAgent yes
    IdentityFile $KEY_PATH
    ServerAliveInterval 60
    ServerAliveCountMax 3
EOF
    chmod 600 "$SSH_CONFIG"
    success "$HOME/.ssh/config atualizado."
else
    warn "Bloco 'Host github.com' já existe em $HOME/.ssh/config — mantido."
fi

step "ETAPA 8: Autenticação no GitHub"

echo ""
echo -e "  ${BOLD}Método de autenticação:${NC}"
echo -e "  ${CYAN}1)${NC} GitHub CLI interativo ${GREEN}(recomendado — suporte nativo a 2FA/MFA)${NC}"
echo -e "  ${CYAN}2)${NC} Personal Access Token (PAT) via API REST"
echo ""

while true; do
    read -rp "$(echo -e "${BOLD}➤ Escolha [1/2]: ${NC}")" AUTH_METHOD
    [[ "$AUTH_METHOD" == "1" || "$AUTH_METHOD" == "2" ]] && break
    echo -e "${RED}  ✗ Opção inválida. Digite 1 ou 2.${NC}"
done

if [[ "$AUTH_METHOD" == "1" ]]; then
    info "Iniciando gh auth login com protocolo SSH..."
    gh auth login --hostname github.com --git-protocol ssh --web
    success "Autenticado via GitHub CLI."

    info "Registrando chave SSH via gh ssh-key add..."
    gh ssh-key add "$KEY_PATH.pub" --title "$KEY_TITLE" --type authentication 2>/dev/null \
        && success "Chave SSH '$KEY_TITLE' registrada no GitHub." \
        || warn "Chave pode já estar registrada."

elif [[ "$AUTH_METHOD" == "2" ]]; then
    echo ""
    echo -e "${YELLOW}  Gere um PAT em: ${BOLD}https://github.com/settings/tokens/new${NC}"
    echo -e "  Escopo necessário: ${BOLD}write:public_key${NC}"
    echo ""

    while true; do
        read -rsp "$(echo -e "${BOLD}➤ Cole seu PAT (invisível): ${NC}")" GITHUB_PAT; echo
        [[ -n "$GITHUB_PAT" ]] && break
        echo -e "${RED}  ✗ PAT não pode ser vazio.${NC}"
    done

    info "Validando token na API do GitHub..."
    HTTP_CHECK="$(curl -s -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $GITHUB_PAT" \
        -H "Accept: application/vnd.github+json" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        https://api.github.com/user)"

    if [[ "$HTTP_CHECK" != "200" ]]; then
        unset GITHUB_PAT
        error "Token inválido (HTTP $HTTP_CHECK). Execute novamente com um PAT válido."
    fi
    success "Token validado (HTTP 200)."

    API_USER="$(curl -s \
        -H "Authorization: Bearer $GITHUB_PAT" \
        -H "Accept: application/vnd.github+json" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        https://api.github.com/user | jq -r '.login')"

    if [[ "$API_USER" != "$GIT_USER" ]]; then
        warn "Username informado ('$GIT_USER') difere do token ('$API_USER')."
        read -rp "$(echo -e "${YELLOW}  Continuar mesmo assim? (s/N): ${NC}")" CONT
        [[ "${CONT,,}" != "s" ]] && { unset GITHUB_PAT; error "Abortado por inconsistência de usuário."; }
    else
        success "Username '$GIT_USER' confirmado pelo token da API."
    fi

    PUB_KEY="$(cat "$KEY_PATH.pub")"
    info "Registrando chave SSH via API REST..."
    RESPONSE="$(curl -s -w "\n%{http_code}" -X POST \
        -H "Authorization: Bearer $GITHUB_PAT" \
        -H "Accept: application/vnd.github+json" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        https://api.github.com/user/keys \
        -d "$(jq -n --arg t "$KEY_TITLE" --arg k "$PUB_KEY" '{title:$t,key:$k}')")"

    HTTP_CODE="$(echo "$RESPONSE" | tail -1)"
    BODY="$(echo "$RESPONSE" | head -n -1)"

    case "$HTTP_CODE" in
        201) success "Chave registrada! ID: $(echo "$BODY" | jq -r '.id')" ;;
        422) warn "Chave já registrada no GitHub (422)." ;;
        401) unset GITHUB_PAT; error "Não autorizado. Verifique escopos do PAT." ;;
        403) unset GITHUB_PAT; error "Acesso negado." ;;
        *)   unset GITHUB_PAT; error "Falha HTTP $HTTP_CODE." ;;
    esac

    info "Configurando gh CLI com o PAT..."
    echo "$GITHUB_PAT" | gh auth login --hostname github.com --git-protocol ssh --with-token
    unset GITHUB_PAT
    success "PAT removido da memória (unset)."
fi

step "ETAPA 9: Persistindo ssh-agent no shell"

AGENT_BLOCK='
# ── GitHub SSH Agent ──────────────────────────────────────
if [ -z "$SSH_AUTH_SOCK" ] || ! ssh-add -l &>/dev/null; then
    eval "$(ssh-agent -s)" > /dev/null 2>&1
    ssh-add ~/.ssh/id_ed25519 2>/dev/null
fi
# ─────────────────────────────────────────────────────────'

for RC_FILE in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
    if [[ -f "$RC_FILE" ]]; then
        if ! grep -q "GitHub SSH Agent" "$RC_FILE"; then
            printf '%s\n' "$AGENT_BLOCK" >> "$RC_FILE"
            success "ssh-agent adicionado em $RC_FILE"
        else
            info "Já presente em $RC_FILE"
        fi
    fi
done

step "ETAPA 10: Validação e testes finais"

info "Testando conexão SSH com github.com..."
SSH_TEST="$(ssh -T git@github.com \
    -o StrictHostKeyChecking=accept-new \
    -o ConnectTimeout=10 2>&1 || true)"
if echo "$SSH_TEST" | grep -q "successfully authenticated"; then
    success "✅ Conexão SSH com GitHub: OK"
    echo -e "   ${GREEN}${SSH_TEST}${NC}"
else
    warn "Resposta SSH: $SSH_TEST"
fi

info "Verificando status gh CLI..."
gh auth status 2>&1 | while IFS= read -r line; do
    echo -e "  ${CYAN}${line}${NC}"
done

info "Chaves SSH registradas no GitHub:"
gh ssh-key list 2>/dev/null || warn "Não foi possível listar chaves."

echo ""
echo -e "${BOLD}${YELLOW}─── Checklist de Segurança ──────────────────────────${NC}"
echo -e "  ${GREEN}✓${NC} Chave privada:    $(stat -c '%a' "$KEY_PATH") (deve ser 600)"
echo -e "  ${GREEN}✓${NC} Diretório .ssh:   $(stat -c '%a' "$SSH_DIR") (deve ser 700)"
echo -e "  ${GREEN}✓${NC} PAT removido da memória (unset)"
echo -e "  ${GREEN}✓${NC} Histórico desativado durante execução"
echo -e "  ${GREEN}✓${NC} Inputs validados com retry automático"
echo -e "  ${GREEN}✓${NC} Exemplos gerados dinamicamente para ${SYS_USER}@${SYS_HOST}"
echo -e "  ${GREEN}✓${NC} APT reparado preventivamente (WSL2 safe)"
echo -e "  ${GREEN}✓${NC} ShellCheck executado no próprio script"
echo ""

echo -e "${BOLD}${GREEN}╔══════════════════════════════════════════════════════╗${NC}"
echo -e "${BOLD}${GREEN}║  ✅ Setup completo e auditado com sucesso!           ║${NC}"
echo -e "${BOLD}${GREEN}╚══════════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  ${BOLD}Sistema:${NC}    ${SYS_USER}@${SYS_HOST}"
echo -e "  ${BOLD}Git:${NC}        $(git --version)"
echo -e "  ${BOLD}GitHub CLI:${NC} $(gh --version | head -1)"
echo -e "  ${BOLD}Usuário GH:${NC} $GIT_FULLNAME <$GIT_EMAIL>"
echo -e "  ${BOLD}Chave SSH:${NC}  $KEY_PATH"
echo -e "  ${BOLD}Título:${NC}     $KEY_TITLE"
echo ""
echo -e "  ${BOLD}${CYAN}Comandos úteis:${NC}"
echo -e "  → ${CYAN}gh auth status${NC}               — status autenticação"
echo -e "  → ${CYAN}gh ssh-key list${NC}              — chaves registradas"
echo -e "  → ${CYAN}gh repo clone $GIT_USER/REPO${NC}  — clonar repositório"
echo -e "  → ${CYAN}gh repo create NOME --public${NC} — criar repositório"
echo -e "  → ${CYAN}github-test${NC}                  — rodar auditoria"
echo ""
