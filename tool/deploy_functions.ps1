# Firebase Functions 배포 스크립트
Write-Host "Firebase Functions (5분 주기 매치 동기화 워커) 배포를 시작합니다..." -ForegroundColor Cyan

# 1. functions 디렉터리 의존성 설치
Set-Location functions
npm install
Set-Location ..

# 2. Firebase Functions 배포
npx firebase-tools deploy --only functions
