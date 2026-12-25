# ====================================================================
#  PACK OTIMIZACAO + PVP BED WARS + LITEMATICA (FABRIC 1.21.11)
# ====================================================================
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$headers = @{ "User-Agent" = "CriasPack-Installer/1.0" }
$VersaoMC = "1.21.11"

# >>> SE SUBIR NO GITHUB, TROQUE USUARIO E REPO ABAIXO <<<
$GithubRawBase = "https://raw.githubusercontent.com/wojtylanacimentosilva-dotcom/pack-pvp-fps/main"
$ModsAutorais  = @("criasopt-1.0.0.jar", "glowores-1.0.0.jar")

Clear-Host
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "   INSTALADOR PACK FPS + PVP + CONSTRUCAO (1.21.11)" -ForegroundColor Cyan
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Onde fica a pasta do seu Minecraft?" -ForegroundColor White
Write-Host "  [1] Minecraft Oficial / Padrao (%APPDATA%\.minecraft)" -ForegroundColor Gray
Write-Host "  [2] TLauncher (%USERPROFILE%\Saved Games\TLauncher)" -ForegroundColor Gray
Write-Host "  [3] Digitar caminho manual" -ForegroundColor Gray
$op = Read-Host "`nEscolha [1, 2 ou 3]"

switch ($op) {
    "2" { $baseDir = "$env:USERPROFILE\Saved Games\TLauncher" }
    "3" { $baseDir = (Read-Host "Cole o caminho da pasta raiz do jogo").Trim('"') }
    default { $baseDir = "$env:APPDATA\.minecraft" }
}

$pastaMods = Join-Path $baseDir "mods"
$pastaRP   = Join-Path $baseDir "resourcepacks"
New-Item -ItemType Directory -Path $pastaMods -Force | Out-Null
New-Item -ItemType Directory -Path $pastaRP   -Force | Out-Null

# Backup seguro de mods antigos para evitar crash de versao
$antigos = Get-ChildItem $pastaMods -Filter "*.jar" -ErrorAction SilentlyContinue
if ($antigos -and $antigos.Count -gt 0) {
    $resp = Read-Host "`nEncontrei $($antigos.Count) mods antigos na pasta. Mover para backup antes de instalar? (S/N)"
    if ($resp -match "^[Ss]") {
        $bkp = Join-Path $baseDir ("mods_backup_" + (Get-Date -Format "yyyyMMdd_HHmmss"))
        New-Item -ItemType Directory -Path $bkp -Force | Out-Null
        $antigos | Move-Item -Destination $bkp -Force
        Write-Host "[OK] Mods antigos movidos para: $bkp" -ForegroundColor Green
    }
}

function Baixar-Arquivo {
    param([string]$Url, [string]$Destino)
    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        & curl.exe -L -f -s -S -A "CriasPack-Installer/1.0" -o "$Destino" "$Url"
        if ($LASTEXITCODE -eq 0 -and (Test-Path $Destino) -and ((Get-Item $Destino).Length -gt 0)) { return $true }
    }
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Destino -Headers $headers -UseBasicParsing -MaximumRedirection 10
        return ((Test-Path $Destino) -and ((Get-Item $Destino).Length -gt 0))
    } catch {
        return $false
    }
}

$visitados = @{}
$avisos = @()

