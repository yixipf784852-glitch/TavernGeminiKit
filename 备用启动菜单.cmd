@echo off
chcp 65001 >nul
setlocal
title Tavern Gemini Kit
:menu
echo.
echo  1  启动测试酒馆
echo  2  连接 Gemini 或复制地址
echo  3  本地试回一句
echo  4  验收最近请求
echo  5  关闭并核对原设置
echo  6  重新选择酒馆目录
echo  Q  退出菜单
choice /n /c 123456Q /m "请选择 1-6 或 Q "
if errorlevel 7 exit /b
if errorlevel 6 (set "mode=Choose") else if errorlevel 5 (set "mode=Stop") else if errorlevel 4 (set "mode=Verify") else if errorlevel 3 (set "mode=Demo") else if errorlevel 2 (set "mode=Connect") else set "mode=Start"
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0app\launch.ps1" -Action %mode%
goto menu
