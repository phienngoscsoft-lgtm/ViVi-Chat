// Load test feature 016 — mô phỏng người dùng online gửi tin + file đồng thời.
// Chạy bằng k6 (https://k6.io). Đo độ trễ + tỉ lệ lỗi PHÍA CLIENT; đồng thời
// PHẢI chạy monitor-vps.sh trên VPS để xem RAM/CPU phía server (với máy 2GB,
// điểm gãy là RAM — k6 không thấy được, chỉ monitor server mới thấy).
//
// ── BA CHẾ ĐỘ (chọn qua biến MODE) ────────────────────────────────────────────
//   MODE=steady  (mặc định) — constant-vus: N người online ổn định, có "think
//                time". Trả lời "ở mức N người, trải nghiệm thế nào".
//   MODE=stress  — ramping-arrival-rate: ÉP server nhận X request/giây tăng dần,
//                BẤT KỂ nó có kịp hay không. Đây là cách tìm NGƯỠNG GÃY THẬT: mô
//                hình steady là "closed-loop" (VU chờ phản hồi mới bắn tiếp) nên
//                khi server chậm, tải tự giảm → GIẤU điểm bão hoà. Arrival-rate
//                (open-loop) không bị vậy: độ trễ/lỗi bộc lộ trung thực.
//   MODE=heavy   — vài VU gửi FILE NẶNG (mặc định 50MB) để đo Disk I/O + băng
//                thông thật (steady/stress cố tình dùng file 100KB, KHÔNG đo I/O).
//
// ── Tham số qua biến môi trường (__ENV) ───────────────────────────────────────
//   BASE_URL      URL công khai backend           (mặc định http://localhost:8080)
//   ADMIN_SECRET  X-Admin-Secret tạo user test    (khớp APP_AUTH_REGISTRATION_SECRET)
//   USERS         số user test tạo ở setup         (mặc định 40) — nên chẵn (ghép cặp DM)
//   THINK         thời gian "nghĩ" giữa 2 hành động, giây (mặc định 2)
//   DURATION      thời lượng giữ tải (steady/heavy) (mặc định 3m; heavy: 1m)
//   [steady] VUS          số luồng đồng thời       (mặc định = USERS)
//   [stress] START_RATE   req/s lúc bắt đầu        (mặc định 10)
//   [stress] PEAK_RATE    req/s đỉnh (ramp tới đây)(mặc định 100)
//   [stress] RAMP         thời gian tăng tải       (mặc định 2m)
//   [stress] MAX_VUS      trần luồng khi server chậm (mặc định 200)
//   [heavy]  FILE_MB      kích thước file nặng, MB (mặc định 50; trần server 200)
//   [heavy]  HEAVY_VUS    số VU gửi file nặng      (mặc định 4)
//
// ── Ví dụ ─────────────────────────────────────────────────────────────────────
//   # 50 người online 3 phút:
//   k6 run -e BASE_URL=https://... -e ADMIN_SECRET=... -e USERS=50 load-test.js
//   # Tìm ngưỡng gãy (ép rate 10→150/s):
//   k6 run -e MODE=stress -e PEAK_RATE=150 -e BASE_URL=... -e ADMIN_SECRET=... load-test.js
//   # Đo file nặng 50MB, 4 luồng, 1 phút:
//   k6 run -e MODE=heavy -e FILE_MB=50 -e USERS=8 -e BASE_URL=... -e ADMIN_SECRET=... load-test.js

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter, Trend } from 'k6/metrics';
import { randomIntBetween } from 'https://jslib.k6.io/k6-utils/1.4.0/index.js';

const MODE = __ENV.MODE || 'steady'; // steady | stress | heavy
const BASE = __ENV.BASE_URL || 'http://localhost:8080';
const ADMIN_SECRET = __ENV.ADMIN_SECRET || 'dev-only-registration-secret';
const USERS = parseInt(__ENV.USERS || '40', 10);
const THINK = parseInt(__ENV.THINK || '2', 10);
const DURATION = __ENV.DURATION || (MODE === 'heavy' ? '1m' : '3m');

