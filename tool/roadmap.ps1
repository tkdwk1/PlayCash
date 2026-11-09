<#
.SYNOPSIS
  ROADMAP.md 진행률 갱신 + docs/roadmap.html 대시보드 생성

.EXAMPLE
  powershell -File tool/roadmap.ps1                    # 진행률만 다시 계산
  powershell -File tool/roadmap.ps1 -Done P0-03        # 완료 체크
  powershell -File tool/roadmap.ps1 -Done P0-03,P0-05  # 여러 개
  powershell -File tool/roadmap.ps1 -Undo P0-03        # 체크 해제
#>
param(
  [string[]]$Done = @(),
  [string[]]$Undo = @(),
  [switch]$NoHtml
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$mdPath = Join-Path $root 'ROADMAP.md'
$htmlPath = Join-Path $root 'docs\roadmap.html'
$utf8 = New-Object System.Text.UTF8Encoding($false)

# 쉼표로 이어 쓴 인자도 허용 (-Done "P0-03,P0-05")
$Done = @($Done | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ })
$Undo = @($Undo | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ })

$taskRe  = '^- \[( |x|X)\] `(P\d+-\d+)` \[([^\]]+)\] (.+)$'
$phaseRe = '^## (P\d+)\. (.+)$'

$lines = New-Object System.Collections.Generic.List[string]
$lines.AddRange([string[]][System.IO.File]::ReadAllLines($mdPath, $utf8))

# ── 1. 체크 / 해제 적용 ──
$found = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
  $m = [regex]::Match($lines[$i], $taskRe)
  if (-not $m.Success) { continue }
  $id = $m.Groups[2].Value
  if ($Done -contains $id) { $lines[$i] = $lines[$i] -replace '^- \[ \]', '- [x]'; $found[$id] = $true }
  if ($Undo -contains $id) { $lines[$i] = $lines[$i] -replace '^- \[(x|X)\]', '- [ ]'; $found[$id] = $true }
}
foreach ($id in ($Done + $Undo)) {
  if (-not $found.ContainsKey($id)) { Write-Warning "작업 ID를 찾을 수 없습니다: $id" }
}

# ── 2. 파싱 ──
$phases = New-Object System.Collections.Generic.List[object]
$cur = $null
foreach ($line in $lines) {
  $pm = [regex]::Match($line, $phaseRe)
  if ($pm.Success) {
    $cur = [pscustomobject]@{
      Id = $pm.Groups[1].Value; Title = $pm.Groups[2].Value.Trim()
      Goal = ''; Period = ''; Exit = ''
      Tasks = New-Object System.Collections.Generic.List[object]
    }
    $phases.Add($cur)
    continue
  }
  if ($line -match '^## ') { $cur = $null; continue }
  if ($null -eq $cur) { continue }

  if ($line -match '^> 목표: (.+)$') { $cur.Goal = $Matches[1].Trim(); continue }
  if ($line -match '^> 기간: (.+)$') { $cur.Period = $Matches[1].Trim(); continue }
  if ($line -match '^\*\*완료 기준[^*]*\*\*:?\s*(.+)$') { $cur.Exit = $Matches[1].Trim(); continue }

  $tm = [regex]::Match($line, $taskRe)
  if ($tm.Success) {
    $cur.Tasks.Add([pscustomobject]@{
      Done = ($tm.Groups[1].Value -ne ' ')
      Id   = $tm.Groups[2].Value
      Tag  = $tm.Groups[3].Value
      Text = $tm.Groups[4].Value.Trim()
    })
  }
}

if ($phases.Count -eq 0) { throw 'ROADMAP.md 에서 "## P0. ..." 형식의 단계를 찾지 못했습니다.' }

function Get-Bar([int]$d, [int]$t, [int]$w = 20) {
  if ($t -le 0) { return ([string][char]0x2591) * $w }
  $f = [math]::Round($w * $d / $t)
  return ([string][char]0x2588) * $f + ([string][char]0x2591) * ($w - $f)
}
function Get-Status($p) {
  $d = @($p.Tasks | Where-Object Done).Count
  $t = $p.Tasks.Count
  if ($t -gt 0 -and $d -eq $t) { return '완료' }
  if ($d -gt 0) { return '진행 중' }
  return '대기'
}
function Strip-Md([string]$s) { return ($s -replace '`', '' -replace '\*\*', '') }

$allTasks = @($phases | ForEach-Object { $_.Tasks } | ForEach-Object { $_ })
$total = $allTasks.Count
$doneCount = @($allTasks | Where-Object Done).Count
$pct = if ($total -gt 0) { [math]::Floor(100 * $doneCount / $total) } else { 0 }
$current = $phases | Where-Object { @($_.Tasks | Where-Object { -not $_.Done }).Count -gt 0 } | Select-Object -First 1
$nextTasks = if ($current) { @($current.Tasks | Where-Object { -not $_.Done } | Select-Object -First 5) } else { @() }
$tagStats = $allTasks | Group-Object Tag | Sort-Object Name
$now = Get-Date -Format 'yyyy-MM-dd HH:mm'

