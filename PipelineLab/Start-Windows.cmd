@echo off
setlocal
cd /d "%~dp0"
echo Starting Pipeline Lab. Keep this window open while using the simulator.
py -3 -c "import sys; sys.exit(sys.version_info[:2] < (3,10))" >nul 2>&1
if not errorlevel 1 (
  py -3 lab.py
  goto end
)
python -c "import sys; sys.exit(sys.version_info[:2] < (3,10))" >nul 2>&1
if not errorlevel 1 (
  python lab.py
  goto end
)
echo Python 3.10 or newer was not found. Install Python for Windows and try again.
:end
pause
