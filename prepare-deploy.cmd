@echo off
rem Builds the website for hosting into hosting\web.
rem Run this, then commit and push, whenever the app's screens change:
rem   prepare-deploy.cmd
rem   git add hosting
rem   git commit -m "Update website"
rem   git push
cd /d "%~dp0apps\kabarangay"
flutter build web --release --dart-define=API_URL=same-origin -o "%~dp0hosting\web"
