# Build and sideload the Wyze Cams channel to a Roku on your LAN.
# Run from this folder on Windows:
#   .\deploy.ps1 -RokuIp 192.168.1.XX -Password <dev-mode-password>
# Only one sideloaded channel can exist per Roku. Re-run to update it.
param(
    [Parameter(Mandatory = $true)][string]$RokuIp,
    [Parameter(Mandatory = $true)][string]$Password
)

$ErrorActionPreference = "Stop"
$zipPath = Join-Path $PSScriptRoot "out\WyzeCams.zip"
New-Item -ItemType Directory -Force -Path (Split-Path $zipPath) | Out-Null
if (Test-Path $zipPath) { Remove-Item $zipPath }

# manifest must sit at the archive root, with forward slashes.
Push-Location $PSScriptRoot
try {
    $items = @("manifest", "config.json", "source", "components", "images")
    Compress-Archive -Path $items -DestinationPath $zipPath -Force
} finally {
    Pop-Location
}

Write-Host "Uploading $zipPath to http://$RokuIp ..."
$response = curl.exe -s -f -u "rokudev:$Password" -F "mysubmit=Install" -F "archive=@$zipPath" "http://$RokuIp/plugin_install"
if ($LASTEXITCODE -ne 0) {
    Write-Host "Upload failed (curl exit code $LASTEXITCODE). Check the Roku IP, that the installer is enabled in Developer Settings, and that the dev password is right."
    exit 1
}
if ($response -match "Install Success") {
    Write-Host "Install succeeded. The channel should launch on the Roku."
} else {
    Write-Host "The Roku answered but did not confirm a successful install. Response:"
    Write-Host $response
    exit 1
}
