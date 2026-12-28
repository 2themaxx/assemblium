# MIT License - Download, cryptographically verify, and silently install pinned Certum SimplySign Desktop MSI
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot "simplysign.txt"),
    [string]$WorkDir = (Join-Path ([System.IO.Path]::GetTempPath()) "assemblium-simplysign"),
    [switch]$VerifyOnly
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "totp.ps1")

function Get-MsiProductCode {
    param([Parameter(Mandatory)][string]$MsiPath)
    $installer = New-Object -ComObject WindowsInstaller.Installer
    $db = $installer.GetType().InvokeMember("OpenDatabase", "InvokeMethod", $null, $installer, @($MsiPath, 0))
    $view = $db.GetType().InvokeMember("OpenView", "InvokeMethod", $null, $db, @("SELECT Value FROM Property WHERE Property = 'ProductCode'"))
    $null = $view.GetType().InvokeMember("Execute", "InvokeMethod", $null, $view, $null)
    $rec = $view.GetType().InvokeMember("Fetch", "InvokeMethod", $null, $view, $null)
    if (-not $rec) {
        throw "ProductCode property not found in MSI: $MsiPath"
    }
    $val = $rec.GetType().InvokeMember("StringData", "GetProperty", $null, $rec, @(1))
    $null = $view.GetType().InvokeMember("Close", "InvokeMethod", $null, $view, $null)
    return $val.Trim()
}

$cfg = Read-PinnedKeyValues -Path $ConfigPath
foreach ($k in @("version", "url", "sha256", "product")) {
    if (-not $cfg.ContainsKey($k) -or [string]::IsNullOrWhiteSpace($cfg[$k])) {
        throw "Missing required key '$k' in $ConfigPath"
    }
}

$expectedSha256 = $cfg["sha256"].ToLowerInvariant()
$expectedProduct = $cfg["product"]
$msiUrl = $cfg["url"]

New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$msiPath = Join-Path $WorkDir ("SimplySignDesktop-" + $cfg["version"] + ".msi")

# Download pinned MSI with retries
$maxAttempts = 4
$downloaded = $false
for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
    try {
        Write-Host "[simplysign] Downloading pinned SimplySign Desktop $($cfg['version']) (attempt $attempt/$maxAttempts)..."
        Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath -UseBasicParsing -TimeoutSec 120
        $downloaded = $true
        break
    } catch {
        if ($attempt -eq $maxAttempts) {
            throw "Failed to download SimplySign Desktop MSI after $maxAttempts attempts: $_"
        }
        $delay = 3 * $attempt
        Write-Host "[simplysign] Download attempt $attempt failed, retrying in ${delay}s..."
        Start-Sleep -Seconds $delay
    }
}
if (-not $downloaded -or -not (Test-Path -LiteralPath $msiPath)) {
    throw "SimplySign Desktop MSI download did not produce file: $msiPath"
}

# 1. Verify exact SHA-256
$actualSha256 = (Get-FileHash -LiteralPath $msiPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualSha256 -ne $expectedSha256) {
    Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    throw "SimplySign MSI SHA-256 mismatch! Expected=$expectedSha256 Actual=$actualSha256"
}
Write-Host "[simplysign] SHA-256 verified: $actualSha256"

# 2. Verify Authenticode signature (Asseco Data Systems S.A. / Certum EV Code Signing 2021 CA)
$sig = Get-AuthenticodeSignature -FilePath $msiPath
if ($sig.Status -ne "Valid") {
    Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    throw "SimplySign MSI Authenticode status invalid: $($sig.Status) ($($sig.StatusMessage))"
}
$subj = $sig.SignerCertificate.Subject
$iss = $sig.SignerCertificate.Issuer
if ($subj -notmatch "O=Asseco Data Systems S\.A\.") {
    throw "Unexpected SimplySign MSI signer subject: $subj"
}
if ($iss -notmatch "CN=Certum Extended Validation Code Signing 2021 CA") {
    throw "Unexpected SimplySign MSI signer issuer: $iss"
}
Write-Host "[simplysign] Authenticode verified: $subj"

# 3. Verify MSI ProductCode matches pinned GUID
$actualProduct = Get-MsiProductCode -MsiPath $msiPath
if ($actualProduct -ne $expectedProduct) {
    Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    throw "SimplySign MSI ProductCode mismatch! Expected=$expectedProduct Actual=$actualProduct"
}
Write-Host "[simplysign] MSI ProductCode verified: $actualProduct"

if ($VerifyOnly) {
    Write-Host "[simplysign] -VerifyOnly set; skipping installation."
    exit 0
}

# 4. Silent installation via msiexec
$logPath = Join-Path $WorkDir "simplysign-install.log"
Write-Host "[simplysign] Installing SimplySign Desktop silently..."
$proc = Start-Process -FilePath "msiexec.exe" -ArgumentList @("/i", "`"$msiPath`"", "/qn", "/norestart", "/l*v", "`"$logPath`"") -Wait -PassThru
if ($proc.ExitCode -ne 0 -and $proc.ExitCode -ne 3010) {
    throw "msiexec failed with exit code $($proc.ExitCode)"
}
Write-Host "[simplysign] Installed successfully (exit code $($proc.ExitCode))."
