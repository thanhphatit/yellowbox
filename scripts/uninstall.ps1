# scripts/uninstall.ps1
$ErrorActionPreference = "Stop"

$AppName = $env:APP_NAME
$SpecificFile = $env:SPECIFIC_FILE

try {
    if ([string]::IsNullOrWhiteSpace($AppName)) {
        Write-Host "❌ Error: App name is required for uninstallation." -ForegroundColor Red
        Write-Host "Usage: `$env:APP_NAME='<app_name>'; irm https://yellowbox.itblognote.com/scripts/uninstall.ps1 | iex" -ForegroundColor Yellow
        return
    }

    $Target = "windows-amd64"
    $BaseUrl = "https://yellowbox.itblognote.com/bin"
    $ManifestUrl = "$BaseUrl/manifest.json"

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
        Write-Host "❌ Tool '$AppName' does not support the $Target platform." -ForegroundColor Red
        return
    }

    # Abort if a requested specific file does not match any manifest entry
    if (-not [string]::IsNullOrWhiteSpace($SpecificFile)) {
        if ($Files -contains $SpecificFile) {
            $Files = @($SpecificFile)
        } else {
            Write-Host "❌ File '$SpecificFile' not found in the tool suite." -ForegroundColor Red
            return
        }
    }

    $InstallDir = "$env:USERPROFILE\.local\bin"
    Write-Host "🧹 Uninstalling $AppName..." -ForegroundColor Cyan
    $RemovedCount = 0

    foreach ($File in $Files) {
        $DestPath = Join-Path $InstallDir $File
        if (Test-Path -Path $DestPath) {
            Remove-Item -Path $DestPath -Force
            Write-Host "   🗑️ Deleted: $File"
            $RemovedCount++
        }
    }

    if ($RemovedCount -eq 0) {
        Write-Host "⚠️ No files found to delete." -ForegroundColor Yellow
    } else {
        Write-Host "✅ Uninstallation complete!" -ForegroundColor Green
    }
} finally {
    [Environment]::SetEnvironmentVariable("APP_NAME", $null, "Process")
    [Environment]::SetEnvironmentVariable("SPECIFIC_FILE", $null, "Process")
}
