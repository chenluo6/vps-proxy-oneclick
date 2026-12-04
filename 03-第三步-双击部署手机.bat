@echo off
setlocal
cd /d "%~dp0"
title 第三步 - 部署安卓手机
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0step3-deploy-android.ps1"
echo.
echo ============================================
echo  结束。按任意键关闭窗口
echo ============================================
pause >nul