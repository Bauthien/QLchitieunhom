@echo off
chcp 65001 >nul
title QL Chi Tieu Nhom - Chia se qua ngrok
cd /d "%~dp0"
netstat -ano | findstr /r /c:":5080 .*LISTENING" >nul && (
  echo Backend dang chay o cong 5080. Hay dong cua so backend cu roi chay lai file nay.
  pause & exit /b 1
)
echo ================================================
echo   1/3  Dung ban web cua app (lan dau mat 1-2 phut)
echo ================================================
call flutter build web --release --no-wasm-dry-run
if errorlevel 1 ( echo Dung ban web that bai. & pause & exit /b 1 )

echo ================================================
echo   2/3  Chep ban web vao backend\QLChiTieuNhom.Api\wwwroot
echo        (giu nguyen thu muc uploads chua anh san pham)
echo ================================================
robocopy "build\web" "backend\QLChiTieuNhom.Api\wwwroot" /E /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 ( echo Chep tep that bai. & pause & exit /b 1 )

echo ================================================
echo   3/3  Bat backend (cua so rieng) va ngrok
echo        Link chia se la dong "Forwarding https://...."
echo        Dong cua so nay = tat link. Dong cua so backend = tat server.
echo        Sua code xong: vao web bang tai khoan Admin, bam nut Cap nhat o trang Tong quan.
echo ================================================
start "QL Chi Tieu Nhom - Backend" "%~dp0backend\chay_backend_tu_khoi_dong.bat"
timeout /t 15 >nul
ngrok http 5080
pause
