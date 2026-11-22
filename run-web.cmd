@echo off
rem Opens KaBarangay (website version) in Chrome on http://localhost:5000
cd /d "%~dp0apps\kabarangay"
flutter run -d chrome --web-port 5000