// steady
const VUS = parseInt(__ENV.VUS || String(USERS), 10);
// stress (arrival-rate)
const START_RATE = parseInt(__ENV.START_RATE || '10', 10);
const PEAK_RATE = parseInt(__ENV.PEAK_RATE || '100', 10);
const RAMP = __ENV.RAMP || '2m';
const MAX_VUS = parseInt(__ENV.MAX_VUS || '200', 10);
// heavy
const HEAVY_MB = parseInt(__ENV.FILE_MB || '50', 10);
const HEAVY_VUS = parseInt(__ENV.HEAVY_VUS || '4', 10);

// File nhẹ ~100KB text/plain: Tika detect đúng text/plain (∈ allowlist) nên
// verifyAndAttach qua được. Nhỏ để KHÔNG làm đầy đĩa VPS trong lúc test.
const LIGHT_BODY = 'x'.repeat(100 * 1024);
// File nặng: CŨNG là text/plain (không dùng application/pdf vì Tika sẽ soi nội
// dung thật → 'xxx...' bị nhận là text/plain → INVALID_MIME). text/plain thuộc
// nhóm "file" nên trần là APP_STORAGE_MAX_FILE_MB (mặc định 200MB). Chỉ dựng chuỗi
// lớn này khi thật sự chạy heavy (tránh ngốn RAM k6 vô ích ở steady/stress).
const HEAVY_BODY = MODE === 'heavy' ? 'x'.repeat(HEAVY_MB * 1024 * 1024) : '';

const sendText = new Counter('biz_send_text');
const sendFile = new Counter('biz_send_file');
const loadHist = new Counter('biz_load_history');
const refreshUrl = new Counter('biz_refresh_url');
const fileFlow = new Trend('biz_file_flow_ms', true); // presign+PUT+send

// Chỉ định nghĩa đúng scenario ứng với MODE đang chạy (mỗi scenario trỏ tới một
// hàm exec riêng). Nhờ vậy chạy không cần MODE vẫn ra "steady" như bản cũ.
const SCENARIOS = {
  steady: {
    executor: 'constant-vus',
    vus: VUS,
    duration: DURATION,
    exec: 'steadyFlow',
  },
  stress: {
    executor: 'ramping-arrival-rate',
    startRate: START_RATE,
    timeUnit: '1s',
    preAllocatedVUs: Math.min(MAX_VUS, Math.max(START_RATE, 20)),
    maxVUs: MAX_VUS,
    stages: [
      { target: START_RATE, duration: '30s' }, // khởi động nhẹ
      { target: PEAK_RATE, duration: RAMP }, // tăng dần tới đỉnh — quan sát khi nào gãy
      { target: PEAK_RATE, duration: '1m' }, // giữ đỉnh
    ],
    exec: 'stressFlow',
  },
  heavy: {
    executor: 'constant-vus',
    vus: HEAVY_VUS,
    duration: DURATION,
    exec: 'heavyFlow',
  },
};

export const options = {
  scenarios: { [MODE]: SCENARIOS[MODE] },
  thresholds: {
    // Ngưỡng "đạt" cho steady. Ở stress ta CHỦ ĐÍCH đẩy tới khi vỡ nên các ngưỡng
    // này sẽ đỏ — đó là tín hiệu tìm được điểm gãy, không phải test hỏng.
    http_req_duration: ['p(95)<1500'],
    http_req_failed: ['rate<0.02'],
  },
};

