@echo off
setlocal
cd /d "%~dp0.."

echo === NIDS setup ===
if not exist .env (
  copy .env.example .env >nul
  echo Created .env. Set FIREBASE_PROJECT_ID and put your service-account JSON in secrets\firebase-service-account.json
)

if not exist backend\.venv (
  python -m venv backend\.venv || (echo Python 3.10+ is required & exit /b 1)
)
call backend\.venv\Scripts\activate.bat
python -m pip install --upgrade pip
pip install -r backend\requirements.txt || exit /b 1
echo.
echo Optional live capture (needs Npcap): pip install -r backend\requirements-live.txt

echo.
echo === Flutter ===
cd frontend
if not exist windows (
  rem Generate platform folders in a scratch project and copy only those folders (never touches lib/ or pubspec.yaml)
  call flutter create --platforms=windows,web --project-name nids_dashboard _scaffold || exit /b 1
  xcopy _scaffold\windows windows\ /E /I /Y >nul
  xcopy _scaffold\web web\ /E /I /Y >nul
  rmdir /S /Q _scaffold
)
call flutter pub get
echo.
echo Firebase: run "flutterfire configure" in frontend\ (see README) to generate lib\firebase_options.dart.
echo Setup complete. Next: put unsw_train.csv and unsw_test.csv in data\, then run scripts\train-model.bat
