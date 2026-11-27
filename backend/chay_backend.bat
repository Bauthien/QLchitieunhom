@echo off
chcp 65001 >nul
title QL Chi Tieu Nhom - Backend API (http://localhost:5080)
echo ================================================
echo   QL CHI TIEU NHOM - Backend API + SQL Server
echo   Dia chi: http://localhost:5080
echo   Lan dau chay se tu tao database QLChiTieuNhomDB
echo   Dong cua so nay = tat server
echo ================================================
cd /d "%~dp0QLChiTieuNhom.Api"
dotnet run --launch-profile http
pause
