#!/usr/bin/env node

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const root = path.resolve(__dirname, '..');
const mdPath = path.join(root, 'ROADMAP.md');
const htmlPath = path.join(root, 'docs', 'roadmap.html');

function parseArgs() {
  const args = process.argv.slice(2);
  const done = [];
  const undo = [];
  let noHtml = false;

  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--done' || arg === '-Done' || arg === '-d') {
      const val = args[++i] || '';
      done.push(...val.split(',').map(s => s.trim().toUpperCase()).filter(Boolean));
    } else if (arg.startsWith('--done=') || arg.startsWith('-Done=')) {
      const val = arg.split('=')[1] || '';
      done.push(...val.split(',').map(s => s.trim().toUpperCase()).filter(Boolean));
    } else if (arg === '--undo' || arg === '-Undo' || arg === '-u') {
      const val = args[++i] || '';
      undo.push(...val.split(',').map(s => s.trim().toUpperCase()).filter(Boolean));
    } else if (arg.startsWith('--undo=') || arg.startsWith('-Undo=')) {
      const val = arg.split('=')[1] || '';
      undo.push(...val.split(',').map(s => s.trim().toUpperCase()).filter(Boolean));
    } else if (arg === '--no-html' || arg === '-NoHtml') {
      noHtml = true;
    }
  }

  return { done, undo, noHtml };
}

const { done, undo, noHtml } = parseArgs();

const taskRe = /^- \[( |x|X)\] `(P\d+-\d+)` \[([^\]]+)\] (.+)$/;
const phaseRe = /^## (P\d+)\. (.+)$/;

let content = fs.readFileSync(mdPath, 'utf8');
let lines = content.split(/\r?\n/);

// 1. 체크 / 해제
const found = new Set();
for (let i = 0; i < lines.length; i++) {
  const m = lines[i].match(taskRe);
  if (!m) continue;
  const id = m[2];
  if (done.includes(id)) {
    lines[i] = lines[i].replace(/^- \[ \]/, '- [x]');
    found.add(id);
  }
  if (undo.includes(id)) {
    lines[i] = lines[i].replace(/^- \[(x|X)\]/, '- [ ]');
    found.add(id);
  }
}

for (const id of [...done, ...undo]) {
  if (!found.has(id)) {
    console.warn(`경고: 작업 ID를 찾을 수 없습니다: ${id}`);
  }
}

// 2. 파싱
const phases = [];
let cur = null;

for (const line of lines) {
  const pm = line.match(phaseRe);
  if (pm) {
    cur = {
      id: pm[1],
      title: pm[2].trim(),
      goal: '',
      period: '',
      exit: '',
      tasks: [],
    };
    phases.push(cur);
    continue;
  }
  if (line.startsWith('## ')) {
    cur = null;
    continue;
  }
  if (!cur) continue;

  const goalMatch = line.match(/^> 목표: (.+)$/);
  if (goalMatch) { cur.goal = goalMatch[1].trim(); continue; }

  const periodMatch = line.match(/^> 기간: (.+)$/);
  if (periodMatch) { cur.period = periodMatch[1].trim(); continue; }

  const exitMatch = line.match(/^\*\*완료 기준[^*]*\*\*:?\s*(.+)$/);
  if (exitMatch) { cur.exit = exitMatch[1].trim(); continue; }

  const tm = line.match(taskRe);
  if (tm) {
    cur.tasks.push({
      done: tm[1] !== ' ',
      id: tm[2],
      tag: tm[3],
      text: tm[4].trim(),
    });
  }
}

if (phases.length === 0) {
  console.error('ROADMAP.md 에서 "## P0. ..." 형식의 단계를 찾지 못했습니다.');
  process.exit(1);
}

function getBar(d, t, w = 20) {
  if (t <= 0) return '░'.repeat(w);
  const f = Math.round((w * d) / t);
  return '█'.repeat(f) + '░'.repeat(Math.max(0, w - f));
}

function getStatus(p) {
  const d = p.tasks.filter(t => t.done).length;
  const t = p.tasks.length;
  if (t > 0 && d === t) return '완료';
  if (d > 0) return '진행 중';
  return '대기';
}

