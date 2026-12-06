# bca-codes uninstaller for Windows 10/11
# Cleanly removes only files and User PATH entries created by bca-codes.

function Invoke-BcaCodesUninstall {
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
            # Non-fatal if broadcast fails
        }
    }

    function Normalize-PathEntry {
        param([string]$Entry)
        return $Entry.Trim().TrimEnd('\')
    }

    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        throw '[bca-codes] Error: LOCALAPPDATA environment variable is not set.'
    }

    $installDir = Join-Path $env:LOCALAPPDATA 'bca-codes'
    $binDir = Join-Path $installDir 'bin'
    $targetCodes = Join-Path $installDir 'codes.txt'
    $targetBin = Join-Path $binDir 'bcacodes.cmd'
    $markerComment = 'REM Managed by bca-codes installer'
    $regSubKey = if ($env:BCA_CODES_ENV_REG_SUBKEY) { $env:BCA_CODES_ENV_REG_SUBKEY } else { 'Environment' }
    $normalizedBin = Normalize-PathEntry $binDir

    $removedAnything = $false

    # 1. Remove installed codes.txt
    if (Test-Path -LiteralPath $targetCodes -PathType Leaf) {
        Remove-Item -LiteralPath $targetCodes -Force
        Write-Log "Removed $targetCodes"
        $removedAnything = $true
    }

    # 2. Remove bcacodes.cmd only if it belongs to bca-codes
    if (Test-Path -LiteralPath $targetBin -PathType Leaf) {
        $existingCmd = Get-Content -LiteralPath $targetBin -Raw -ErrorAction SilentlyContinue
        if (-not [string]::IsNullOrEmpty($existingCmd) -and ($existingCmd -match [regex]::Escape($markerComment))) {
            Remove-Item -LiteralPath $targetBin -Force
            Write-Log "Removed $targetBin"
            $removedAnything = $true
        }
        else {
            Write-Warning "[bca-codes] Skipped '$targetBin' because it does not appear to be managed by bca-codes."
        }
    }

    # 3. Remove binDir and installDir only if empty (preserve any unrelated files)
    if (Test-Path -LiteralPath $binDir -PathType Container) {
        if (@(Get-ChildItem -LiteralPath $binDir -Force).Count -eq 0) {
            Remove-Item -LiteralPath $binDir -Force
            Write-Log "Removed directory $binDir"
            $removedAnything = $true
        }
        else {
            Write-Warning "[bca-codes] Directory '$binDir' was not removed because it contains other files not created by bca-codes."
        }
    }

    if (Test-Path -LiteralPath $installDir -PathType Container) {
        if (@(Get-ChildItem -LiteralPath $installDir -Force).Count -eq 0) {
            Remove-Item -LiteralPath $installDir -Force
            Write-Log "Removed directory $installDir"
            $removedAnything = $true
        }
        else {
            Write-Warning "[bca-codes] Directory '$installDir' was not removed because it contains other files not created by bca-codes."
        }
    }

    # 4. Remove only bca-codes PATH entry from User PATH in Registry
    $pathChanged = $false
    $envKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($regSubKey, $true)
    if ($null -ne $envKey) {
        try {
            if ($envKey.GetValueNames() -contains 'Path') {
                $existingPathRaw = $envKey.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                $valueKind = $envKey.GetValueKind('Path')

                if (-not [string]::IsNullOrWhiteSpace($existingPathRaw)) {
                    $rawEntries = @($existingPathRaw -split ';')
                    $keptEntries = New-Object System.Collections.Generic.List[string]
                    foreach ($entry in $rawEntries) {
                        if ([string]::IsNullOrWhiteSpace($entry)) {
                            continue
                        }
                        $expanded = [Environment]::ExpandEnvironmentVariables($entry)
                        if ((Normalize-PathEntry $entry).Equals($normalizedBin, [System.StringComparison]::OrdinalIgnoreCase) -or
                            (Normalize-PathEntry $expanded).Equals($normalizedBin, [System.StringComparison]::OrdinalIgnoreCase)) {
                            $pathChanged = $true
                        }
                        else {
                            $keptEntries.Add($entry)
                        }
                    }

                    if ($pathChanged) {
                        if ($keptEntries.Count -eq 0) {
                            $envKey.DeleteValue('Path', $false)
                        }
                        else {
                            $envKey.SetValue('Path', ($keptEntries.ToArray() -join ';'), $valueKind)
                        }
                        Write-Log "Removed '$binDir' from User PATH (HKCU:\$regSubKey)."
                        $removedAnything = $true
                    }
                }
            }
        }
        finally {
            $envKey.Dispose()
        }
    }

    if ($pathChanged -and $regSubKey -eq 'Environment') {
        Send-EnvironmentChangeBroadcast
    }

    # Also remove from current PowerShell session PATH
    if (-not [string]::IsNullOrWhiteSpace($env:Path)) {
        $keptSession = @($env:Path -split ';' | Where-Object {
            (-not [string]::IsNullOrWhiteSpace($_)) -and
            (-not (Normalize-PathEntry $_).Equals($normalizedBin, [System.StringComparison]::OrdinalIgnoreCase))
        })
        $env:Path = $keptSession -join ';'
    }

    # 5. Clean up any leftover package-specific temporary files
    $tempRoot = [IO.Path]::GetTempPath()
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        $leftovers = @(Get-ChildItem -LiteralPath $tempRoot -Filter 'bca-codes-*' -Force -ErrorAction SilentlyContinue)
        foreach ($item in $leftovers) {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
            Write-Log "Removed leftover temporary item $($item.FullName)"
            $removedAnything = $true
        }
    }

    if ($removedAnything) {
        Write-Log 'Uninstallation complete.'
    }
    else {
        Write-Log 'bca-codes is not installed. Nothing to remove.'
    }
}

Invoke-BcaCodesUninstall
