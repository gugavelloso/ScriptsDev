# 🚀 **README.md — Setup Completo WSL2 + Ubuntu + Docker + GitHub**

**Ambiente full-stack automatizado em 20 minutos**  
*Docker CE -  GitHub SSH -  Node.js LTS -  Python -  Make*



***

## 📋 **Pré-requisitos**
```
✅ Windows 11+ (build 22000+) — Win+R → winver
✅ PowerShell **Administrador**
✅ Internet estável
✅ 4GB+ RAM livre
```

***

## 🎯 **FASE 1: Windows — Instalar WSL2 + Ubuntu LTS**

### 1.1 PowerShell como **Admin**
```powershell
cd ~/Downloads
.\instalacao_wsl2_windows.ps1
```

### 1.2 **REINICIAR Windows**

### 1.3 Primeiro boot Ubuntu
```
Menu Iniciar → "Ubuntu"
```
```
Enter new UNIX username: seuusuario
Enter new UNIX password: ********
```

**Teste:** `whoami`

***

## 🛠️ **FASE 2: Linux — Preparar scripts**

```bash
mkdir -p ~/dev-setup && cd ~/dev-setup

# Copie os 4 arquivos:
# packages.conf, install-dev-tools.sh, github-full-setup.sh, test-github-ssh.sh

ls -la *.sh *.conf  # 4 arquivos
chmod +x *.sh
```

***

## ⚙️ **FASE 3: Instalar ferramentas** `install-dev-tools.sh`

### 3.1 Dry-run (simular)
```bash
./install-dev-tools.sh --dry-run
```

### 3.2 Instalar
```bash
sudo ./install-dev-tools.sh
```

### 3.3 Docker sem sudo
```bash
newgrp docker
docker run hello-world
```

***

## 🔑 **FASE 4: GitHub SSH** `github-full-setup.sh`

```bash
sudo ./github-full-setup.sh
```

**Digite:**
```
Email: seuemail@exemplo.com
Username: seuusuario  
Nome: Seu Nome
Método: 1 (CLI web)
```

**Esperado:**
```
✅ Hi seuusuario! You've successfully authenticated
```

***

## ✅ **FASE 5: Validar** `test-github-ssh.sh`

```bash
./test-github-ssh.sh
```

**Esperado:**
```
PASS: 24   FAIL: 0   WARN: 0
✅ Ambiente validado!
```

***

## 🚀 **FASE 6: Projeto**

```bash
cd ~
gh repo clone seuusuario/projeto
cd projeto

cp .env.example .env
nano .env
make up
```

***

## 📁 **Estrutura**
```
~/dev-setup/
├── packages.conf           # 👈 Edite aqui novos pacotes
├── install-dev-tools.sh    # Docker/Node/Python/Git
├── github-full-setup.sh    # GitHub SSH
└── test-github-ssh.sh      # Validação
```

***

## 🔧 **Manutenção**
| Ação | Comando |
|------|---------|
| Atualizar | `sudo ./install-dev-tools.sh` |
| Novo pacote | Edite `packages.conf` |
| Status | `./test-github-ssh.sh` |
| Chaves | `gh ssh-key list` |

***

## ❗ **Troubleshooting**
| Erro | Fix |
|------|-----|
| `docker permission` | `newgrp docker` |
| `ssh Permission denied` | `./test-github-ssh.sh` |
| FAIL no teste | Siga instruções coloridas |

***

**Pronto em 20 min!** 🎉  
*Docker oficial  -  GitHub CLI  -  WSL2 Microsoft* [docs.docker](https://docs.docker.com/engine/install/ubuntu/)
