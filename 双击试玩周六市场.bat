@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0" || exit /b 1
set "engine=%CD%\Godot_v4.3-stable_win64.exe"
if not exist "%engine%" if defined GODOT4 set "engine=%GODOT4%"
if not exist "%engine%" goto missing
echo 正在准备《盲》的周六市场，第一次打开需要等一会儿。
"%engine%" --headless --path . --import
if errorlevel 1 goto failed
if not exist ".godot\global_script_class_cache.cfg" goto failed
start "" "%engine%" --path . res://scenes/main.tscn -- --level=17
if errorlevel 1 goto failed
popd
exit /b 0

:missing
echo 请从 Godot 官网下载 4.3 标准版，解压后把 Godot_v4.3-stable_win64.exe 放在本文件旁边。
echo https://godotengine.org/download/archive/4.3-stable/
goto stop

:failed
echo 游戏启动失败。请确认已解压整个源码包，且使用的是 Godot 4.3。
:stop
popd
pause
exit /b 1