# ── 3. ROADMAP.md 진행 현황 블록 ──
$block = New-Object System.Collections.Generic.List[string]
$block.Add('<!-- PROGRESS:START -->')
$block.Add("> 자동 생성 영역 - ``tool/roadmap.ps1`` 로 갱신됩니다. 마지막 갱신: $now")
$block.Add('')
$block.Add("**전체 진행률 $pct% ($doneCount / $total)** ``$(Get-Bar $doneCount $total 30)``")
$block.Add('')
$block.Add('| 단계 | 진행 | 완료 | 상태 |')
$block.Add('|---|---|---|---|')
foreach ($p in $phases) {
  $d = @($p.Tasks | Where-Object Done).Count
  $t = $p.Tasks.Count
  $title = $p.Id + '. ' + $p.Title
  if ($current -and $p.Id -eq $current.Id) { $title = "**$title**" }
  $block.Add("| $title | ``$(Get-Bar $d $t 15)`` | $d / $t | $(Get-Status $p) |")
}
$block.Add('')
$tagLine = ($tagStats | ForEach-Object {
  $d = @($_.Group | Where-Object Done).Count
  "$($_.Name) $d/$($_.Count)"
}) -join ' · '
$block.Add("**유형별**: $tagLine")
$block.Add('')
if ($current) {
  $block.Add("**현재 단계: $($current.Id). $($current.Title) - 다음 할 일**")
  $n = 1
  foreach ($t in $nextTasks) { $block.Add("$n. ``$($t.Id)`` [$($t.Tag)] $($t.Text)"); $n++ }
} else {
  $block.Add('**모든 단계를 완료했습니다!**')
}
$block.Add('<!-- PROGRESS:END -->')

$start = $lines.IndexOf('<!-- PROGRESS:START -->')
$end = $lines.IndexOf('<!-- PROGRESS:END -->')
if ($start -lt 0 -or $end -lt $start) { throw 'ROADMAP.md 에 PROGRESS:START / PROGRESS:END 표시가 없습니다.' }
$lines.RemoveRange($start, $end - $start + 1)
$lines.InsertRange($start, $block)
[System.IO.File]::WriteAllText($mdPath, ($lines -join "`n") + "`n", $utf8)

