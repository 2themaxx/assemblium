# MIT License - Authenticode-sign assemblium.exe via Certum SimplySign + Microsoft signtool.exe
param(
    [Parameter(Mandatory)][string]$BinaryPath,
    [string]$Version = "v0.10.1",
    [string]$OutDir = "dist",
    [string]$CertConfigPath = (Join-Path $PSScriptRoot "certificate.txt"),
    [switch]$DryRunSelfSigned
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "totp.ps1")

$MaxBinaryBytes = 1048576  # Strictly < 1.00 MB INCLUDING Authenticode signature

function Find-SimplySignExe {
    $candidates = @(
        "C:\Program Files\Certum\SimplySign Desktop\SimplySignDesktop.exe",
        "C:\Program Files (x86)\Certum\SimplySign Desktop\SimplySignDesktop.exe"
    )
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    $found = Get-ChildItem -Path "C:\Program Files", "C:\Program Files (x86)" -Filter "SimplySignDesktop.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.FullName }
    throw "Could not locate SimplySignDesktop.exe after installation"
}

function Connect-SimplySignDesktop {
    param(
        [Parameter(Mandatory)][string]$Login,
        [Parameter(Mandatory)][string]$OtpSecret,
        [Parameter(Mandatory)][string]$ExpectedSha1
    )
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes

    $exe = Find-SimplySignExe
    Write-Host "[sign] Launching SimplySign Desktop..."
    $proc = Start-Process -FilePath $exe -PassThru

    # Wait up to 45s for SimplySign Desktop main window to expose login edit fields
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $editCond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Edit
    )
    $btnCond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Button
    )

    $appWin = $null
    $edits = $null
    $deadline = (Get-Date).AddSeconds(45)
    while ((Get-Date) -lt $deadline) {
        $procCond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ProcessIdProperty,
            $proc.Id
        )
        $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $procCond)
        foreach ($w in $wins) {
            $e = $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCond)
            if ($e.Count -ge 2) {
                $appWin = $w
                $edits = $e
                break
            }
        }
        if ($appWin) { break }
        Start-Sleep -Milliseconds 500
    }
    if (-not $appWin -or -not $edits -or $edits.Count -lt 2) {
        throw "SimplySign Desktop login window did not expose expected input controls within 45s"
    }

    # Compute fresh RFC 6238 TOTP (wait across boundary if < 6s left in current 30s window)
    $otp = Get-FreshTotpCodeFromBase32 -Base32Secret $OtpSecret -MinRemainingSeconds 6

    # Populate Login and OTP via UIA ValuePattern (never log either secret!)
    $loginPattern = $edits[0].GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    $otpPattern = $edits[1].GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    $loginPattern.SetValue($Login)
    $otpPattern.SetValue($otp)

    # Locate and invoke Sign in / Log in button
    $buttons = $appWin.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)
    $clicked = $false
    foreach ($b in $buttons) {
        $name = $b.Current.Name
        if ($name -match "(?i)(sign\s*in|log\s*in|zaloguj|connect)") {
            $inv = $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
            $inv.Invoke()
            $clicked = $true
            break
        }
    }
    if (-not $clicked -and $buttons.Count -gt 0) {
        $inv = $buttons[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
        $inv.Invoke()
        $clicked = $true
    }
    if (-not $clicked) {
        throw "Could not invoke SimplySign Desktop sign-in button"
    }

    # Wait up to 60s for Certum cloud code-signing certificate to appear in CurrentUser\My
    Write-Host "[sign] Waiting for pinned certificate ($ExpectedSha1) in CurrentUser\My..."
    $certDeadline = (Get-Date).AddSeconds(60)
    while ((Get-Date) -lt $certDeadline) {
        $cert = Get-ChildItem -Path "Cert:\CurrentUser\My" -ErrorAction SilentlyContinue |
            Where-Object { $_.Thumbprint -eq $ExpectedSha1 } |
            Select-Object -First 1
        if ($cert) {
            Write-Host "[sign] Certificate loaded in Windows store."
            return $cert
        }
        Start-Sleep -Seconds 1
    }
    throw "Timed out waiting for certificate $ExpectedSha1 in Cert:\CurrentUser\My"
}

