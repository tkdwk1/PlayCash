# PlayCash 실시간 매치 동기화 워커 실행 스크립트 (P1-07)
param(
  [string]$PubgName = "Inonix",
  [string]$SteamId = "76561198034201089"
)

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  PlayCash 매치 동기화 워커 시작 (P1-07)" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "모니터링 대상 배그 닉네임: $PubgName" -ForegroundColor Yellow
Write-Host "모니터링 대상 SteamID64 : $SteamId" -ForegroundColor Yellow
Write-Host "종료하려면 터미널에서 Ctrl+C 를 누르세요.`n" -ForegroundColor Gray

node tool/worker/match_sync_worker.mjs $PubgName $SteamId
