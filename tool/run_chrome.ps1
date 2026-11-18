# Chrome 개발 테스트 실행 스크립트 (.env.json 자동 적용)
Set-Location -Path $PSScriptRoot\..
if (Test-Path .env.json) {
    Write-Host "[PlayCash] .env.json 환경 변수를 포함하여 Chrome에서 실행합니다..." -ForegroundColor Cyan
    flutter run -d chrome --dart-define-from-file=.env.json
} else {
    Write-Host "[PlayCash] Chrome에서 실행합니다..." -ForegroundColor Cyan
    flutter run -d chrome
}