# ── 4. HTML 대시보드 ──
if (-not $NoHtml) {
  function Esc([string]$s) { return [System.Net.WebUtility]::HtmlEncode((Strip-Md $s)) }
  $colors = @('#F07A6E', '#7A9BFF', '#B184F0', '#F0954A', '#3CC9A5', '#9BA0C4', '#FFC94D')
  $tagColors = @{ '개발' = '#7A9BFF'; '외부' = '#F0954A'; '법무' = '#F07A6E'; '운영' = '#3CC9A5'; '결정' = '#B184F0' }

  $sb = New-Object System.Text.StringBuilder
  [void]$sb.Append(@"
<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>스팀캐시 1인 개발 로드맵</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#12142B;color:#F2F3FA;font-family:-apple-system,"Segoe UI","Malgun Gothic",sans-serif}
.wrap{max-width:860px;margin:0 auto;padding:32px 20px 60px}h1{margin:0 0 6px;font-size:28px}
.sub{color:#9BA0C4;font-size:14px;margin-bottom:20px}.card{background:#1C1F3D;border:1px solid #2E3360;border-radius:12px;padding:16px 18px;margin-bottom:12px}
.bar{height:10px;background:#2E3360;border-radius:6px;overflow:hidden}.bar>i{display:block;height:100%;background:linear-gradient(90deg,#7A9BFF,#B184F0)}
.seg{display:flex;gap:4px;margin:14px 0 6px}.seg div{flex:1;border-radius:6px;padding:6px 8px;font-size:12px;font-weight:700;color:#12142B;position:relative;overflow:hidden}
.seg div span{position:relative}.seg div b{position:absolute;top:0;bottom:0;right:0;background:rgba(18,20,43,.6)}
details{background:#1C1F3D;border:1px solid #2E3360;border-radius:12px;margin-bottom:10px;border-left-width:4px}
summary{cursor:pointer;list-style:none;padding:14px 18px;display:flex;align-items:center;gap:10px}summary::-webkit-details-marker{display:none}
summary .t{font-weight:800;font-size:16px}summary .p{margin-left:auto;font-weight:800;font-size:13px}.meta{color:#9BA0C4;font-size:12px;margin-top:2px}
.body{padding:0 18px 14px}.task{display:flex;gap:10px;align-items:flex-start;padding:9px 0;border-top:1px solid #2E3360;font-size:14px}
.chk{width:18px;height:18px;border-radius:4px;border:2px solid #4A5090;flex:none;margin-top:1px;display:flex;align-items:center;justify-content:center;font-size:12px}
.task.done .chk{background:#3CC9A5;border-color:#3CC9A5;color:#12142B}.task.done .txt{color:#9BA0C4;text-decoration:line-through}
.id{font-family:Consolas,monospace;font-size:12px;color:#9BA0C4;flex:none;margin-top:2px}.tag{font-size:11px;font-weight:700;padding:2px 6px;border-radius:5px;flex:none}
.exit{background:#12142B;border-radius:8px;padding:10px 12px;margin-top:10px;font-size:13px}.exit b{margin-right:6px}
.next li{margin:4px 0;font-size:14px}.cur{font-size:11px;background:#7A9BFF;color:#12142B;border-radius:5px;padding:2px 6px;font-weight:800}
.foot{color:#9BA0C4;font-size:12px;margin-top:20px}
</style></head><body><div class="wrap">
<h1>스팀캐시 1인 개발 로드맵</h1>
<div class="sub">배틀그라운드 우선 · 모바일 중심 · 1인 개발 · 마지막 갱신 $now</div>
"@)
  [void]$sb.Append("<div class='card'><div style='display:flex;margin-bottom:8px'><b>전체 진행률 $pct% ($doneCount / $total)</b></div><div class='bar'><i style='width:$pct%'></i></div>")
  [void]$sb.Append("<div class='seg'>")
  for ($i = 0; $i -lt $phases.Count; $i++) {
    $p = $phases[$i]; $c = $colors[$i % $colors.Count]
    $d = @($p.Tasks | Where-Object Done).Count; $t = [math]::Max(1, $p.Tasks.Count)
    $rest = 100 - [math]::Round(100 * $d / $t)
    [void]$sb.Append("<div style='background:$c' title='$(Esc $p.Title)'><b style='width:$rest%'></b><span>$($p.Id)</span></div>")
  }
  [void]$sb.Append("</div><div class='meta'>")
  [void]$sb.Append((($tagStats | ForEach-Object { $d = @($_.Group | Where-Object Done).Count; "$(Esc $_.Name) $d/$($_.Count)" }) -join ' · '))
  [void]$sb.Append("</div></div>")

  if ($current) {
    [void]$sb.Append("<div class='card' style='border-left:4px solid #FFC94D'><b>다음 할 일</b> <span class='meta'>$(Esc ($current.Id + '. ' + $current.Title))</span><ol class='next'>")
    foreach ($t in $nextTasks) { [void]$sb.Append("<li><span class='id'>$($t.Id)</span> $(Esc $t.Text)</li>") }
    [void]$sb.Append("</ol></div>")
  }

  for ($i = 0; $i -lt $phases.Count; $i++) {
    $p = $phases[$i]; $c = $colors[$i % $colors.Count]
    $d = @($p.Tasks | Where-Object Done).Count; $t = $p.Tasks.Count
    $isCur = ($current -and $p.Id -eq $current.Id)
    $open = if ($isCur) { ' open' } else { '' }
    $curBadge = if ($isCur) { "<span class='cur'>진행 중</span>" } else { '' }
    [void]$sb.Append("<details$open style='border-left-color:$c'><summary><div><div class='t'>$($p.Id). $(Esc $p.Title) $curBadge</div>")
    [void]$sb.Append("<div class='meta'>$(Esc $p.Period)$(if ($p.Goal) { ' · ' + (Esc $p.Goal) })</div></div><span class='p' style='color:$c'>$d / $t</span></summary><div class='body'>")
    foreach ($tk in $p.Tasks) {
      $cls = if ($tk.Done) { 'task done' } else { 'task' }
      $mark = if ($tk.Done) { '&#10003;' } else { '' }
      $tc = if ($tagColors.ContainsKey($tk.Tag)) { $tagColors[$tk.Tag] } else { '#9BA0C4' }
      [void]$sb.Append("<div class='$cls'><div class='chk'>$mark</div><span class='id'>$($tk.Id)</span><span class='tag' style='color:$tc;background:${tc}26'>$(Esc $tk.Tag)</span><span class='txt'>$(Esc $tk.Text)</span></div>")
    }
    if ($p.Exit) { [void]$sb.Append("<div class='exit'><b>완료 기준</b>$(Esc $p.Exit)</div>") }
    [void]$sb.Append("</div></details>")
  }
  [void]$sb.Append("<div class='foot'>체크는 ROADMAP.md 에서 하거나 <code>powershell -File tool/roadmap.ps1 -Done P0-03</code> 실행 후 이 페이지를 새로고침하세요.</div></div></body></html>")

  [System.IO.File]::WriteAllText($htmlPath, $sb.ToString(), $utf8)
}

# ── 5. 콘솔 요약 ──
Write-Host ("전체 진행률 {0}% ({1}/{2})" -f $pct, $doneCount, $total)
foreach ($p in $phases) {
  $d = @($p.Tasks | Where-Object Done).Count
  Write-Host ("  {0,-4} {1} {2,2}/{3,-2} {4}" -f $p.Id, (Get-Bar $d $p.Tasks.Count 15), $d, $p.Tasks.Count, $p.Title)
}
if ($current) {
  Write-Host ("다음 할 일 ({0}):" -f $current.Id)
  foreach ($t in $nextTasks) { Write-Host ("  - {0} [{1}] {2}" -f $t.Id, $t.Tag, (Strip-Md $t.Text)) }
}
