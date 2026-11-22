@echo off
rem Builds the Android app for residents.
rem   build-apk.cmd https://kabarangay.onrender.com
rem The APK is saved to apps\kabarangay\build\app\outputs\flutter-apk\app-release.apk
if "%~1"=="" (
  echo Give the hosted address, e.g.  build-apk.cmd https://kabarangay.onrender.com
  exit /b 1
)
cd /d "%~dp0apps\kabarangay"
if not exist android\key.properties echo WARNING: no release key yet ^(run make-keystore.ps1^). Using the debug key.
flutter build apk --release --dart-define=API_URL=%~1