function Instalar-Modrinth {
    param([string]$Slug)
    if ($visitados.ContainsKey($Slug)) { return $true }
    $visitados[$Slug] = $true

    $loadersEsc = [uri]::EscapeDataString('["fabric"]')
    $versEsc    = [uri]::EscapeDataString('["' + $VersaoMC + '"]')
    try {
        $versoes = Invoke-RestMethod -Uri "https://api.modrinth.com/v2/project/$Slug/version?loaders=$loadersEsc&game_versions=$versEsc" -Headers $headers
    } catch { return $false }

    if (-not $versoes -or $versoes.Count -eq 0) { return $false }

    $v = $versoes[0]
    $arq = $v.files | Where-Object { $_.primary } | Select-Object -First 1
    if (-not $arq) { $arq = $v.files[0] }

    $dest = Join-Path $pastaMods $arq.filename
    if (Test-Path $dest) {
        Write-Host "  [JA EXISTE] $($arq.filename)" -ForegroundColor DarkGray
    } else {
        Write-Host "  [BAIXANDO] $($arq.filename)" -ForegroundColor Cyan
        if (Baixar-Arquivo -Url $arq.url -Destino $dest) {
            Write-Host "  [OK] $($arq.filename)" -ForegroundColor Green
        } else {
            Write-Host "  [ERRO] Falha ao baixar $($arq.filename)" -ForegroundColor Red
            return $false
        }
    }

    foreach ($dep in $v.dependencies) {
        if ($dep.dependency_type -eq "required" -and $dep.project_id) {
            try {
                $proj = Invoke-RestMethod -Uri "https://api.modrinth.com/v2/project/$($dep.project_id)" -Headers $headers
                if (-not $visitados.ContainsKey($proj.slug)) {
                    Write-Host "    -> Dependencia: $($proj.slug)" -ForegroundColor DarkCyan
                    Instalar-Modrinth -Slug $proj.slug | Out-Null
                }
            } catch {}
        }
    }
    return $true
}

function Instalar-PrimeiroDisponivel {
    param([string]$Categoria, [string[]]$Slugs, [string]$BuscaFallback = "")
    foreach ($s in $Slugs) {
        if (Instalar-Modrinth -Slug $s) { return $true }
    }
    if ($BuscaFallback) {
        $facets = [uri]::EscapeDataString('[["project_type:mod"],["categories:fabric"],["versions:' + $VersaoMC + '"]]')
        try {
            $res = Invoke-RestMethod -Uri "https://api.modrinth.com/v2/search?query=$([uri]::EscapeDataString($BuscaFallback))&facets=$facets&limit=3" -Headers $headers
            foreach ($hit in $res.hits) {
                if (Instalar-Modrinth -Slug $hit.slug) { return $true }
            }
        } catch {}
    }
    $script:avisos += "$Categoria nao teve build compativel com Fabric $VersaoMC no Modrinth."
    Write-Host "  [AVISO] $Categoria sem build exato para $VersaoMC." -ForegroundColor Yellow
    return $false
}

Write-Host "`n=== 1. MODS AUTORAIS (CRIAS OPTIMIZER + GLOW ORES) ===" -ForegroundColor Magenta
foreach ($jarName in $ModsAutorais) {
    $dest = Join-Path $pastaMods $jarName
    $copiadoLocal = $false

    # Modo 1: Se veio zipado junto com o script na mesma pasta
    if ($PSScriptRoot) {
        $prefixo = ($jarName -split '-')[0] + "*.jar"
        $local = Get-ChildItem $PSScriptRoot -Filter $prefixo -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($local) {
            Copy-Item $local.FullName -Destination (Join-Path $pastaMods $local.Name) -Force
            Write-Host "  [OK] Copiado localmente: $($local.Name)" -ForegroundColor Green
            $copiadoLocal = $true
        }
    }

    # Modo 2: Download direto do GitHub Raw
    if (-not $copiadoLocal) {
        if ($GithubRawBase -match "SEU_USUARIO") {
            Write-Host "  [AVISO] Configure o link do GitHub ou coloque $jarName na mesma pasta do script." -ForegroundColor Yellow
            $avisos += "$jarName nao foi copiado (link do GitHub nao configurado)."
        } else {
            $url = "$GithubRawBase/$jarName"
            Write-Host "  [BAIXANDO] $jarName..." -ForegroundColor Cyan
            if (Baixar-Arquivo -Url $url -Destino $dest) {
                Write-Host "  [OK] $jarName instalado!" -ForegroundColor Green
            } else {
                Write-Host "  [AVISO] Nao encontrado em $url" -ForegroundColor Yellow
                $avisos += "Falha ao baixar $jarName do GitHub."
            }
        }
    }
}

