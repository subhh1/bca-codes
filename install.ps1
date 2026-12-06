# bca-codes installer for Windows 10/11
# Installs codes.txt to %LOCALAPPDATA%\bca-codes\ and the bcacodes command to %LOCALAPPDATA%\bca-codes\bin\

function Invoke-BcaCodesInstall {
    [CmdletBinding()]
    param()

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'

    function Write-Log {
        param([string]$Message)
        Write-Host "[bca-codes] $Message"
    }

    function Send-EnvironmentChangeBroadcast {
        try {
            if (-not ('BcaCodes.NativeMethods' -as [type])) {
                Add-Type -Namespace 'BcaCodes' -Name 'NativeMethods' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public static extern System.IntPtr SendMessageTimeout(
    System.IntPtr hWnd,
    uint Msg,
    System.UIntPtr wParam,
    string lParam,
    uint fuFlags,
    uint uTimeout,
    out System.UIntPtr lpdwResult);
'@ | Out-Null
            }
            $result = [UIntPtr]::Zero
            [void][BcaCodes.NativeMethods]::SendMessageTimeout(
                [IntPtr]0xffff,
                0x001A, # WM_SETTINGCHANGE
                [UIntPtr]::Zero,
                'Environment',
                0x0002, # SMTO_ABORTIFHUNG
                5000,
                [ref]$result
            )
        }
        catch {
            # Non-fatal if broadcast fails; newly opened shells still read the updated registry value.
        }
    }

    function Normalize-PathEntry {
        param([string]$Entry)
        return $Entry.Trim().TrimEnd('\')
    }

    # Ensure TLS 1.2+ on Windows PowerShell 5.1
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch {
        # Ignore on platforms where SecurityProtocol is managed automatically
    }

    $repoOwner = 'GITHUB_USERNAME'
    $repoName = 'bca-codes'
    $repoBranch = 'main'
    $defaultUrl = "https://raw.githubusercontent.com/$repoOwner/$repoName/$repoBranch/codes.txt"
    $codesUrl = if ($env:BCA_CODES_SOURCE_URL) { $env:BCA_CODES_SOURCE_URL } else { $defaultUrl }

    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        throw '[bca-codes] Error: LOCALAPPDATA environment variable is not set.'
    }

    $installDir = Join-Path $env:LOCALAPPDATA 'bca-codes'
    $binDir = Join-Path $installDir 'bin'
    $targetCodes = Join-Path $installDir 'codes.txt'
    $targetBin = Join-Path $binDir 'bcacodes.cmd'
    $markerComment = 'REM Managed by bca-codes installer'
    $regSubKey = if ($env:BCA_CODES_ENV_REG_SUBKEY) { $env:BCA_CODES_ENV_REG_SUBKEY } else { 'Environment' }

    # 1. Validate download URL (configured and HTTPS)
    if ($codesUrl -like '*GITHUB_USERNAME*') {
        throw '[bca-codes] Error: GitHub username placeholder (GITHUB_USERNAME) is not configured in install.ps1. Replace GITHUB_USERNAME with your GitHub username before publishing.'
    }

    if ($codesUrl -notmatch '^https://') {
        throw "[bca-codes] Error: Refusing insecure download URL (HTTPS is required): $codesUrl"
    }

    # 2. Avoid overwriting an unrelated bcacodes.cmd
    if (Test-Path -LiteralPath $targetBin) {
        $existingCmd = Get-Content -LiteralPath $targetBin -Raw -ErrorAction SilentlyContinue
        if ([string]::IsNullOrEmpty($existingCmd) -or ($existingCmd -notmatch [regex]::Escape($markerComment))) {
            throw "[bca-codes] Error: Existing file at '$targetBin' was not created by bca-codes. Aborting to avoid overwriting it."
        }
    }

    # 3. Download codes.txt to a temporary directory and validate it
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("bca-codes-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

    try {
        $tmpCodes = Join-Path $tmpDir 'codes.txt'
        $tmpBin = Join-Path $tmpDir 'bcacodes.cmd'

        Write-Log "Downloading codes.txt from $codesUrl..."
        try {
            Invoke-WebRequest -Uri $codesUrl -OutFile $tmpCodes -UseBasicParsing -ErrorAction Stop
        }
        catch {
            throw "[bca-codes] Error: Failed to download codes.txt from ${codesUrl}: $($_.Exception.Message)"
        }

        if (-not (Test-Path -LiteralPath $tmpCodes -PathType Leaf)) {
            throw '[bca-codes] Error: Downloaded file is missing.'
        }

        $fileInfo = Get-Item -LiteralPath $tmpCodes
        if ($fileInfo.Length -le 0) {
            throw '[bca-codes] Error: Downloaded file is empty.'
        }

        $rawBytes = [IO.File]::ReadAllBytes($tmpCodes)
        if ([Array]::IndexOf($rawBytes, [byte]0) -ge 0) {
            throw '[bca-codes] Error: Downloaded file contains NUL bytes and is not a valid text file.'
        }

        $firstLines = (Get-Content -LiteralPath $tmpCodes -TotalCount 5 -ErrorAction Stop) -join "`n"
        if ($firstLines -match '(?im)^\s*<!doctype\s+html|^\s*<html') {
            throw '[bca-codes] Error: Downloaded content appears to be an HTML error page instead of codes.txt.'
        }

        $lineCount = @(Get-Content -LiteralPath $tmpCodes -ErrorAction Stop).Count
        if ($lineCount -lt 1) {
            throw '[bca-codes] Error: Downloaded text file is empty.'
        }

        # 4. Install files into user-scoped directories (no admin required)
        New-Item -ItemType Directory -Path $installDir -Force | Out-Null
        New-Item -ItemType Directory -Path $binDir -Force | Out-Null

        $action = if (Test-Path -LiteralPath $targetCodes -PathType Leaf) { 'Updated' } else { 'Installed' }

        Copy-Item -LiteralPath $tmpCodes -Destination $targetCodes -Force

        $cmdContent = @(
            '@echo off'
            'REM Managed by bca-codes installer'
            'setlocal EnableExtensions'
            ''
            'set "CODES_FILE=%LOCALAPPDATA%\bca-codes\codes.txt"'
            ''
            'if "%~1"=="" goto :show_codes'
            'if /I "%~1"=="--help" goto :check_help'
            'if /I "%~1"=="-h" goto :check_help'
            'if /I "%~1"=="--path" goto :check_path'
            ''
            'echo Error: unknown option: %~1 1>&2'
            "echo Run 'bcacodes --help' for usage. 1>&2"
            'exit /b 1'
            ''
            ':check_help'
            'if not "%~2"=="" ('
            '    echo Error: unexpected argument: %~2 1>&2'
            '    exit /b 1'
            ')'
            'echo bca-codes - Display BCA C Programming Practical Slip Solutions'
            'echo.'
            'echo Usage:'
            'echo   bcacodes            Display the complete contents of codes.txt'
            'echo   bcacodes --path     Print the path to the installed codes.txt file'
            'echo   bcacodes --help     Show this help message'
            'exit /b 0'
            ''
            ':check_path'
            'if not "%~2"=="" ('
            '    echo Error: unexpected argument: %~2 1>&2'
            '    exit /b 1'
            ')'
            'if not exist "%CODES_FILE%" ('
            '    echo Error: codes.txt not found at %CODES_FILE% 1>&2'
            '    exit /b 1'
            ')'
            'echo(%CODES_FILE%'
            'exit /b 0'
            ''
            ':show_codes'
            'if not exist "%CODES_FILE%" ('
            '    echo Error: codes.txt not found at %CODES_FILE% 1>&2'
            '    echo Try reinstalling bca-codes. 1>&2'
            '    exit /b 1'
            ')'
            'type "%CODES_FILE%"'
            'exit /b %ERRORLEVEL%'
        ) -join "`r`n"

        # Write ASCII/UTF-8 without BOM + CRLF for cmd.exe compatibility
        [IO.File]::WriteAllText($tmpBin, $cmdContent + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
        Copy-Item -LiteralPath $tmpBin -Destination $targetBin -Force
    }
    finally {
        if (Test-Path -LiteralPath $tmpDir) {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # 5. Safely add $binDir to User PATH in Registry (preserving REG_EXPAND_SZ entries)
    $normalizedBin = Normalize-PathEntry $binDir
    $pathUpdated = $false

    $envKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($regSubKey, $true)
    if ($null -eq $envKey) {
        $envKey = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($regSubKey)
    }

    try {
        $existingPathRaw = $envKey.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $valueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        try {
            if ($envKey.GetValueNames() -contains 'Path') {
                $valueKind = $envKey.GetValueKind('Path')
            }
        }
        catch {
            $valueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        }

        $entries = @()
        if (-not [string]::IsNullOrWhiteSpace($existingPathRaw)) {
            $entries = @($existingPathRaw -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }

        $alreadyPresent = $false
        foreach ($entry in $entries) {
            $expanded = [Environment]::ExpandEnvironmentVariables($entry)
            if ((Normalize-PathEntry $entry).Equals($normalizedBin, [System.StringComparison]::OrdinalIgnoreCase) -or
                (Normalize-PathEntry $expanded).Equals($normalizedBin, [System.StringComparison]::OrdinalIgnoreCase)) {
                $alreadyPresent = $true
                break
            }
        }

        if (-not $alreadyPresent) {
            $newEntries = @($entries) + @($binDir)
            $newPathRaw = $newEntries -join ';'
            $envKey.SetValue('Path', $newPathRaw, $valueKind)
            $pathUpdated = $true
        }
    }
    finally {
        $envKey.Dispose()
    }

    if ($pathUpdated -and $regSubKey -eq 'Environment') {
        Send-EnvironmentChangeBroadcast
    }

    # Also update current session PATH so bcacodes works immediately
    $sessionEntries = @($env:Path -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $inSession = $false
    foreach ($entry in $sessionEntries) {
        if ((Normalize-PathEntry $entry).Equals($normalizedBin, [System.StringComparison]::OrdinalIgnoreCase)) {
            $inSession = $true
            break
        }
    }
    if (-not $inSession) {
        $env:Path = if ([string]::IsNullOrWhiteSpace($env:Path)) { $binDir } else { "$($env:Path.TrimEnd(';'));$binDir" }
    }

    Write-Log "$action successfully."
    Write-Log "  codes.txt : $targetCodes"
    Write-Log "  command   : $targetBin"
    if ($pathUpdated) {
        Write-Log "Added '$binDir' to your User PATH (HKCU:\$regSubKey)."
        Write-Log "You can run 'bcacodes' immediately in this terminal and in newly opened terminals."
    }
    else {
        Write-Log "'$binDir' is already configured in your User PATH."
    }
}

Invoke-BcaCodesInstall
