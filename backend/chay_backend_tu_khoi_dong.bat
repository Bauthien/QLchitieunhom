@echo off
chcp 65001 >nul
title QL Chi Tieu Nhom - Backend (tu khoi dong lai)
rem Dung boi chia_se_web.bat. Khi Admin bam "Cap nhat" loai "Co sua backend", server tu dung,
rem vong lap nay chay lai "dotnet run" de bien dich va bat ban moi.
set QLCT_AUTO_RESTART=1
cd /d "%~dp0QLChiTieuNhom.Api"
:lap
echo ================================================
echo   Dang bat backend http://localhost:5080  (dong cua so nay = tat server)
echo ================================================
dotnet run --launch-profile http
echo Server da dung. Bat lai sau 3 giay... (bam Ctrl+C de thoat han)
timeout /t 3 >nul
goto lap
