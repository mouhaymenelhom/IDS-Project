@echo off
cd /d "%~dp0.."
call scripts\start-elasticsearch.bat || exit /b 1
if not exist models\nids_model.joblib (
  echo No trained model found - training first...
  call scripts\train-model.bat || exit /b 1
)
start "NIDS backend" cmd /k scripts\start-backend.bat
timeout /t 5 >nul
start "NIDS frontend" cmd /k scripts\start-frontend.bat
