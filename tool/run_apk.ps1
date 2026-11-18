# Android 디바이스/에뮬레이터 실행 스크립트 (.env.json 자동 적용)
Set-Location -Path $PSScriptRoot\..
if (Test-Path .env.json) {
    Write-Host "[PlayCash] .env.json 환경 변수를 포함하여 Android에서 실행합니다..." -ForegroundColor Cyan
    flutter run -d android --dart-define-from-file=.env.json
} else {
    Write-Host "[PlayCash] Android에서 실행합니다..." -ForegroundColor Cyan
    flutter run -d android
}
