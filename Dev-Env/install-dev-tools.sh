#!/usr/bin/env bash
set -Eeuo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF_FILE="${BASE_DIR}/packages.conf"

STATE_DIR="/var/local/dev-bootstrap"
STATE_FILE="${STATE_DIR}/first-run.done"

DOCKER_KEYRING="/etc/apt/keyrings/docker.asc"
DOCKER_LIST_FILE="/etc/apt/sources.list.d/docker.sources"

GH_KEYRING="/etc/apt/keyrings/githubcli-archive-keyring.gpg"
GH_LIST_FILE="/etc/apt/sources.list.d/github-cli.list"

DRY_RUN=false
VERBOSE=false

log()  { echo -e "\033[1;34m[INFO]\033[0m $*"; }
warn() { echo -e "\033[1;33m[WARN]\033[0m $*"; }
ok()   { echo -e "\033[1;32m[OK]\033[0m $*"; }
err()  { echo -e "\033[1;31m[ERRO]\033[0m $*" >&2; }

usage() {
  cat <<EOF
Uso: ./install-dev-tools-4.sh [--dry-run] [--verbose]

Opções:
  --dry-run   Mostra as ações sem executar alterações no sistema
  --verbose   Mostra os comandos executados
  -h, --help  Exibe esta ajuda
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) DRY_RUN=true ;;
      --verbose) VERBOSE=true ;;
      -h|--help) usage; exit 0 ;;
      *) err "Argumento inválido: $1"; usage; exit 1 ;;
    esac
    shift
  done
}

run_cmd() {
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] $*"
    return 0
  fi

  if [[ "$VERBOSE" == "true" ]]; then
    echo "+ $*"
  fi

  eval "$@"
}

require_sudo() {
  if [[ "$DRY_RUN" == "true" ]]; then
    log "Modo dry-run ativado; validação sudo ignorada."
    return 0
  fi

  sudo -v
}

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

is_pkg_installed() {
  dpkg -s "$1" >/dev/null 2>&1
}

load_config() {
  if [[ ! -f "$CONF_FILE" ]]; then
    err "Arquivo de configuração não encontrado: $CONF_FILE"
    exit 1
  fi

  # shellcheck source=/dev/null
  source "$CONF_FILE"
}

apt_install_if_missing() {
  local pkg="$1"

  [[ -z "$pkg" ]] && return 0

  if is_pkg_installed "$pkg"; then
    ok "Já instalado: $pkg"
  else
    log "Instalando: $pkg"
    run_cmd "sudo DEBIAN_FRONTEND=noninteractive apt install -y '$pkg'"
  fi
}

first_run_update() {
  run_cmd "sudo mkdir -p '$STATE_DIR'"
  run_cmd "sudo chmod 755 '$STATE_DIR'"

  if [[ ! -f "$STATE_FILE" ]]; then
    log "Primeira execução detectada."
  else
    log "Execução posterior detectada."
  fi

  log "Atualizando repositórios..."
  run_cmd "sudo apt update"

  log "Atualizando pacotes..."
  run_cmd "sudo DEBIAN_FRONTEND=noninteractive apt upgrade -y"

  if [[ ! -f "$STATE_FILE" ]]; then
    run_cmd "sudo touch '$STATE_FILE'"
  fi
}

install_list() {
  local label="$1"
  shift || true
  local -a pkgs=("$@")

  log "Processando: $label"

  for pkg in "${pkgs[@]}"; do
    [[ -n "$pkg" ]] && apt_install_if_missing "$pkg"
  done
}

