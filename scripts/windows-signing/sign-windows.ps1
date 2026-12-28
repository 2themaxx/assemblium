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

function ConvertTo-SendKeysEscaped {
    param([Parameter(Mandatory)][string]$Text)
    # Escape System.Windows.Forms.SendKeys metacharacters: + ^ % ~ ( ) { } [ ]
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $Text.ToCharArray()) {
        if ("+^%~(){}[]".IndexOf($ch) -ge 0) {
            [void]$sb.Append("{")
            [void]$sb.Append($ch)
            [void]$sb.Append("}")
        } else {
            [void]$sb.Append($ch)
        }
    }
    return $sb.ToString()
}

function Initialize-Win32GuiHelper {
    if ("Assemblium.Win32Gui" -as [type]) { return }
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace Assemblium {
    public class WinInfo {
        public IntPtr Hwnd;
        public int Pid;
        public string ProcName;
        public string ClassName;
        public string Title;
        public bool Visible;
        public int Left, Top, Right, Bottom;
    }

    public static class Win32Gui {
        public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [StructLayout(LayoutKind.Sequential)]
        public struct RECT { public int Left, Top, Right, Bottom; }

        [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
        [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
        [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
        [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
        [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, UIntPtr dwExtraInfo);

        public static void ClickAt(int x, int y) {
            SetCursorPos(x, y);
            System.Threading.Thread.Sleep(80);
            mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero); // LEFTDOWN
            System.Threading.Thread.Sleep(50);
            mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero); // LEFTUP
        }

        public static List<WinInfo> FindSimplySignWindows() {
            var results = new List<WinInfo>();
            EnumWindows((hWnd, lParam) => {
                uint pid = 0;
                GetWindowThreadProcessId(hWnd, out pid);
                string pname = "";
                try { pname = Process.GetProcessById((int)pid).ProcessName; } catch {}
                var tsb = new StringBuilder(256);
                GetWindowText(hWnd, tsb, 256);
                string title = tsb.ToString();
                var csb = new StringBuilder(256);
                GetClassName(hWnd, csb, 256);
                string cname = csb.ToString();
                bool match =
                    title.IndexOf("SimplySign", StringComparison.OrdinalIgnoreCase) >= 0 ||
                    pname.IndexOf("SimplySign", StringComparison.OrdinalIgnoreCase) >= 0 ||
                    cname.Equals("SunAwtFrame", StringComparison.OrdinalIgnoreCase) ||
                    cname.Equals("SunAwtDialog", StringComparison.OrdinalIgnoreCase);
                if (match) {
                    RECT rc;
                    GetWindowRect(hWnd, out rc);
                    results.Add(new WinInfo {
                        Hwnd = hWnd,
                        Pid = (int)pid,
                        ProcName = pname,
                        ClassName = cname,
                        Title = title,
                        Visible = IsWindowVisible(hWnd),
                        Left = rc.Left, Top = rc.Top, Right = rc.Right, Bottom = rc.Bottom
                    });
                }
                return true;
            }, IntPtr.Zero);
            return results;
        }
    }
}
"@
}

function Find-MountedCert {
    param([Parameter(Mandatory)][string]$ExpectedSha1)
    foreach ($store in @("Cert:\CurrentUser\My", "Cert:\LocalMachine\My")) {
        $cert = Get-ChildItem -Path $store -ErrorAction SilentlyContinue |
            Where-Object { $_.Thumbprint -eq $ExpectedSha1 } |
            Select-Object -First 1
        if ($cert) { return $cert }
    }
    return $null
}

function Connect-SimplySignDesktop {
    param(
        [Parameter(Mandatory)][string]$Login,
        [Parameter(Mandatory)][string]$OtpSecret,
        [Parameter(Mandatory)][string]$ExpectedSha1
    )
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Initialize-Win32GuiHelper

    # Stop any stale instance started by installer so we get a clean login dialog
    Get-Process -Name "SimplySignDesktop*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    $exe = Find-SimplySignExe
    Write-Host "[sign] Launching SimplySign Desktop: $exe"
    $null = Start-Process -FilePath $exe -PassThru

    # Wait up to 45s for SimplySign Desktop Java Swing (SunAwtFrame/SunAwtDialog) or native login window
    $targetWin = $null
    $relaunched = $false
    $deadline = (Get-Date).AddSeconds(45)
    $startedAt = Get-Date
    while ((Get-Date) -lt $deadline) {
        $wins = [Assemblium.Win32Gui]::FindSimplySignWindows()
        # Prefer visible window with non-zero area and SimplySign title or SunAwtFrame/Dialog
        $vis = $wins | Where-Object {
            $_.Visible -and ($_.Right - $_.Left) -gt 120 -and ($_.Bottom - $_.Top) -gt 80
        } | Select-Object -First 1
        if ($vis) {
            $targetWin = $vis
            break
        }
        # If running in tray with hidden window after 12s, re-invoke exe once to raise login dialog
        if (-not $relaunched -and ((Get-Date) - $startedAt).TotalSeconds -ge 12) {
            $relaunched = $true
            Write-Host "[sign] SimplySign window not yet visible after 12s; re-invoking SimplySignDesktop.exe to raise login dialog..."
            $null = Start-Process -FilePath $exe -PassThru
        }
        Start-Sleep -Milliseconds 500
    }

    if (-not $targetWin) {
        $allWins = [Assemblium.Win32Gui]::FindSimplySignWindows()
        foreach ($w in $allWins) {
            Write-Host "[sign] Observed window: pid=$($w.Pid) proc=$($w.ProcName) class=$($w.ClassName) visible=$($w.Visible) rect=$($w.Left),$($w.Top)-$($w.Right),$($w.Bottom) title='$($w.Title)'"
        }
        # Fallback: pick any SimplySign/SunAwt window and restore it
        $targetWin = $allWins | Where-Object { $_.ClassName -match "SunAwt" -or $_.Title -match "SimplySign" } | Select-Object -First 1
        if (-not $targetWin) {
            throw "SimplySign Desktop did not create a login window within 45s"
        }
    }

    Write-Host "[sign] Found SimplySign window: pid=$($targetWin.Pid) proc=$($targetWin.ProcName) class=$($targetWin.ClassName) rect=$($targetWin.Left),$($targetWin.Top)-$($targetWin.Right),$($targetWin.Bottom) title='$($targetWin.Title)'"

    # Attempt up to 2 login submissions (handles initial focus or boundary rollover)
    $escapedLogin = ConvertTo-SendKeysEscaped -Text $Login
    for ($loginAttempt = 1; $loginAttempt -le 2; $loginAttempt++) {
        [void][Assemblium.Win32Gui]::ShowWindow($targetWin.Hwnd, 9) # SW_RESTORE
        [void][Assemblium.Win32Gui]::BringWindowToTop($targetWin.Hwnd)
        [void][Assemblium.Win32Gui]::SetForegroundWindow($targetWin.Hwnd)
        Start-Sleep -Milliseconds 900

        # Compute fresh RFC 6238 TOTP (wait across boundary if < 8s left in current 30s window)
        $otp = Get-FreshTotpCodeFromBase32 -Base32Secret $OtpSecret -MinRemainingSeconds 8

        # Try UIA Edit controls first (in case JAB/native controls are exposed), else Java Swing SendKeys
        $usedUia = $false
        try {
            $ae = [System.Windows.Automation.AutomationElement]::FromHandle($targetWin.Hwnd)
            $editCond = New-Object System.Windows.Automation.PropertyCondition(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit
            )
            $edits = $ae.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCond)
            if ($edits -and $edits.Count -ge 2) {
                Write-Host "[sign] Submitting credentials via UIA ValuePattern (attempt $loginAttempt)..."
                $edits[0].GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($Login)
                $edits[1].GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($otp)
                $btnCond = New-Object System.Windows.Automation.PropertyCondition(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button
                )
                $btns = $ae.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)
                $clicked = $false
                foreach ($b in $btns) {
                    if ($b.Current.Name -match "(?i)(sign\s*in|log\s*in|zaloguj|connect)") {
                        $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                        $clicked = $true
                        break
                    }
                }
                if (-not $clicked) {
                    [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
                }
                $usedUia = $true
            }
        } catch {
            $usedUia = $false
        }

        if (-not $usedUia) {
            Write-Host "[sign] Submitting credentials to Java Swing window via SendKeys (attempt $loginAttempt)..."
            if ($loginAttempt -eq 2) {
                # On retry, click near the upper-middle login box area to ensure focus in the first field
                $cx = [int](($targetWin.Left + $targetWin.Right) / 2)
                $cy = [int]($targetWin.Top + (($targetWin.Bottom - $targetWin.Top) * 0.42))
                [Assemblium.Win32Gui]::ClickAt($cx, $cy)
                Start-Sleep -Milliseconds 300
            }
            [System.Windows.Forms.SendKeys]::SendWait("^a{BACKSPACE}")
            Start-Sleep -Milliseconds 150
            [System.Windows.Forms.SendKeys]::SendWait($escapedLogin)
            Start-Sleep -Milliseconds 250
            [System.Windows.Forms.SendKeys]::SendWait("{TAB}")
            Start-Sleep -Milliseconds 250
            [System.Windows.Forms.SendKeys]::SendWait("^a{BACKSPACE}")
            Start-Sleep -Milliseconds 150
            [System.Windows.Forms.SendKeys]::SendWait($otp)
            Start-Sleep -Milliseconds 250
            [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
        }

        # Wait up to 35s for Certum cloud certificate to mount into Windows Certificate Store
        Write-Host "[sign] Waiting for pinned certificate ($ExpectedSha1) in Windows certificate store..."
        $certDeadline = (Get-Date).AddSeconds(35)
        while ((Get-Date) -lt $certDeadline) {
            $cert = Find-MountedCert -ExpectedSha1 $ExpectedSha1
            if ($cert) {
                Write-Host "[sign] Certificate loaded in Windows store."
                return $cert
            }
            Start-Sleep -Seconds 1
        }

        Write-Host "[sign] Certificate not yet mounted after attempt $loginAttempt."
        $curWins = [Assemblium.Win32Gui]::FindSimplySignWindows()
        foreach ($w in $curWins) {
            Write-Host "[sign] Window state: pid=$($w.Pid) class=$($w.ClassName) visible=$($w.Visible) title='$($w.Title)'"
        }
    }

    $foundCerts = Get-ChildItem -Path "Cert:\CurrentUser\My" -ErrorAction SilentlyContinue
    Write-Host "[sign] CurrentUser\My certificate count: $(($foundCerts | Measure-Object).Count)"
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