function Invoke-SignTool {
    param(
        [Parameter(Mandatory)][string]$SignTool,
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string]$Sha1,
        [string]$TimestampUrl = ""
    )
    $args = @("sign", "/fd", "SHA256", "/sha1", $Sha1, "/d", "Assemblium Web Browser", "/du", "https://github.com/abedelez/assemblium")
    if ($TimestampUrl) {
        $args += @("/tr", $TimestampUrl, "/td", "SHA256")
    }
    $args += $FilePath

    $maxAttempts = 3
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        Write-Host "[sign] Running signtool.exe (attempt $attempt/$maxAttempts)..."
        & $SignTool @args
        if ($LASTEXITCODE -eq 0) { return }
        if ($attempt -eq $maxAttempts) {
            throw "signtool.exe sign failed after $maxAttempts attempts (exit code $LASTEXITCODE)"
        }
        Start-Sleep -Seconds (3 * $attempt)
    }
}

$resolvedBin = (Resolve-Path -LiteralPath $BinaryPath).Path
$signTool = Find-SignToolExe
Write-Host "[sign] Using signtool: $signTool"

if ($DryRunSelfSigned) {
    # No-secret CI dry-run: exercise signtool.exe, Authenticode verification, and < 1 MB size gate
    $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("assemblium-sign-dryrun-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    $testExe = Join-Path $tmpDir "assemblium.exe"
    Copy-Item -LiteralPath $resolvedBin -Destination $testExe -Force
    $tempCert = $null
    try {
        $tempCert = New-SelfSignedCertificate `
            -Type CodeSigningCert `
            -Subject "CN=Assemblium CI DryRun Test" `
            -CertStoreLocation "Cert:\CurrentUser\My" `
            -NotAfter (Get-Date).AddHours(1)
        Invoke-SignTool -SignTool $signTool -FilePath $testExe -Sha1 $tempCert.Thumbprint
        $sig = Get-AuthenticodeSignature -FilePath $testExe
        if (-not $sig.SignerCertificate -or $sig.SignerCertificate.Thumbprint -ne $tempCert.Thumbprint) {
            throw "Dry-run signature thumbprint mismatch"
        }
        $signedSize = (Get-Item -LiteralPath $testExe).Length
        Write-Host "[sign] Dry-run signed PE size: $signedSize bytes ($([math]::Round($signedSize / 1024, 1)) KB)"
        if ($signedSize -ge $MaxBinaryBytes) {
            throw "Dry-run signed assemblium.exe exceeds 1.00 MB ceiling ($signedSize B)"
        }
        Write-Host "[sign] Dry-run Authenticode signing & < 1.00 MB size check PASSED (status=$($sig.Status), signer=$($sig.SignerCertificate.Subject))."
    } finally {
        if ($tempCert) {
            Remove-Item -LiteralPath ("Cert:\CurrentUser\My\" + $tempCert.Thumbprint) -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    exit 0
}

# Real Certum SimplySign tag-release signing
$cfg = Read-PinnedKeyValues -Path $CertConfigPath
foreach ($k in @("sha1", "sha256", "subject", "issuer", "timestamp")) {
    if (-not $cfg.ContainsKey($k) -or [string]::IsNullOrWhiteSpace($cfg[$k])) {
        throw "Missing required key '$k' in $CertConfigPath"
    }
}
$expectedSha1 = $cfg["sha1"].ToUpperInvariant()
$expectedSha256 = $cfg["sha256"].ToUpperInvariant()
$expectedSubject = $cfg["subject"]
$expectedIssuer = $cfg["issuer"]
$timestampUrl = $cfg["timestamp"]

$login = $env:WINDOWS_SIGNING_LOGIN
$otpSecret = $env:WINDOWS_SIGNING_OTP_SECRET
if ([string]::IsNullOrWhiteSpace($login) -or [string]::IsNullOrWhiteSpace($otpSecret)) {
    throw "WINDOWS_SIGNING_LOGIN and WINDOWS_SIGNING_OTP_SECRET must be set in environment"
}

$cert = Connect-SimplySignDesktop -Login $login -OtpSecret $otpSecret -ExpectedSha1 $expectedSha1
$actualCertSha256 = $cert.GetCertHashString([System.Security.Cryptography.HashAlgorithmName]::SHA256).ToUpperInvariant()
if ($actualCertSha256 -ne $expectedSha256) {
    throw "Loaded certificate SHA-256 mismatch! Expected=$expectedSha256 Actual=$actualCertSha256"
}

Invoke-SignTool -SignTool $signTool -FilePath $resolvedBin -Sha1 $expectedSha1 -TimestampUrl $timestampUrl

# Verify signature with Microsoft signtool AND PowerShell Get-AuthenticodeSignature
& $signTool verify /pa /v $resolvedBin
if ($LASTEXITCODE -ne 0) {
    throw "signtool verify /pa failed with exit code $LASTEXITCODE"
}

$sig = Get-AuthenticodeSignature -FilePath $resolvedBin
if ($sig.Status -ne "Valid") {
    throw "Authenticode signature status is not Valid: $($sig.Status) ($($sig.StatusMessage))"
}
if ($sig.SignerCertificate.Thumbprint.ToUpperInvariant() -ne $expectedSha1) {
    throw "Signer thumbprint mismatch: $($sig.SignerCertificate.Thumbprint)"
}
if ($sig.SignerCertificate.Subject -ne $expectedSubject) {
    throw "Signer subject mismatch: Expected='$expectedSubject' Actual='$($sig.SignerCertificate.Subject)'"
}
if ($sig.SignerCertificate.Issuer -ne $expectedIssuer) {
    throw "Signer issuer mismatch: Expected='$expectedIssuer' Actual='$($sig.SignerCertificate.Issuer)'"
}
if (-not $sig.TimeStamperCertificate) {
    throw "Missing RFC 3161 timestamp countersignature on $resolvedBin"
}

# Enforce strictly < 1.00 MB AFTER Authenticode signing!
$signedSize = (Get-Item -LiteralPath $resolvedBin).Length
Write-Host "[sign] Signed assemblium.exe size: $signedSize bytes ($([math]::Round($signedSize / 1024, 1)) KB)"
if ($signedSize -ge $MaxBinaryBytes) {
    throw "Signed assemblium.exe exceeds 1.00 MB ceiling ($signedSize B >= $MaxBinaryBytes B)"
}
Write-Host "[sign] Authenticode Valid: $($sig.SignerCertificate.Subject) | TSA: $($sig.TimeStamperCertificate.Subject)"

# Package signed release archive & Unix-LF SHA256SUMS.windows
$stageDir = Join-Path $OutDir "assemblium-$Version-windows-x86_64"
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
Copy-Item -LiteralPath $resolvedBin -Destination (Join-Path $stageDir "assemblium.exe") -Force
foreach ($doc in @("LICENSE", "README.md", "BENCHMARKS.md")) {
    if (Test-Path -LiteralPath $doc) {
        Copy-Item -LiteralPath $doc -Destination $stageDir -Force
    }
}
$zipPath = Join-Path $OutDir "assemblium-$Version-windows-x86_64.zip"
Compress-Archive -Path $stageDir -DestinationPath $zipPath -Force
$zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$sumPath = Join-Path $OutDir "SHA256SUMS.windows"
[System.IO.File]::WriteAllText($sumPath, "$zipHash  assemblium-$Version-windows-x86_64.zip`n", [System.Text.Encoding]::ASCII)
Write-Host "[sign] Packaged signed archive: $zipPath ($zipHash)"
