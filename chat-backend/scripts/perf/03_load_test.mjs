#!/usr/bin/env node
// ============================================================================
// Tầng 3 — Load test đường ĐỌC LỊCH SỬ DM ở tải đồng thời, trên hội thoại
// 400k tin (c_perf_dm_load). Mục tiêu: quan sát HikariCP pool = 10 trở thành
// nút thắt khi tăng số client đồng thời (query đơn 1ms KHÔNG đồng nghĩa 200
// client đồng thời vẫn nhanh).
//
// Kịch bản mỗi vòng (mô phỏng user mở hội thoại rồi cuộn lên):
//   GET /api/chat/dm/{peer}/messages?limit=50            (trang đầu)
//   GET .../messages?limit=50&before=<nextBefore>        (cuộn lên trang 2)
//   GET .../messages?limit=50&before=<nextBefore>        (cuộn lên trang 3)
//
// Auth: tự ký JWT HS256 bằng app.jwt.secret (AuthFilter chỉ cần subject=userId).
// Secret KHÔNG bao giờ in ra — script tự dò trong các nguồn cấu hình và xác
// minh bằng cách gọi /api/me.
//
// Chạy:  node chat-backend/scripts/perf/03_load_test.mjs
// ============================================================================

import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const BASE_HOST = 'localhost';
const BASE_PORT = 8080;
const VIEWER_ID = 'u_perfloadA';
const VIEWER_NAME = 'perfload_alice';
const PEER_ID = 'u_perfloadB';
const PAGE_LIMIT = 50;

// Các mức concurrency và thời lượng mỗi mức (giây)
const STAGES = [
  { vus: 1, sec: 5, label: 'baseline (1)' },
  { vus: 10, sec: 10, label: '10 VU' },
  { vus: 50, sec: 10, label: '50 VU' },
  { vus: 100, sec: 10, label: '100 VU' },
  { vus: 200, sec: 10, label: '200 VU' },
];

const agent = new http.Agent({ keepAlive: true, maxSockets: 512 });

const REPO_ROOT = path.resolve(process.cwd());
const b64url = (buf) => Buffer.from(buf).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

function signJwt(secret, sub, username) {
  const header = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const now = Math.floor(Date.now() / 1000);
  const payload = b64url(JSON.stringify({ sub, u: username, iat: now, exp: now + 3600 }));
  const data = `${header}.${payload}`;
  const sig = b64url(crypto.createHmac('sha256', secret).update(data).digest());
  return `${data}.${sig}`;
}

