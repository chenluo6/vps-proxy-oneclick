@echo off
setlocal
cd /d "%~dp0"
title 第二步 - 部署这台电脑
net session >nul 2>&1
if not "%errorlevel%"=="0" (
    echo 需要管理员权限，正在申请...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0step2-deploy-pc.ps1"
echo.
echo ============================================
echo  结束。按任意键关闭窗口
echo ============================================
pause >nul