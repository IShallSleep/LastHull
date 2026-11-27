@echo off
rem Starts a local battle royale server and connects to it.
rem Build first with Build.bat so shiptest.dmb and the tgui bundle exist.
setlocal
set "BYOND=%ProgramFiles(x86)%\BYOND\bin"
set PORT=1337

if not exist "%~dp0shiptest.dmb" (
	echo shiptest.dmb not found. Build the project first: run Build.bat
	pause
	exit /b 1
)

echo Starting server on port %PORT%...
start "Shiptest server" "%BYOND%\dreamdaemon.exe" "%~dp0shiptest.dmb" %PORT% -trusted -invisible

rem Give the server a few seconds to open its port.
timeout /t 8 /nobreak >nul

echo Connecting...
start "" "%BYOND%\dreamseeker.exe" byond://127.0.0.1:%PORT%
