# Chrome 개발 테스트 실행 스크립트 (.env.json 자동 적용 & 세션 유지)
Set-Location -Path $PSScriptRoot\..

# 크롬 재시작 시에도 로그인·localStorage(SharedPreferences) 데이터가 초기화되지 않도록 전용 프로필 디렉터리 지정
$ChromeUserDataDir = "$PSScriptRoot\..\.chrome_dev_profile"
if (-not (Test-Path $ChromeUserDataDir)) {
    New-Item -ItemType Directory -Path $ChromeUserDataDir -Force | Out-Null
}

$Flags = @(
    "-d", "chrome",
    "--web-port=5000",
    "--web-browser-flag=--user-data-dir=$ChromeUserDataDir"
)

if (Test-Path .env.json) {
    Write-Host "[PlayCash] .env.json 환경 변수를 포함하여 Chrome에서 실행합니다 (세션 유지 프로필 적용)..." -ForegroundColor Cyan
    flutter run @Flags --dart-define-from-file=.env.json
} else {
    Write-Host "[PlayCash] Chrome에서 실행합니다 (세션 유지 프로필 적용)..." -ForegroundColor Cyan
    flutter run @Flags
}
