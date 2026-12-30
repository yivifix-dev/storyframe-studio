@echo off
chcp 65001 >nul
title StoryFrame Studio - Instalador de Blender 3D para Windows
echo ===============================================================
echo   StoryFrame Studio - Instalador Automatico de Blender (Windows)
echo ===============================================================
echo.

where blender >nul 2>&1
if %errorlevel%==0 (
    echo [OK] Blender ya esta disponible en tu PATH:
    blender --version | findstr /i "Blender"
    echo.
    echo Puedes abrir StoryFrame Studio y pulsar "Blender 3D" -> "Detectar".
    pause
    exit /b 0
)

for /d %%D in ("C:\Program Files\Blender Foundation\Blender*") do (
    if exist "%%D\blender.exe" (
        echo [OK] Blender ya esta instalado en:
        echo     %%D\blender.exe
        echo.
        echo StoryFrame Studio lo detectara automaticamente al abrirlo.
        pause
        exit /b 0
    )
)

echo [1/2] Verificando winget (instalador oficial de Windows)...
where winget >nul 2>&1
if %errorlevel%==0 (
    echo [2/2] Instalando Blender Foundation (gratis y oficial) via winget...
    echo       Espera unos momentos...
    winget install -e --id BlenderFoundation.Blender --accept-package-agreements --accept-source-agreements
    if %errorlevel%==0 (
        echo.
        echo ===============================================================
        echo   [LISTO] Blender se instalo correctamente.
        echo   Abre StoryFrame Studio -> boton "Blender 3D" -> "Auto-detectar"
        echo ===============================================================
        pause
        exit /b 0
    )
)

echo.
echo [AVISO] No se pudo completar la instalacion automatica con winget.
echo Abriendo la pagina oficial de descarga de Blender en tu navegador...
start https://www.blender.org/download/
echo.
echo Instala el archivo .msi de Windows y luego pulsa "Auto-detectar" en StoryFrame Studio.
pause
