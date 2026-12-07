# Quickstart — Bình chọn & Hỏi–Đáp trong cuộc gọi (022)

Cách chạy và smoke-test feature sau khi implement. Yêu cầu: đã dựng môi trường dev theo `docs-app-chat/setup.md` (backend :8080, Centrifugo :8000, Postgres) và feature call 017/021 hoạt động.

## Chạy

```bash
make up          # centrifugo + redis + postgres
make backend     # Spring Boot :8080 (Flyway tự chạy V44)
make frontend    # flutter run
```

Kiểm Flyway đã áp `V44__call_poll_qa.sql`:
```bash
docker compose -f docker-compose.dev.yml exec postgres \
  psql -U app -d appchat -c "\dt call_poll*"   # thấy call_polls, call_poll_options, call_poll_votes
```

## Test tự động

```bash
make backend-test    # gồm CallPollControllerIT, CallQuestionControllerIT (Testcontainers)
make frontend-test   # widget test poll_sheet/qa_sheet + repository test
```

## Smoke thủ công (2 thiết bị)

Chuẩn bị: A khởi tạo cuộc gọi (A = host), B tham gia; hoặc A mời khách C (kiểm SC-004).

**Poll**
1. A mở menu "…" → Tạo bình chọn: câu hỏi + 3 phương án, kiểu single → gửi.
2. B (và C) thấy poll hiện trong ≤2s (SC-001). B bỏ phiếu.
3. A và C thấy số phiếu cập nhật ≤2s (SC-002).
4. B bấm bỏ phiếu lại → bị chặn (khoá sau submit).
5. A đóng poll → mọi người thấy kết quả cuối, không vote thêm được.
6. B rời rồi vào lại → thấy đúng poll/kết quả (FR-015/016).
7. A cúp máy (call ended) khi còn poll mở khác → poll tự đóng (R4).

**Q&A**
1. B gửi câu hỏi text → A và C thấy trong danh sách ≤2s.
2. C upvote câu hỏi của B → số upvote tăng cho mọi người; C upvote lại → không tăng thêm (idempotent).
3. A đánh dấu đã trả lời → trạng thái đổi cho mọi người.
4. B thử gửi câu rỗng → bị từ chối.

**Phân quyền**
- B (không phải host) thử gọi API tạo/đóng poll hoặc answer → 403.

## Điểm kiểm nhanh qua curl (host token)

```bash
CALL=call_xxx; TOKEN=eyJ...
# tạo poll
curl -s -X POST localhost:8080/api/calls/$CALL/polls -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"question":"Khung giờ?","type":"single","options":["9h","14h"]}'
# danh sách câu hỏi
curl -s localhost:8080/api/calls/$CALL/questions -H "Authorization: Bearer $TOKEN"
```

## Definition of Done (đối chiếu constitution)
- [ ] `make backend-test` + `make frontend-test` xanh.
- [ ] Mỗi endpoint có IT happy + 1 error path, `@DisplayName` tiếng Việt, trace `// FR-xxx`.
- [ ] `dart format .` sạch; không log nội dung câu hỏi/phiếu.
- [ ] Cập nhật `docs-app-chat/api.md` (nhóm endpoint call poll/qa) + `roadmap.md`.
- [ ] Smoke 2 thiết bị (gồm 1 khách mời) đạt các SC.
