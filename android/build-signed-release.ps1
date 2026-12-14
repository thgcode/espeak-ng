[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$KeystorePath,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$KeyAlias
)

$ErrorActionPreference = 'Stop'

function Set-ChildPassword {
    param(
        [System.Diagnostics.ProcessStartInfo]$StartInfo,
        [string]$Name,
        [System.Security.SecureString]$Password
    )

    $buffer = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)
    try {
        $StartInfo.EnvironmentVariables[$Name] = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($buffer)
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($buffer)
    }
}

$keystore = Get-Item -LiteralPath $KeystorePath
if ($keystore -isnot [System.IO.FileInfo]) {
    throw 'KeystorePath must point to a keystore file.'
}

$startInfo = [System.Diagnostics.ProcessStartInfo]::new()
$startInfo.FileName = $env:ComSpec
$startInfo.Arguments = '/d /c .\gradlew.bat --no-daemon --no-configuration-cache assembleRelease'
$startInfo.WorkingDirectory = $PSScriptRoot
$startInfo.UseShellExecute = $false
$startInfo.EnvironmentVariables['ESPEAK_ANDROID_KEYSTORE'] = $keystore.FullName
$startInfo.EnvironmentVariables['ESPEAK_ANDROID_KEY_ALIAS'] = $KeyAlias

if (!$env:ANDROID_HOME -and !$env:ANDROID_SDK_ROOT -and (Test-Path -LiteralPath 'D:\android\platforms')) {
    $startInfo.EnvironmentVariables['ANDROID_HOME'] = 'D:\android'
}

$storePassword = $null
$keyPassword = $null
$gradleProcess = $null
try {
    $storePassword = Read-Host 'Keystore password' -AsSecureString
    if ($storePassword.Length -eq 0) {
        throw 'The keystore password cannot be empty.'
    }
    $keyPassword = Read-Host 'Key password (press Enter to reuse the keystore password)' -AsSecureString

    Set-ChildPassword $startInfo 'ESPEAK_ANDROID_STORE_PASSWORD' $storePassword
    if ($keyPassword.Length -eq 0) {
        Set-ChildPassword $startInfo 'ESPEAK_ANDROID_KEY_PASSWORD' $storePassword
    } else {
        Set-ChildPassword $startInfo 'ESPEAK_ANDROID_KEY_PASSWORD' $keyPassword
    }
    $gradleProcess = [System.Diagnostics.Process]::Start($startInfo)
} finally {
    $startInfo.EnvironmentVariables.Remove('ESPEAK_ANDROID_STORE_PASSWORD')
    $startInfo.EnvironmentVariables.Remove('ESPEAK_ANDROID_KEY_PASSWORD')
    if ($null -ne $keyPassword) { $keyPassword.Dispose() }
    if ($null -ne $storePassword) { $storePassword.Dispose() }
}

try {
    $gradleProcess.WaitForExit()
    exit $gradleProcess.ExitCode
} finally {
    $gradleProcess.Dispose()
}
