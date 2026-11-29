# PlayCash Firebase 전체 테스트 데이터 초기화 스크립트
# 실행 전 터미널에서 'npx firebase login' 로그인이 완료되어 있어야 합니다.

$Project = "playcash-app"

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "  PlayCash Firebase 유저 및 테스트 데이터 전체 정리" -ForegroundColor Cyan
Write-Host "  대상 프로젝트: $Project" -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan

# 1. Firestore 컬렉션 재귀 삭제
Write-Host "[1/3] Firestore 'users' 컬렉션 및 서브컬렉션(ledger, daily_missions) 삭제 중..." -ForegroundColor Yellow
npx firebase-tools firestore:delete users --recursive --force --project $Project

Write-Host "[2/3] Firestore 'user_missions' 컬렉션 삭제 중..." -ForegroundColor Yellow
npx firebase-tools firestore:delete user_missions --recursive --force --project $Project

Write-Host "[3/3] Firestore 'matches' 컬렉션 삭제 중..." -ForegroundColor Yellow
npx firebase-tools firestore:delete matches --recursive --force --project $Project

Write-Host ""
Write-Host "✅ Firestore 데이터 삭제가 완료되었습니다!" -ForegroundColor Green
Write-Host "👉 Authentication 유저 목록은 콘솔에서 [전체 선택] -> [사용자 삭제]를 누르면 즉시 완료됩니다:" -ForegroundColor Yellow
Write-Host "   https://console.firebase.google.com/project/$Project/authentication/users" -ForegroundColor Cyan
