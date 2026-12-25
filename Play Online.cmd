@echo off
cd /d "%~dp0"
where node.exe >nul 2>nul
if errorlevel 1 (
  echo Node.js 22 or newer is required. Install Node.js or run node server/index.js from a terminal with Node available.
  pause
  exit /b 1
)
echo Open http://localhost:8765 to play Neon Shift.
echo Players on another computer can use this computer's server IP and the room code.
echo Press Ctrl+C to stop the server.
node server\index.js
pause