function stripMd(s) {
  return s.replace(/`/g, '').replace(/\*\*/g, '');
}

const allTasks = phases.flatMap(p => p.tasks);
const total = allTasks.length;
const doneCount = allTasks.filter(t => t.done).length;
const pct = total > 0 ? Math.floor((100 * doneCount) / total) : 0;
const current = phases.find(p => p.tasks.some(t => !t.done));
const nextTasks = current ? current.tasks.filter(t => !t.done).slice(0, 5) : [];

const tagMap = new Map();
for (const t of allTasks) {
  if (!tagMap.has(t.tag)) tagMap.set(t.tag, { done: 0, total: 0 });
  const entry = tagMap.get(t.tag);
  entry.total++;
  if (t.done) entry.done++;
}
const tagStats = Array.from(tagMap.entries()).sort((a, b) => a[0].localeCompare(b[0]));

const now = new Date();
const pad = n => String(n).padStart(2, '0');
const nowStr = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())} ${pad(now.getHours())}:${pad(now.getMinutes())}`;

// 3. ROADMAP.md 진행 현황 블록 갱신
const block = [];
block.push('<!-- PROGRESS:START -->');
block.push(`> 자동 생성 영역 - \`tool/roadmap.ps1\` 로 갱신됩니다. 마지막 갱신: ${nowStr}`);
block.push('');
block.push(`**전체 진행률 ${pct}% (${doneCount} / ${total})** \`${getBar(doneCount, total, 30)}\``);
block.push('');
block.push('| 단계 | 진행 | 완료 | 상태 |');
block.push('|---|---|---|---|');
for (const p of phases) {
  const d = p.tasks.filter(t => t.done).length;
  const t = p.tasks.length;
  let title = `${p.id}. ${p.title}`;
  if (current && p.id === current.id) title = `**${title}**`;
  block.push(`| ${title} | \`${getBar(d, t, 15)}\` | ${d} / ${t} | ${getStatus(p)} |`);
}
block.push('');
const tagLine = tagStats.map(([name, stat]) => `${name} ${stat.done}/${stat.total}`).join(' · ');
block.push(`**유형별**: ${tagLine}`);
block.push('');
if (current) {
  block.push(`**현재 단계: ${current.id}. ${current.title} - 다음 할 일**`);
  let n = 1;
  for (const t of nextTasks) {
    block.push(`${n}. \`${t.id}\` [${t.tag}] ${t.text}`);
    n++;
  }
} else {
  block.push('**모든 단계를 완료했습니다!**');
}
block.push('<!-- PROGRESS:END -->');

const startIdx = lines.indexOf('<!-- PROGRESS:START -->');
const endIdx = lines.indexOf('<!-- PROGRESS:END -->');
if (startIdx >= 0 && endIdx >= startIdx) {
  lines.splice(startIdx, endIdx - startIdx + 1, ...block);
  fs.writeFileSync(mdPath, lines.join('\n') + '\n', 'utf8');
}

// 4. HTML 대시보드 갱신
if (!noHtml) {
  function esc(s) {
    return stripMd(s)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  const colors = ['#F07A6E', '#7A9BFF', '#B184F0', '#F0954A', '#3CC9A5', '#9BA0C4', '#FFC94D'];
  const tagColors = { '개발': '#7A9BFF', '외부': '#F0954A', '법무': '#F07A6E', '운영': '#3CC9A5', '결정': '#B184F0' };

  let html = `<!DOCTYPE html>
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
<div class="sub">배틀그라운드 우선 · 모바일 중심 · 1인 개발 · 마지막 갱신 ${nowStr}</div>
<div class='card'><div style='display:flex;margin-bottom:8px'><b>전체 진행률 ${pct}% (${doneCount} / ${total})</b></div><div class='bar'><i style='width:${pct}%'></i></div>
<div class='seg'>`;

  for (let i = 0; i < phases.length; i++) {
    const p = phases[i];
    const c = colors[i % colors.length];
    const d = p.tasks.filter(t => t.done).length;
    const t = Math.max(1, p.tasks.length);
    const rest = 100 - Math.round((100 * d) / t);
    html += `<div style='background:${c}' title='${esc(p.title)}'><b style='width:${rest}%'></b><span>${p.id}</span></div>`;
  }
  html += `</div><div class='meta'>${tagStats.map(([n, s]) => `${esc(n)} ${s.done}/${s.total}`).join(' · ')}</div></div>`;

  if (current) {
    html += `<div class='card' style='border-left:4px solid #FFC94D'><b>다음 할 일</b> <span class='meta'>${esc(current.id + '. ' + current.title)}</span><ol class='next'>`;
    for (const t of nextTasks) {
      html += `<li><span class='id'>${t.id}</span> ${esc(t.text)}</li>`;
    }
    html += `</ol></div>`;
  }

  for (let i = 0; i < phases.length; i++) {
    const p = phases[i];
    const c = colors[i % colors.length];
    const d = p.tasks.filter(t => t.done).length;
    const t = p.tasks.length;
    const isCur = current && p.id === current.id;
    const open = isCur ? ' open' : '';
    const curBadge = isCur ? "<span class='cur'>진행 중</span>" : '';

    html += `<details${open} style='border-left-color:${c}'><summary><div><div class='t'>${p.id}. ${esc(p.title)} ${curBadge}</div>`;
    html += `<div class='meta'>${esc(p.period)}${p.goal ? ' · ' + esc(p.goal) : ''}</div></div><span class='p' style='color:${c}'>${d} / ${t}</span></summary><div class='body'>`;

    for (const tk of p.tasks) {
      const cls = tk.done ? 'task done' : 'task';
      const mark = tk.done ? '&#10003;' : '';
      const tc = tagColors[tk.tag] || '#9BA0C4';
      html += `<div class='${cls}'><div class='chk'>${mark}</div><span class='id'>${tk.id}</span><span class='tag' style='color:${tc};background:${tc}26'>${esc(tk.tag)}</span><span class='txt'>${esc(tk.text)}</span></div>`;
    }
    if (p.exit) {
      html += `<div class='exit'><b>완료 기준</b>${esc(p.exit)}</div>`;
    }
    html += `</div></details>`;
  }

  html += `<div class='foot'>체크는 ROADMAP.md 에서 하거나 <code>node tool/roadmap.mjs --done P0-03</code> 실행 후 이 페이지를 새로고침하세요.</div></div></body></html>`;

  fs.writeFileSync(htmlPath, html, 'utf8');
}

// 5. 콘솔 출력
console.log(`전체 진행률 ${pct}% (${doneCount}/${total})`);
for (const p of phases) {
  const d = p.tasks.filter(t => t.done).length;
  console.log(`  ${p.id.padEnd(4)} ${getBar(d, p.tasks.length, 15)} ${String(d).padStart(2)}/${String(p.tasks.length).padEnd(2)} ${p.title}`);
}
if (current) {
  console.log(`다음 할 일 (${current.id}):`);
  for (const t of nextTasks) {
    console.log(`  - ${t.id} [${t.tag}] ${stripMd(t.text)}`);
  }
}
