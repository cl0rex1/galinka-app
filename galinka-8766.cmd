@echo off
rem Double-click: build Galinka for the web and open it at http://localhost:8766
rem Only Latin letters here: cmd misreads UTF-8 batch files after "call".
cd /d "%~dp0"

rem Flutter from PATH, otherwise the copy that lives next to the old Galinka repository.
set FLUTTER=flutter
where flutter >nul 2>&1 || set FLUTTER="%~dp0..\Galinka\.tools\flutter\bin\flutter"

echo Building Galinka, about 30-60 seconds...
call %FLUTTER% build web --dart-define=FORCE_INTRO=true
if errorlevel 1 goto failed

rem Restart the server on 8766: an older one may still let the browser cache the previous build.
for /f "tokens=5" %%p in ('netstat -ano ^| findstr ":8766 " ^| findstr LISTENING') do taskkill /pid %%p /f >nul 2>&1
start "Galinka server 8766 - close this window to stop" python tool\serve_web.py

ping -n 3 127.0.0.1 >nul
start "" http://localhost:8766
echo Done: http://localhost:8766
exit /b 0

:failed
echo Build failed, see the errors above.
pause
exit /b 1
