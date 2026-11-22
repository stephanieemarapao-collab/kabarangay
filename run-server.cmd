@echo off
rem Starts the KaBarangay API on http://localhost:8080
cd /d "%~dp0backend"
dart run bin/server.dart
