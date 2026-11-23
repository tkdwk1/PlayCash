# Firebase Hosting 원클릭 배포 스크립트
Set-Location -Path $PSScriptRoot\..
Write-Host "[PlayCash] Firebase Hosting 배포를 시작합니다..." -ForegroundColor Cyan
npx firebase-tools deploy --only hosting