// setup() chạy 1 lần: tạo-hoặc-đăng-nhập N user, ghép cặp DM, trả token.
export function setup() {
  const users = [];
  for (let i = 0; i < USERS; i++) {
    const username = `loadtest_u${i}`;
    const password = 'loadtest-pw-123';
    // Thử đăng nhập trước (user đã tồn tại từ lần chạy trước).
    let res = http.post(`${BASE}/api/auth/login`, JSON.stringify({ username, password }),
      { headers: { 'Content-Type': 'application/json' } });
    if (res.status !== 200) {
      // Chưa có → đăng ký (cần X-Admin-Secret vì prod tắt tự đăng ký).
      res = http.post(`${BASE}/api/auth/register`,
        JSON.stringify({ username, password, displayName: `LoadTest ${i}` }),
        { headers: { 'Content-Type': 'application/json', 'X-Admin-Secret': ADMIN_SECRET } });
    }
    const body = res.json();
    if (!body || !body.token) {
      throw new Error(`Không tạo được user ${username} (HTTP ${res.status}). ` +
        `Kiểm tra ADMIN_SECRET + APP_RATELIMIT_ENABLED=false khi chạy backend test.`);
    }
    users.push({ token: body.token, userId: body.user.id });
  }
  // Ghép cặp: user i ↔ user i^1 (0-1, 2-3, …).
  const paired = users.map((u, i) => ({
    ...u,
    peerId: users[i ^ 1] ? users[i ^ 1].userId : users[(i + 1) % USERS].userId,
  }));
  return { users: paired };
}

// ── steady: N người online ổn định, có think time ────────────────────────────
export function steadyFlow(data) {
  const me = pickUser(data);
  const headers = authHeaders(me);

  // Mô phỏng "online": mỗi VU xin centrifugo token 1 lần đầu (bắt tay realtime).
  if (__ITER === 0) {
    http.get(`${BASE}/api/centrifugo/token`, { headers });
  }

  mixedAction(me, headers);

  // "Think time" — người thật không bắn liên tục. Đây là điều khiến "N VU"
  // ≈ "N người online" thật (không phải N bot spam).
  sleep(randomIntBetween(THINK, THINK * 2));
}

// ── stress: open-loop, KHÔNG think time — rate do executor điều phối ──────────
// Mỗi iteration là một "đơn vị tải" server buộc phải nhận theo nhịp arrival-rate,
// dù đang chậm. Không sleep, không chờ — đó là điểm khác cốt lõi so với steady.
export function stressFlow(data) {
  const me = pickUser(data);
  mixedAction(me, authHeaders(me));
}

// ── heavy: đo Disk I/O + băng thông thật với file nặng ────────────────────────
export function heavyFlow(data) {
  const me = pickUser(data);
  const headers = authHeaders(me);
  doSendFile(me, headers, HEAVY_BODY, 'loadtest-heavy.txt');
  // Nhịp nhẹ giữa các lần upload nặng — tránh làm đầy đĩa quá nhanh trong test.
  sleep(THINK);
}

// Phân bổ hành động giống người dùng thật: chủ yếu gửi text + xem lịch sử,
// thỉnh thoảng gửi file (nhẹ), hiếm khi refresh link.
function mixedAction(me, headers) {
  const roll = Math.random();
  if (roll < 0.70) {
    doSendText(me, headers);
  } else if (roll < 0.85) {
    doLoadHistory(me, headers);
  } else if (roll < 0.95) {
    doSendFile(me, headers, LIGHT_BODY, 'loadtest.txt');
  } else {
    doRefreshUrl(me, headers);
  }
}

function pickUser(data) {
  return data.users[(__VU - 1) % data.users.length];
}

function authHeaders(me) {
  return { 'Content-Type': 'application/json', 'Authorization': `Bearer ${me.token}` };
}

function doSendText(me, headers) {
  const res = http.post(`${BASE}/api/chat/dm/${me.peerId}/messages`,
    JSON.stringify({ text: `loadtest ${Date.now()}`, clientMessageId: `cm-${__VU}-${__ITER}` }),
    { headers });
  check(res, { 'send text 200': (r) => r.status === 200 });
  sendText.add(1);
}

function doLoadHistory(me, headers) {
  const res = http.get(`${BASE}/api/chat/dm/${me.peerId}/messages`, { headers });
  check(res, { 'history 200': (r) => r.status === 200 });
  loadHist.add(1);
}

