# Script de instalação automática do WSL 2 + Ubuntu LTS (PowerShell)
# Certifique-se de executar em uma janela do PowerShell com privilégios de Administrador.

# 1. Verificação de privilégios administrativos
if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "ERRO: Este script requer execução em modo Administrador (elevado)." -ForegroundColor Red
    Write-Host "Por favor, reinicie o PowerShell como Administrador e execute o script novamente."
    exit 1
}

# 2. Verificação da versão do Windows (necessário Windows 11 ou superior para WSL 2)
$osBuild = (Get-ComputerInfo).OsHardwareAbstractionLayer.Split()[2]
# Acima buscamos o número de build do sistema (ex.: 22000 para Windows 11). Alternativamente:
# $osBuild = (Get-ComputerInfo).WindowsVersion
if ([int]$osBuild -lt 22000) {
    Write-Host "ERRO: Este script requer Windows 11 ou superior (build 22000+). Sistema atual: Build $osBuild." -ForegroundColor Red
    Write-Host "Atualize o Windows para uma versão compatível antes de prosseguir com a instalação do WSL 2."
    exit 1
}

# 3. Verificação de componentes WSL já instalados
$wslFeature   = Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux
$vmPlatform   = Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform
$wslInstalled = ($wslFeature.State -eq "Enabled" -and $vmPlatform.State -eq "Enabled")

# Verifica também se já existe alguma distribuição instalada
$distrosList = wsl -l -q 2>$null   # lista nomes de distribuições (quiet mode)
$noDistros   = ($LastExitCode -eq 0) -and ($distrosList -eq $null -or $distrosList.Trim() -eq "")

# 4. Instalação do WSL e da distribuição Linux (Ubuntu LTS) conforme a necessidade
if (-not $wslInstalled) {
    Write-Host "Habilitando componentes do WSL e instalando distribuição padrão (Ubuntu)..." -ForegroundColor Cyan
    wsl --install
    if ($LastExitCode -ne 0) {
        Write-Host "Erro durante 'wsl --install'. Consulte a saída acima para detalhes." -ForegroundColor Red
        exit $LastExitCode
    }
    # Neste ponto, o comando acima deve habilitar WSL, VM Platform, instalar o kernel do WSL e a distro Ubuntu padrão.
    $rebootNeeded = $true  # Após habilitar recursos do sistema, geralmente é preciso reiniciar.
} else {
    Write-Host "Componentes principais do WSL já estão habilitados no sistema." -ForegroundColor Yellow

    # Se nenhuma distribuição Linux estiver instalada, instala a distribuição Ubuntu LTS mais recente
    if ($noDistros) {
        Write-Host "Nenhuma distribuição Linux encontrada. Instalando Ubuntu LTS padrão..." -ForegroundColor Cyan
        wsl --install -d Ubuntu
        if ($LastExitCode -ne 0) {
            Write-Host "Erro ao instalar a distribuição Ubuntu. Saída acima pode conter detalhes." -ForegroundColor Red
            # Mesmo se falhar, continuar para definir versão padrão ou update se aplicável
        } else {
            $rebootNeeded = $true  # Provavelmente não precisa reiniciar só para distro, mas definimos por precaução
        }
    } else {
        Write-Host "Distribuição Linux já instalada: $distrosList" -ForegroundColor Yellow
    }

    # Atualiza componentes do WSL (kernel e toolset) para a versão mais recente, se disponível
    Write-Host "Verificando atualizações do WSL (kernel)..." -ForegroundColor Cyan
    wsl --update
}

# 5. Define WSL 2 como versão padrão (para futuras distribuições)
Write-Host "Definindo WSL 2 como versão padrão para novas distribuições..." -ForegroundColor Cyan
wsl --set-default-version 2

# 6. Mensagem final ao usuário
if ($rebootNeeded) {
    Write-Host "`nProcedimento de instalação concluído. **Reinicie o sistema** para finalizar a configuração do WSL 2." -ForegroundColor Green
    Write-Host "Após reiniciar, abra o Ubuntu para concluir a instalação (configuração de usuário Linux)."
} else {
    Write-Host "`nProcedimento concluído. O WSL 2 e a distribuição Ubuntu estão prontos para uso!" -ForegroundColor Green
}