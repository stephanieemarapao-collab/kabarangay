# Creates the KaBarangay release signing key (run ONCE, by you).
#   powershell -ExecutionPolicy Bypass -File .\make-keystore.ps1
# The key is saved in your user folder, outside the project. Back it up:
# if it is lost, residents cannot update the installed app.

$ErrorActionPreference = 'Stop'
$jks = Join-Path $env:USERPROFILE 'kabarangay-release.jks'
$props = Join-Path $PSScriptRoot 'apps\kabarangay\android\key.properties'
if (Test-Path $jks) { Write-Host "A key already exists at $jks. Not overwriting it."; exit 1 }

$keytool = @(
  "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
  "$env:JAVA_HOME\bin\keytool.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $keytool) { $keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source }
if (-not $keytool) { Write-Host 'keytool not found. Install Android Studio first.'; exit 1 }

$secure = Read-Host 'Choose a password for the signing key (at least 6 characters)' -AsSecureString
$again = Read-Host 'Type it again' -AsSecureString
$pw = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
$pw2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($again))
if ($pw -ne $pw2 -or $pw.Length -lt 6) { Write-Host 'Passwords do not match or are too short.'; exit 1 }

& $keytool -genkeypair -v -keystore $jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 `
  -alias kabarangay -storepass $pw -keypass $pw `
  -dname 'CN=KaBarangay, OU=Barangay San Andres, O=KaBarangay, L=Panaon, ST=Misamis Occidental, C=PH'

@"
storeFile=$($jks -replace '\\','/')
storePassword=$pw
keyAlias=kabarangay
keyPassword=$pw
"@ | Set-Content -Encoding ascii $props

Write-Host ''
Write-Host "Done. Key: $jks"
Write-Host "Settings: $props (kept out of git)"
Write-Host 'Back up the .jks file and remember the password.'
