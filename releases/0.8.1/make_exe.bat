@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title GeoViewPlus 0.8.1 - EXE erstellen

echo ==========================================================
echo  GeoViewPlus 0.8.1 - Windows-EXE mit Lazarus erstellen
echo ==========================================================
echo.

set "LAZBUILD="
where lazbuild >nul 2>nul && set "LAZBUILD=lazbuild"
if not defined LAZBUILD if exist "C:\lazarus\lazbuild.exe" set "LAZBUILD=C:\lazarus\lazbuild.exe"
if not defined LAZBUILD if exist "%ProgramFiles%\Lazarus\lazbuild.exe" set "LAZBUILD=%ProgramFiles%\Lazarus\lazbuild.exe"
if not defined LAZBUILD (
    echo FEHLER: lazbuild wurde nicht gefunden.
    echo Lazarus installieren: https://www.lazarus-ide.org
    goto :failed
)

echo Benutze: %LAZBUILD%
"%LAZBUILD%" --build-mode=Default GeoViewPlus.lpi
if errorlevel 1 goto :failed
if not exist "GeoViewPlus.exe" goto :failed

echo.
echo ==========================================================
echo ERFOLG: GeoViewPlus.exe wurde erstellt.
echo ==========================================================
pause
exit /b 0

:failed
echo.
echo ==========================================================
echo FEHLER: Der EXE-Bau wurde nicht erfolgreich abgeschlossen.
echo ==========================================================
pause
exit /b 1
