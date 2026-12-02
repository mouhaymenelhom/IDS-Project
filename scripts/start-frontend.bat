@echo off
cd /d "%~dp0..\frontend"
rem Chrome (simplest). For a Windows desktop app use:  flutter run -d windows
flutter run -d chrome --dart-define=API_BASE=http://localhost:8000