// Luồng gửi file đầy đủ: presign → PUT thẳng lên storage → gửi tin với attachmentId.
// Đây là đường TỐN TÀI NGUYÊN NHẤT (verifyAndAttach chạm MinIO trong transaction).
// body/name truyền vào để dùng chung cho cả file nhẹ (steady) lẫn nặng (heavy).
function doSendFile(me, headers, body, name) {
  const t0 = Date.now();
  const presign = http.post(`${BASE}/api/attachments/presign`,
    JSON.stringify({ name, mime: 'text/plain', size: body.length }),
    { headers });
  if (presign.status !== 200) { check(presign, { 'presign 200': false }); return; }
  const att = presign.json().attachment;
  const uploadUrl = presign.json().uploadUrl;

  const put = http.put(uploadUrl, body, { headers: { 'Content-Type': 'text/plain' } });
  if (put.status < 200 || put.status >= 300) { check(put, { 'PUT storage 2xx': false }); return; }

  const send = http.post(`${BASE}/api/chat/dm/${me.peerId}/messages`,
    JSON.stringify({ attachment: { attachmentId: att.id } }), { headers });
  check(send, { 'send file 200': (r) => r.status === 200 });
  fileFlow.add(Date.now() - t0);
  sendFile.add(1);
}

function doRefreshUrl(me, headers) {
  // Lấy 1 attachment gần nhất trong lịch sử rồi refresh link (mô phỏng xem lại ảnh cũ).
  const hist = http.get(`${BASE}/api/chat/dm/${me.peerId}/messages`, { headers });
  if (hist.status !== 200) return;
  const items = (hist.json().items || []).filter((m) => m.attachment && m.attachment.id);
  if (items.length === 0) return;
  const id = items[0].attachment.id;
  const res = http.get(`${BASE}/api/attachments/${id}/url`, { headers });
  check(res, { 'refresh url 200': (r) => r.status === 200 });
  refreshUrl.add(1);
}

// teardown() chạy 1 lần ở cuối. Backend KHÔNG có API xoá cứng user theo username
// (chỉ có soft-deactivate, gọi vào sẽ làm hỏng lần chạy sau vì đổi mật khẩu), nên
// ta KHÔNG tự xoá ở đây — chỉ in đúng lệnh dọn DB + file để không quên. k6 không
// nối thẳng Postgres/MinIO được, việc dọn thật phải chạy trên VPS.
export function teardown() {
  console.log('\n──────────────────────────────────────────────────────────────');
  console.log('DỌN DẸP SAU TEST — dữ liệu test (user/tin/file) vẫn còn trong prod.');
  console.log('Chạy trên VPS để xoá (nạp POSTGRES_* từ .env trước):');
  console.log('');
  console.log('  cd ~/app-chat && set -a; . ./.env; set +a');
  console.log('  docker exec -i app_chat_postgres_prod \\');
  console.log('    psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" <<\'SQL\'');
  console.log('    DELETE FROM messages    WHERE sender_id   IN (SELECT id FROM users WHERE username LIKE \'loadtest_u%\');');
  console.log('    DELETE FROM attachments WHERE uploader_id IN (SELECT id FROM users WHERE username LIKE \'loadtest_u%\');');
  console.log('    DELETE FROM users       WHERE username LIKE \'loadtest_u%\';');
  console.log('  SQL');
  console.log('');
  if (MODE === 'heavy') {
    console.log('  # File NẶNG đã gắn vào tin KHÔNG bị GC tự dọn — xoá object trên MinIO:');
    console.log('  docker run --rm --network app-chat_default --entrypoint sh minio/mc -c \\');
    console.log('    "mc alias set local http://minio:9000 $MINIO_ROOT_USER $MINIO_ROOT_PASSWORD && \\');
    console.log('     mc rm --recursive --force local/chat-attachments"   # ⚠ xoá TOÀN BỘ attachment — chỉ dùng trên box test');
  } else {
    console.log('  # File nhẹ mồ côi sẽ được AttachmentGcJob tự dọn (hoặc xoá tay qua mc).');
  }
  console.log('──────────────────────────────────────────────────────────────\n');
}
