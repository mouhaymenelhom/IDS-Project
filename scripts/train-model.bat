@echo off
cd /d "%~dp0..\backend"
call .venv\Scripts\activate.bat
rem Default profile "compat" serves BOTH replay and live capture. For max offline accuracy (replay only):
rem   python train_model.py --profile full
python train_model.py %*
