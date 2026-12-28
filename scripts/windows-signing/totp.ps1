# MIT License - Assemblium RFC 6238 / RFC 4226 TOTP helper (bare Base32 & otpauth:// URI)

function Read-PinnedKeyValues {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Pinned config file not found: $Path"
    }
    $map = @{}
    foreach ($line in (Get-Content -LiteralPath $Path)) {
        $trimmed = $line.Trim()
        if ($trimmed -eq "" -or $trimmed.StartsWith("#")) { continue }
        $idx = $trimmed.IndexOf("=")
        if ($idx -lt 1) { throw "Malformed key=value line in $Path" }
        $k = $trimmed.Substring(0, $idx).Trim()
        $v = $trimmed.Substring($idx + 1).Trim()
        $map[$k] = $v
    }
    return $map
}

function Parse-TotpSecret {
    param([Parameter(Mandatory)][string]$RawSecret)
    $s = $RawSecret.Trim()
    if ([string]::IsNullOrWhiteSpace($s)) {
        throw "TOTP secret is empty"
    }
    $result = @{
        Secret    = $s
        Digits    = 6
        Period    = 30
        Algorithm = "SHA1"
    }
    if ($s.StartsWith("otpauth://", [System.StringComparison]::OrdinalIgnoreCase)) {
        $uri = [System.Uri]$s
        if (-not $uri.Host.Equals("totp", [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Unsupported otpauth type: $($uri.Host) (expected totp)"
        }
        $query = $uri.Query.TrimStart("?")
        $foundSecret = ""
        foreach ($pair in ($query -split "&")) {
            if ([string]::IsNullOrWhiteSpace($pair)) { continue }
            $eq = $pair.IndexOf("=")
            if ($eq -lt 1) { continue }
            $k = [System.Uri]::UnescapeDataString($pair.Substring(0, $eq)).ToLowerInvariant()
            $v = [System.Uri]::UnescapeDataString($pair.Substring($eq + 1))
            switch ($k) {
                "secret"    { $foundSecret = $v.Trim() }
                "digits"    { $result.Digits = [int]$v }
                "period"    { $result.Period = [int]$v }
                "algorithm" { $result.Algorithm = $v.Trim().ToUpperInvariant() }
            }
        }
        if ([string]::IsNullOrWhiteSpace($foundSecret)) {
            throw "otpauth:// URI is missing required 'secret' query parameter"
        }
        $result.Secret = $foundSecret
    }
    return $result
}

function ConvertFrom-Base32String {
    param([Parameter(Mandatory)][string]$Encoded)
    $clean = ($Encoded -replace "[\s\-=]", "").ToUpperInvariant()
    if ($clean.Length -eq 0) {
        throw "Base32 secret is empty"
    }
    $alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
    $bytes = New-Object System.Collections.Generic.List[byte]
    $buffer = 0
    $bitsLeft = 0
    foreach ($ch in $clean.ToCharArray()) {
        $val = $alphabet.IndexOf($ch)
        if ($val -lt 0) {
            throw "Invalid Base32 character in TOTP secret"
        }
        $buffer = ($buffer -shl 5) -bor $val
        $bitsLeft += 5
        while ($bitsLeft -ge 8) {
            $bitsLeft -= 8
            $bytes.Add([byte](($buffer -shr $bitsLeft) -band 0xFF))
        }
    }
    return $bytes.ToArray()
}

function Get-TotpCode {
    param(
        [Parameter(Mandatory)][byte[]]$KeyBytes,
        [long]$UnixTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(),
        [int]$StepSeconds = 30,
        [int]$Digits = 6,
        [string]$Algorithm = "SHA1"
    )
    $counter = [long][Math]::Floor($UnixTime / $StepSeconds)
    $msg = New-Object byte[] 8
    for ($i = 7; $i -ge 0; $i--) {
        $msg[$i] = [byte]($counter -band 0xFF)
        $counter = $counter -shr 8
    }
    $hmac = switch ($Algorithm.ToUpperInvariant()) {
        "SHA1"   { New-Object System.Security.Cryptography.HMACSHA1   -ArgumentList (,$KeyBytes) }
        "SHA256" { New-Object System.Security.Cryptography.HMACSHA256 -ArgumentList (,$KeyBytes) }
        "SHA512" { New-Object System.Security.Cryptography.HMACSHA512 -ArgumentList (,$KeyBytes) }
        default  { throw "Unsupported TOTP HMAC algorithm: $Algorithm" }
    }
    try {
        $hash = $hmac.ComputeHash($msg)
    } finally {
        $hmac.Dispose()
    }
    $offset = $hash[$hash.Length - 1] -band 0x0F
    $binary = (($hash[$offset] -band 0x7F) -shl 24) `
        -bor (($hash[$offset + 1] -band 0xFF) -shl 16) `
        -bor (($hash[$offset + 2] -band 0xFF) -shl 8) `
        -bor ($hash[$offset + 3] -band 0xFF)
    $mod = [long][Math]::Pow(10, $Digits)
    $otp = $binary % $mod
    return $otp.ToString(("D" + $Digits))
}

function Get-FreshTotpCodeFromBase32 {
    param(
        [Parameter(Mandatory)][string]$Base32Secret,
        [int]$MinRemainingSeconds = 8,
        [int]$StepSeconds = 0,
        [int]$Digits = 0
    )
    $parsed = Parse-TotpSecret -RawSecret $Base32Secret
    $step = if ($StepSeconds -gt 0) { $StepSeconds } else { $parsed.Period }
    $digs = if ($Digits -gt 0) { $Digits } else { $parsed.Digits }
    $algo = $parsed.Algorithm

    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $rem = $step - ($now % $step)
    if ($rem -lt $MinRemainingSeconds) {
        Start-Sleep -Seconds ($rem + 1)
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }
    $key = ConvertFrom-Base32String -Encoded $parsed.Secret
    return Get-TotpCode -KeyBytes $key -UnixTime $now -StepSeconds $step -Digits $digs -Algorithm $algo
}

function Find-SignToolExe {
    $kitsRoot = "C:\Program Files (x86)\Windows Kits\10\bin"
    if (Test-Path -LiteralPath $kitsRoot) {
        $candidates = Get-ChildItem -LiteralPath $kitsRoot -Directory |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName "x64\signtool.exe" } |
            Where-Object { Test-Path -LiteralPath $_ }
        if ($candidates) {
            return ($candidates | Select-Object -First 1)
        }
    }
    $cmd = Get-Command signtool.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "Could not locate Microsoft signtool.exe in Windows Kits or PATH"
}