remove_docker_conflicts() {
  local conflicts=(
    docker.io
    docker-compose
    docker-compose-v2
    docker-doc
    podman-docker
    containerd
    runc
  )

  local to_remove=()

  for pkg in "${conflicts[@]}"; do
    if is_pkg_installed "$pkg"; then
      to_remove+=("$pkg")
    fi
  done

  if [[ ${#to_remove[@]} -gt 0 ]]; then
    warn "Removendo conflitos do Docker: ${to_remove[*]}"
    run_cmd "sudo DEBIAN_FRONTEND=noninteractive apt remove -y ${to_remove[*]}"
  else
    ok "Nenhum conflito de Docker encontrado."
  fi
}

setup_docker_repo() {
  if [[ -f "$DOCKER_LIST_FILE" && -f "$DOCKER_KEYRING" ]]; then
    ok "Repositório oficial do Docker já configurado."
    return
  fi

  log "Configurando repositório oficial do Docker..."
  run_cmd "sudo install -m 0755 -d /etc/apt/keyrings"
  run_cmd "sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o '$DOCKER_KEYRING'"
  run_cmd "sudo chmod a+r '$DOCKER_KEYRING'"

  local suite arch
  suite="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
  arch="$(dpkg --print-architecture)"

  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] criar $DOCKER_LIST_FILE para $suite/$arch"
  else
    sudo tee "$DOCKER_LIST_FILE" >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${suite}
Components: stable
Architectures: ${arch}
Signed-By: ${DOCKER_KEYRING}
EOF
  fi

  run_cmd "sudo apt update"
}

setup_github_cli_repo() {
  if [[ -f "$GH_KEYRING" && -f "$GH_LIST_FILE" ]]; then
    ok "Repositório oficial do GitHub CLI já configurado."
    return
  fi

  log "Configurando repositório oficial do GitHub CLI..."
  run_cmd "sudo mkdir -p -m 755 /etc/apt/keyrings"
  run_cmd "curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee '$GH_KEYRING' >/dev/null"
  run_cmd "sudo chmod go+r '$GH_KEYRING'"

  local arch
  arch="$(dpkg --print-architecture)"

  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] criar $GH_LIST_FILE para $arch"
  else
    echo "deb [arch=${arch} signed-by=${GH_KEYRING}] https://cli.github.com/packages stable main" | sudo tee "$GH_LIST_FILE" >/dev/null
  fi

  run_cmd "sudo apt update"
}

install_node_lts_if_missing() {
  local channel="${NODEJS_CHANNEL:-lts}"

  if command_exists node && command_exists npm; then
    ok "Node.js e npm já instalados."
    return
  fi

  warn "Node.js/npm ausentes. Instalando via NodeSource (${channel})..."

  case "$channel" in
    lts)
      run_cmd "curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -"
      ;;
    current)
      run_cmd "curl -fsSL https://deb.nodesource.com/setup_current.x | sudo -E bash -"
      ;;
    20|20.x)
      run_cmd "curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -"
      ;;
    22|22.x)
      run_cmd "curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -"
      ;;
    *)
      err "Canal Node.js inválido: $channel"
      exit 1
      ;;
  esac

  run_cmd "sudo DEBIAN_FRONTEND=noninteractive apt install -y nodejs"
}

post_docker_setup() {
  if ! command_exists docker && [[ "$DRY_RUN" != "true" ]]; then
    warn "Docker ainda não está disponível para pós-configuração."
    return
  fi

  if ! getent group docker >/dev/null 2>&1; then
    run_cmd "sudo groupadd docker"
  fi

  if id -nG "$USER" | grep -qw docker; then
    ok "Usuário já pertence ao grupo docker."
  else
    run_cmd "sudo usermod -aG docker '$USER'"
    warn "Faça logout/login ou rode: newgrp docker"
  fi

  run_cmd "sudo systemctl enable --now docker || true"
}

show_summary() {
  echo
  log "Resumo das versões instaladas"
  command_exists python3 && python3 --version || true
  command_exists pip3 && pip3 --version || true
  command_exists git && git --version || true
  command_exists gh && gh --version | head -n 1 || true
  command_exists make && make --version | head -n 1 || true
  command_exists node && node --version || true
  command_exists npm && npm --version || true
  command_exists docker && docker --version || true
  command_exists docker && docker compose version || true
}

print_next_steps() {
  cat <<EOF

Próxima ordem recomendada:
  1) ./install-dev-tools-4.sh --dry-run
  2) sudo ./install-dev-tools-4.sh
  3) newgrp docker
  4) ./github-full-setup-3.sh
  5) ./test-github-ssh-2.sh
EOF
}

main() {
  parse_args "$@"
  require_sudo
  load_config
  first_run_update

  install_list "Pacotes gerais" "${APT_PACKAGES[@]:-}"
  install_list "Pacotes extras" "${EXTRA_PACKAGES[@]:-}"

  remove_docker_conflicts
  setup_docker_repo
  install_list "Pacotes Docker" "${DOCKER_PACKAGES[@]:-}"

  if [[ "${INSTALL_GITHUB_CLI:-true}" == "true" ]]; then
    setup_github_cli_repo
    apt_install_if_missing gh
  else
    warn "GitHub CLI desabilitado em packages.conf"
  fi

  if [[ "${INSTALL_NODEJS:-true}" == "true" ]]; then
    install_node_lts_if_missing
  else
    warn "Node.js desabilitado em packages.conf"
  fi

  post_docker_setup
  show_summary
  ok "Instalação concluída."
  print_next_steps
}

main "$@"
