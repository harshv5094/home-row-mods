# Windows Kanata setup script
# Run from repo root: powershell -ExecutionPolicy Bypass -File .\windows.ps1

$ErrorActionPreference = "Stop"

function Write-Info($Message) {
    Write-Host "[INFO] $Message" -ForegroundColor Cyan
}

function Write-Ok($Message) {
    Write-Host "[OK]   $Message" -ForegroundColor Green
}

function Write-WarnMsg($Message) {
    Write-Host "[WARN] $Message" -ForegroundColor Yellow
}

function Write-Err($Message) {
    Write-Host "[ERR]  $Message" -ForegroundColor Red
}

function Ensure-Command($Name) {
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Get-KanataGuiPath {
    # Prefer explicit Scoop app path (common when installed via: scoop install kanata)
    $scoopApps = Join-Path $env:USERPROFILE "scoop\apps\kanata\current"
    if (Test-Path $scoopApps) {
        $preferred = @(
            "kanata_gui.exe",
            "kanata.exe"
        )
        foreach ($name in $preferred) {
            $candidate = Join-Path $scoopApps $name
            if (Test-Path $candidate) { return $candidate }
        }

        $guiMatch = Get-ChildItem -Path $scoopApps -Filter "*kanata*gui*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($guiMatch) { return $guiMatch.FullName }

        $anyExe = Get-ChildItem -Path $scoopApps -Filter "kanata*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($anyExe) { return $anyExe.FullName }
    }

    # Fallback: PATH lookup
    $cmd = Get-Command kanata_gui.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $cmd = Get-Command kanata.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    return $null
}

function New-StartupShortcut($TargetPath, $Arguments, $ShortcutPath) {
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($ShortcutPath)
    $shortcut.TargetPath = $TargetPath
    $shortcut.Arguments = $Arguments
    $shortcut.WorkingDirectory = Split-Path -Parent $TargetPath
    $shortcut.WindowStyle = 7 # Minimized
    $shortcut.Description = "Kanata (home-row-mods)"
    $shortcut.Save()
}

try {
    Write-Info "Home Row Mods - Windows Kanata setup"

    # Resolve source config (repo-local when available, otherwise download)
    $scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
    $localConfig = Join-Path $scriptRoot "windows\kanata\kanata.kbd"
    $configDir = Join-Path $env:USERPROFILE ".config\kanata"
    $targetConfig = Join-Path $configDir "kanata.kbd"

    if (-not (Test-Path $configDir)) {
        New-Item -ItemType Directory -Path $configDir -Force | Out-Null
    }

    if (Test-Path $localConfig) {
        Write-Info "Using local config: $localConfig"
        Copy-Item -Path $localConfig -Destination $targetConfig -Force
    } else {
        $url = "https://raw.githubusercontent.com/harshv5094/home-row-mods/refs/heads/main/windows/kanata/kanata.kbd"
        Write-WarnMsg "Local config not found. Downloading from: $url"
        Invoke-WebRequest -Uri $url -OutFile $targetConfig -UseBasicParsing
    }
    Write-Ok "Config installed to: $targetConfig"

    # Check for kanata
    $kanataExe = Get-KanataGuiPath
    if (-not $kanataExe) {
        Write-WarnMsg "Kanata executable was not found."
        if (Ensure-Command "scoop") {
            Write-Info "Install it with: scoop install kanata"
        } else {
            Write-Info "Install Scoop, then run: scoop install kanata"
            Write-Info "Scoop: https://scoop.sh"
        }
        throw "Kanata is not installed. Install kanata and re-run this script."
    }
    Write-Ok "Found Kanata: $kanataExe"

    # Create Startup shortcut
    $startupDir = [Environment]::GetFolderPath('Startup')
    if (-not (Test-Path $startupDir)) {
        throw "Startup folder not found: $startupDir"
    }
    $shortcutPath = Join-Path $startupDir "Kanata.lnk"
    $arguments = "--cfg `"$targetConfig`""
    New-StartupShortcut -TargetPath $kanataExe -Arguments $arguments -ShortcutPath $shortcutPath
    Write-Ok "Startup shortcut created: $shortcutPath"
    Write-Info "Shortcut target: $kanataExe $arguments"

    # Offer to start now
    $running = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $kanataExe }
    if ($running) {
        Write-WarnMsg "Kanata appears to be already running. Restart it to pick up the new config."
    } else {
        $answer = Read-Host "Start Kanata now? (Y/n)"
        if ($answer -eq "" -or $answer -match '^(y|yes)$') {
            Start-Process -FilePath $kanataExe -ArgumentList $arguments -WorkingDirectory (Split-Path -Parent $kanataExe)
            Write-Ok "Kanata started."
        } else {
            Write-Info "Skipped starting Kanata. It will start automatically on next login."
        }
    }

    Write-Ok "Windows Kanata setup complete."
}
catch {
    Write-Err $_.Exception.Message
    exit 1
}
