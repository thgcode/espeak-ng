[CmdletBinding()]
param(
    [string]$AdbPath = 'D:\android\platform-tools\adb.exe',
    [string]$Serial,
    [string]$OutputPath = "espeak-android-crash-$(Get-Date -Format 'yyyyMMdd-HHmmss-fff').txt"
)

$ErrorActionPreference = 'Stop'
$package = 'com.reecedunn.espeak'
$deviceArgs = @()
if ($Serial) {
    $deviceArgs = @('-s', $Serial)
}

function Invoke-DeviceAdb {
    param([string[]]$Arguments)

    $lines = & $AdbPath @deviceArgs @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "ADB failed while running '$($Arguments -join ' ')' (exit code $LASTEXITCODE)."
    }
    return ($lines -join "`n")
}

function Get-AppCrashReports {
    param([string]$Tag)

    $dump = Invoke-DeviceAdb -Arguments @('shell', 'dumpsys', 'dropbox', '--print', $Tag)
    $processPattern = '(?m)^Process:\s+' + [regex]::Escape($package) + '(?::[^\r\n]+)?[ \t]*\r?$'
    $reports = $dump -split '(?m)^={10,}\r?$' | Where-Object { $_ -match $processPattern }
    if (!$reports) {
        return 'No retained reports for this app.'
    }
    return (($reports | ForEach-Object { $_.Trim() }) -join "`n`n")
}

$connectedSerial = Invoke-DeviceAdb -Arguments @('get-serialno')
$nativeCrashes = Get-AppCrashReports -Tag 'data_app_native_crash'
$javaCrashes = Get-AppCrashReports -Tag 'data_app_crash'
$exitHistory = Invoke-DeviceAdb -Arguments @('shell', 'dumpsys', 'activity', 'exit-info', $package)

$report = @"
eSpeak NG Android crash report
Captured $(Get-Date -Format o)
Device $connectedSerial
Package $package

=== Native crash reports ===
$nativeCrashes

=== Java crash reports ===
$javaCrashes

=== Process exit history ===
$exitHistory
"@

Set-Content -LiteralPath $OutputPath -Value $report -Encoding UTF8
Write-Output (Get-Item -LiteralPath $OutputPath).FullName
