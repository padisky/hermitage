@echo off
rem Builds the fast solver. A Godot that is open keeps using the old file until you restart it.
cd /d "%~dp0"
set "PATH=%PATH%;%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
for /f "tokens=*" %%i in ('vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath') do set "VS=%%i"
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul
cl /nologo /O2 /std:c++17 /EHsc /MT /LD solver.cpp /Fe:hermitage_new.dll /link /NOIMPLIB /NOEXP
if errorlevel 1 exit /b 1
del solver.obj
del /q hermitage_old*.dll 2>nul
if exist hermitage.dll ren hermitage.dll hermitage_old%RANDOM%.dll
move /y hermitage_new.dll hermitage.dll
del /q hermitage_old*.dll 2>nul
exit /b 0
