# scripts/install.ps1
$ErrorActionPreference = "Stop"

$AppName = $env:APP_NAME
$SpecificFile = $env:SPECIFIC_FILE

try {
    if ([string]::IsNullOrWhiteSpace($AppName)) {
        Write-Host "❌ Error: App name is required." -ForegroundColor Red
        Write-Host "Usage: `$env:APP_NAME='<app_name>'; irm https://yellowbox.itblognote.com/scripts/install.ps1 | iex" -ForegroundColor Yellow
        return
    }

    $Target = "windows-amd64"
    $BaseUrl = "https://yellowbox.itblognote.com/bin"
    $ManifestUrl = "$BaseUrl/manifest.json"

    Write-Host "🔍 Fetching manifest info..." -ForegroundColor Cyan
    try {
        $Manifest = Invoke-RestMethod -Uri $ManifestUrl
    } catch {
        Write-Host "❌ Error: Failed to download manifest.json" -ForegroundColor Red
        return
    }

    $Tool = $Manifest.tools | Where-Object { $_.name -eq $AppName }
    if ($null -eq $Tool) {
        Write-Host "❌ Tool '$AppName' not found in the repository." -ForegroundColor Red
        return
    }

    $Files = @($Tool.platforms."$Target" | Where-Object { $_ })
    if ($Files.Count -eq 0) {
        Write-Host "❌ Tool '$AppName' does not support the $Target platform yet." -ForegroundColor Red
        return
    }

    # Filter specific file if requested
    if (-not [string]::IsNullOrWhiteSpace($SpecificFile)) {
        if ($Files -contains $SpecificFile) {
            $Files = @($SpecificFile)
        } else {
            Write-Host "❌ File '$SpecificFile' not found in the tool suite." -ForegroundColor Red
            return
        }
    }

    $InstallDir = "$env:USERPROFILE\.local\bin"
    if (-not (Test-Path -Path $InstallDir)) {
        New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    }

    Write-Host "📦 Installing '$AppName' to $InstallDir..." -ForegroundColor Cyan

    foreach ($File in $Files) {
        $DownloadUrl = "$BaseUrl/$AppName/$Target/$File"
        $DestPath = Join-Path $InstallDir $File
        Write-Host "⏬ Downloading $File..."
        Invoke-WebRequest -Uri $DownloadUrl -OutFile $DestPath
    }

    Write-Host "✅ Installation complete!" -ForegroundColor Green

    # Ensure install directory is in User PATH and current session PATH
    $CurrentUserPath = [Environment]::GetEnvironmentVariable("PATH", "User")
    $Paths = @($CurrentUserPath -split ";" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($Paths -notcontains $InstallDir) {
        $NewUserPath = if ([string]::IsNullOrWhiteSpace($CurrentUserPath)) {
            $InstallDir
        } else {
            "$CurrentUserPath;$InstallDir"
        }
        [Environment]::SetEnvironmentVariable("PATH", $NewUserPath, "User")
        Write-Host "🔧 Added $InstallDir to your User PATH." -ForegroundColor Cyan
    }

    $SessionPaths = @($env:PATH -split ";" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($SessionPaths -notcontains $InstallDir) {
        $env:PATH = "$InstallDir;$env:PATH"
    }
} finally {
    [Environment]::SetEnvironmentVariable("APP_NAME", $null, "Process")
    [Environment]::SetEnvironmentVariable("SPECIFIC_FILE", $null, "Process")
}