Write-Host "`n=== 2. STACK COMPLETO DE OTIMIZACAO (FABRIC $VersaoMC) ===" -ForegroundColor Magenta
$stackOtimizacao = @(
    "fabric-api",
    "sodium",
    "reeses-sodium-options",
    "lithium",
    "ferrite-core",
    "immediatelyfast",
    "modernfix",
    "moreculling",
    "badoptimizations",
    "krypton",
    "continuity",
    "modmenu"
)
foreach ($slug in $stackOtimizacao) {
    if (-not (Instalar-Modrinth -Slug $slug)) {
        Write-Host "  [PULADO] $slug (sem build $VersaoMC)" -ForegroundColor Yellow
    }
}

Write-Host "`n=== 3. CONSTRUCAO (LITEMATICA) ===" -ForegroundColor Magenta
Instalar-PrimeiroDisponivel -Categoria "Litematica" -Slugs @("litematica") -BuscaFallback "litematica" | Out-Null

Write-Host "`n=== 4. PVP BED WARS (KEYSTROKES / CPS / FPS HUD) ===" -ForegroundColor Magenta
Instalar-PrimeiroDisponivel -Categoria "HUD PvP (Keystrokes/CPS/FPS)" -Slugs @("kronhud", "axolotlclient", "simple-keystrokes") -BuscaFallback "keystrokes" | Out-Null

Write-Host "`n=== 5. MAOS E FERRAMENTAS PEQUENAS (VIEWMODEL / RESOURCE PACK) ===" -ForegroundColor Magenta
$vmOk = Instalar-PrimeiroDisponivel -Categoria "Mod de Viewmodel" -Slugs @("viewmodel", "custom-viewmodel", "better-viewmodel", "small-tools")
if (-not $vmOk) {
    Write-Host "  [INFO] Buscando Resource Pack de ferramentas/espadas pequenas para $VersaoMC..." -ForegroundColor Cyan
    $facetsRP = [uri]::EscapeDataString('[["project_type:resourcepack"],["versions:' + $VersaoMC + '"]]')
    try {
        $rpRes = Invoke-RestMethod -Uri "https://api.modrinth.com/v2/search?query=small%20tools&facets=$facetsRP&limit=3" -Headers $headers
        $rpHit = $rpRes.hits | Select-Object -First 1
        if ($rpHit) {
            $versEsc = [uri]::EscapeDataString('["' + $VersaoMC + '"]')
            $rpVers = Invoke-RestMethod -Uri "https://api.modrinth.com/v2/project/$($rpHit.slug)/version?game_versions=$versEsc" -Headers $headers
            if ($rpVers -and $rpVers.Count -gt 0) {
                $arqRP = $rpVers[0].files[0]
                $destRP = Join-Path $pastaRP $arqRP.filename
                if (Baixar-Arquivo -Url $arqRP.url -Destino $destRP) {
                    Write-Host "  [OK] Resource Pack instalado: $($arqRP.filename) (ative em Pacotes de Recursos no jogo!)" -ForegroundColor Green
                    $avisos = $avisos | Where-Object { $_ -notlike "Mod de Viewmodel*" }
                }
            }
        }
    } catch {}
}

Write-Host "`n========================================================" -ForegroundColor Green
Write-Host "  INSTALACAO CONCLUIDA!" -ForegroundColor Green
Write-Host "========================================================" -ForegroundColor Green
Write-Host "Pasta mods: $pastaMods" -ForegroundColor White
$total = (Get-ChildItem $pastaMods -Filter "*.jar").Count
Write-Host "Total de mods instalados: $total" -ForegroundColor Cyan

if ($avisos.Count -gt 0) {
    Write-Host "`n[ATENCAO]" -ForegroundColor Yellow
    $avisos | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}

Write-Host "`nDica: Abra o Minecraft no perfil FABRIC $VersaoMC." -ForegroundColor Cyan
Write-Host "No jogo, ative o perfil TURBO ou ULTRA no botao CriasOpt (Opcoes) e configure o HUD PvP." -ForegroundColor Gray

