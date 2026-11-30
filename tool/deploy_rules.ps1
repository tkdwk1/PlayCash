# Firebase Firestore Rules 배포 스크립트
Set-Location -Path $PSScriptRoot\..
Write-Host "[PlayCash] Firestore Rules 배포를 시작합니다..." -ForegroundColor Cyan
npx firebase-tools deploy --only firestore:rules
