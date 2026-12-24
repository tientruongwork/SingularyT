# T14: Owner API

**Ưu tiên:** P0 · **Phụ thuộc:** T13, T17 · **Đọc:** contract 03 (Owner API)

## Mục tiêu
Owner tạo run, review, chạy tiếp và hủy qua API có đăng nhập.

## File
- Tạo: `src/pdlc/api/run_routes.py`, `src/pdlc/review.py`, `tests/api/test_owner_api.py`, `tests/api/test_review_api.py`
- Sửa: `src/pdlc/api/{app,auth}.py`, `src/pdlc/cli.py` (`serve` chạy cả hai app)

## Interface tạo ra
```python
def create_owner_app(cfg: Config) -> FastAPI
# review.py
def build_review(conn, store: ArtifactStore, run_id: str) -> ReviewView
def submit_review(conn, store: ArtifactStore, run_id: str, req: ReviewRequest) -> str     # trạng thái mới
```

## Yêu cầu
1. Cài O1 đến O12 đúng contract 03. O13, O14 làm ở T21. O15 làm ở T30.
2. `sources[].text` lấy từ bảng `rules` theo đúng version, không lấy từ file của agent.
3. `PDLC_OWNER_TOKEN` thiếu hoặc ngắn hơn 24 ký tự: server không khởi động.
4. `warnings` gồm: cảnh báo tỷ lệ ca ẩn, cảnh báo nạp tài liệu (trang PDF trống) của các WI được trích, và rule được trích có cờ `outdated` hoặc `ambiguous` mà spec không nhắc tới.
5. `base_shas` của run mới lấy từ `Repo.main_sha()` (T17) của mọi repo. Một repo không lấy được thì không tạo run, trả 503 `repo_unavailable` nêu tên repo.

## AC
- **AC1.** Mọi endpoint `/api/*` trừ `POST /api/session` trả 401 khi không có cookie. Test duyệt danh sách route của app, không viết tay. → `test_every_route_requires_session`
- **AC2.** Token của agent không dùng được ở Owner API, và cookie của owner không dùng được ở KB API. → `test_credentials_do_not_cross`
- **AC3.** Duyệt với hash cũ: 409 `stale_review`, không có gì đổi. → `test_stale_review`
- **AC4.** Từng quy tắc của O9 có test: `unanswered_flags`, `answer_changes_ac`, `notes_with_approval`, `nothing_to_change`. → `test_review_rules_*`
- **AC5.** Hai lần duyệt cùng lúc: một lần 200, một lần 409, chỉ một task `design` được tạo. → `test_double_submit`
- **AC6.** Chọn phương án khác đề xuất rồi gửi `changes_requested`: `process-analyst` nhận câu trả lời trong `feedback.flag_answers`. → `test_answer_reaches_analyst`
- **AC7.** Sau khi viết lại, AC không đổi có `change: unchanged`, AC sửa có `changed`, AC bị xóa nằm trong `removed`, câu trả lời cũ được điền sẵn. → `test_second_review_shows_changes`
- **AC8.** `need` toàn khoảng trắng hoặc ngắn hơn 20 ký tự: 422. Chưa có snapshot: 409 `no_ready_snapshot`. → `test_create_run_validation`
- **AC9.** Body không phải JSON: 415. Lỗi 422 của FastAPI trả theo dạng lỗi chung. → `test_error_shape`
- **AC10.** Chi phí, số vòng, `needs_owner` đúng với database. → `test_run_detail`
- **AC11.** Hủy run đã merge một phần mà không xác nhận: 409 `partially_merged` kèm `merge_progress`. Có xác nhận: `cancelled`. → `test_cancel_partially_merged`
- **AC12.** Không lấy được `main` của một repo: 503 `repo_unavailable` nêu tên repo, không có run nào được tạo. → `test_repo_unavailable`

## Kiểm tra
`uv run pytest tests/api -q`

## Không làm
Không thêm tài khoản hay phân quyền nhiều người.
