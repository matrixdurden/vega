# Vega installer for Windows.
#
#   irm https://raw.githubusercontent.com/matrixdurden/vega/main/install.ps1 | iex
#
# Installs the latest release from GitHub for the current user (no admin
# needed). Set $env:VEGA_VERSION = 'v0.4.0' first to pick a specific one.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $repo = 'matrixdurden/vega'
    $version = if ($env:VEGA_VERSION) { $env:VEGA_VERSION } else { 'latest' }
    $api = if ($version -eq 'latest') {
        "https://api.github.com/repos/$repo/releases/latest"
    } else {
        "https://api.github.com/repos/$repo/releases/tags/$version"
    }

    Write-Host "==> Looking up Vega $version" -ForegroundColor Magenta
    try {
        $release = Invoke-RestMethod -Uri $api -Headers @{ 'User-Agent' = 'vega-installer' }
    } catch {
        throw "Could not reach GitHub, or there is no published release yet."
    }

    $asset = $release.assets | Where-Object { $_.name -like '*_x64-setup.exe' } | Select-Object -First 1
    if (-not $asset) { throw "No Windows installer in release $($release.tag_name)." }

    $file = Join-Path ([IO.Path]::GetTempPath()) $asset.name
    Write-Host "==> Downloading $($asset.name)" -ForegroundColor Magenta
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $file -UseBasicParsing

    Write-Host "==> Installing" -ForegroundColor Magenta
    $proc = Start-Process -FilePath $file -ArgumentList '/S' -Wait -PassThru
    Remove-Item $file -ErrorAction SilentlyContinue
    if ($proc.ExitCode -ne 0) { throw "The installer exited with code $($proc.ExitCode)." }

    Write-Host "==> Vega $($release.tag_name) is installed. Find it in the Start menu." -ForegroundColor Magenta
}
