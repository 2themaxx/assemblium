# MIT License - Cleanly stop and uninstall Certum SimplySign Desktop after signing
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot "simplysign.txt"),
    [string]$WorkDir = (Join-Path ([System.IO.Path]::GetTempPath()) "assemblium-simplysign")
)

$ErrorActionPreference = "Continue"
. (Join-Path $PSScriptRoot "totp.ps1")

Write-Host "[sign-out] Stopping SimplySign Desktop processes..."
Get-Process -Name "SimplySignDesktop*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

try {
    $cfg = Read-PinnedKeyValues -Path $ConfigPath
    $product = $cfg["product"]
    if ($product) {
        Write-Host "[sign-out] Uninstalling SimplySign Desktop ($product)..."
        $proc = Start-Process -FilePath "msiexec.exe" -ArgumentList @("/x", $product, "/qn", "/norestart") -Wait -PassThru
        Write-Host "[sign-out] msiexec uninstall exit code: $($proc.ExitCode)"
    }
} catch {
    Write-Host "[sign-out] Warning during uninstall: $_"
}

if (Test-Path -LiteralPath $WorkDir) {
    Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "[sign-out] Cleanup complete."