// Thu thập các secret ứng viên (không in giá trị)
function candidateSecrets() {
  const set = new Set();
  if (process.env.APP_JWT_SECRET) set.add(process.env.APP_JWT_SECRET);
  const tryFile = (p, re) => {
    try {
      const txt = fs.readFileSync(p, 'utf8');
      const m = txt.match(re);
      if (m && m[1]) set.add(m[1].trim().replace(/^["']|["']$/g, ''));
    } catch { /* bỏ qua nếu file không tồn tại */ }
  };
  tryFile(path.join(REPO_ROOT, '.env'), /APP_JWT_SECRET\s*=\s*(.+)/);
  // application.yml dạng: secret: ${APP_JWT_SECRET:the-default}
  const yml = path.join(REPO_ROOT, 'chat-backend/src/main/resources/application.yml');
  try {
    const txt = fs.readFileSync(yml, 'utf8');
    for (const m of txt.matchAll(/\$\{APP_JWT_SECRET:([^}]+)\}/g)) set.add(m[1].trim());
    // hoặc dạng gán trực tiếp secret: value
    const jwtBlock = txt.match(/jwt:\s*[\s\S]{0,200}?secret:\s*([^\n#]+)/);
    if (jwtBlock) set.add(jwtBlock[1].trim().replace(/^["']|["']$/g, ''));
  } catch { /* skip */ }
  return [...set].filter(Boolean);
}

function request(pathname, token) {
  return new Promise((resolve) => {
    const started = process.hrtime.bigint();
    const req = http.request(
      { host: BASE_HOST, port: BASE_PORT, path: pathname, method: 'GET', agent,
        headers: { Authorization: `Bearer ${token}` } },
      (res) => {
        let body = '';
        res.on('data', (c) => (body += c));
        res.on('end', () => {
          const ms = Number(process.hrtime.bigint() - started) / 1e6;
          resolve({ status: res.statusCode, ms, body });
        });
      }
    );
    req.on('error', () => resolve({ status: 0, ms: Number(process.hrtime.bigint() - started) / 1e6, body: '' }));
    req.end();
  });
}

async function verifyToken(secret) {
  const token = signJwt(secret, VIEWER_ID, VIEWER_NAME);
  const r = await request('/api/me', token);
  return r.status === 200 ? token : null;
}

function pct(sorted, p) {
  if (sorted.length === 0) return 0;
  const idx = Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length));
  return sorted[idx];
}

async function scenario(token, stat) {
  // Trang đầu
  let r = await request(`/api/chat/dm/${PEER_ID}/messages?limit=${PAGE_LIMIT}`, token);
  record(stat, r);
  let nextBefore = extractNextBefore(r);
  // Cuộn lên 2 trang
  for (let i = 0; i < 2 && nextBefore; i++) {
    r = await request(`/api/chat/dm/${PEER_ID}/messages?limit=${PAGE_LIMIT}&before=${encodeURIComponent(nextBefore)}`, token);
    record(stat, r);
    nextBefore = extractNextBefore(r);
  }
}

function extractNextBefore(r) {
  if (r.status !== 200) return null;
  try { return JSON.parse(r.body).nextBefore || null; } catch { return null; }
}

function record(stat, r) {
  stat.lat.push(r.ms);
  stat.total++;
  if (r.status === 200) stat.ok++;
  else { stat.err++; stat.codes[r.status] = (stat.codes[r.status] || 0) + 1; }
}

async function runStage(token, stage) {
  const stat = { lat: [], total: 0, ok: 0, err: 0, codes: {} };
  const deadline = Date.now() + stage.sec * 1000;
  const worker = async () => { while (Date.now() < deadline) await scenario(token, stat); };
  const t0 = Date.now();
  await Promise.all(Array.from({ length: stage.vus }, worker));
  const elapsed = (Date.now() - t0) / 1000;
  const sorted = stat.lat.slice().sort((a, b) => a - b);
  return {
    label: stage.label, vus: stage.vus,
    reqs: stat.total, rps: (stat.total / elapsed).toFixed(0),
    ok: stat.ok, err: stat.err, codes: stat.codes,
    p50: pct(sorted, 50).toFixed(1), p95: pct(sorted, 95).toFixed(1),
    p99: pct(sorted, 99).toFixed(1), max: (sorted[sorted.length - 1] || 0).toFixed(1),
  };
}

(async () => {
  process.chdir(REPO_ROOT);
  const cands = candidateSecrets();
  let token = null;
  for (const s of cands) { token = await verifyToken(s); if (token) break; }
  if (!token) {
    console.error(`✗ Không dò được app.jwt.secret hợp lệ (đã thử ${cands.length} ứng viên).`);
    console.error('  Kiểm tra backend đang chạy ở :8080 và secret nằm ở .env / application.yml.');
    process.exit(1);
  }
  console.log('✓ JWT hợp lệ, /api/me trả 200. Bắt đầu load test đường đọc lịch sử DM (400k tin).\n');
  console.log('Stage         VU   Reqs   RPS   p50(ms)  p95(ms)  p99(ms)  max(ms)  errors');
  console.log('─'.repeat(82));
  for (const stage of STAGES) {
    const r = await runStage(token, stage);
    const errStr = r.err ? `${r.err} ${JSON.stringify(r.codes)}` : '0';
    console.log(
      `${r.label.padEnd(13)} ${String(r.vus).padStart(3)} ${String(r.reqs).padStart(6)} ` +
      `${String(r.rps).padStart(5)} ${r.p50.padStart(8)} ${r.p95.padStart(8)} ` +
      `${r.p99.padStart(8)} ${r.max.padStart(8)}  ${errStr}`
    );
  }
  console.log('\nGhi chú: query đơn ~1ms (tầng 2). Nếu p95/p99 tăng mạnh khi VU vượt ~10,');
  console.log('nút thắt là HikariCP maximum-pool-size=10 (request xếp hàng chờ connection).');
  agent.destroy();
})();
