@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"

rem Partida de prueba aparte: la partida normal no se toca.
rem Para repetir una: PROBAR_PISO_1.bat NUMERO
set "N=%~1"
if not defined N set "N=%RANDOM%%RANDOM%"
set "PIXELCOMBAT_CHARACTER=user://prueba_%N%_personaje.json"
set "PIXELCOMBAT_PROGRESS=user://prueba_%N%_partida.json"
set "PIXELCOMBAT_MISSION="
rem No leer ni escribir los objetos unicos reclamados en la partida normal.
set "PIXELCOMBAT_NO_SAVE=1"

echo Partida de prueba numero %N%
echo Crea un personaje y entra al piso 1: te toca una mision al azar.
echo Para repetir esta partida: PROBAR_PISO_1.bat %N%
echo.

set "GODOT_EXE="
if not defined GODOT goto :buscar_local
set "GODOT_EXE=%GODOT:"=%"
if not exist "%GODOT_EXE%" goto :buscar_local
if not exist "%GODOT_EXE%\*" goto :encontrado
:buscar_local
set "GODOT_EXE=%LOCALAPPDATA%\Programs\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT_EXE%" goto :encontrado
set "GODOT_EXE=%LOCALAPPDATA%\Programs\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"
if exist "%GODOT_EXE%" goto :encontrado
echo.
echo No se encontro Godot 4.7.2.
echo Falta el archivo Godot_v4.7.2-stable_win64.exe en esta carpeta:
echo   "%LOCALAPPDATA%\Programs\Godot\4.7.2"
echo Descargalo de godotengine.org y ponlo ahi, o define la variable GODOT
echo con la ruta completa de tu ejecutable de Godot.
echo.
pause
exit /b 1

:encontrado
echo Preparando el juego. La primera vez tarda unos minutos...
start "" /b /wait "%GODOT_EXE%" --headless --path . --import
if not "%ERRORLEVEL%"=="0" goto :error
echo Abriendo el juego...
start "" /b /wait "%GODOT_EXE%" --path .
if not "%ERRORLEVEL%"=="0" goto :error
exit /b 0

:error
echo.
echo Godot termino con un error. Revisa los mensajes de arriba o el archivo:
echo   "%APPDATA%\Godot\app_userdata\PixelCombat 3D\logs\godot.log"
echo.
pause
exit /b 1
