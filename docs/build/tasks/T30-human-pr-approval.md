# T30: Người duyệt PR, bật bằng cấu hình

**Ưu tiên:** P2 · **Phụ thuộc:** T25 · **Đọc:** contract 03 (O15), contract 07 (bước merge 6)

## Mục tiêu
Tổ chức bắt buộc người thứ hai duyệt code có thể bật thêm một chốt, không đổi luồng mặc định.

## File
- Sửa: `src/pdlc/orchestrator/steps/merge.py`, `src/pdlc/api/run_routes.py`, `templates/run.html`
- Tạo: `tests/orchestrator/test_pr_approval.py`

## Yêu cầu
1. Bật cờ: sau khi mở PR, task `merge` kết thúc với `result.outcome = "awaiting_pr_approval"`. Run ở `merging`, `needs_owner = true`. Run rời `merge_queue` để không chặn run khác.
2. O15 ghi `pr_approved_at`, event `pr_approved`, thêm lại vào `merge_queue`, tạo task `merge` mới.
3. O15 duyệt mọi PR của run trong một lần, lưu `commit_set` vào `pr_approved_set`.
4. `commit_set` đổi sau khi duyệt (do gộp `main` mới, dù sạch): phải duyệt lại. Squash merge một repo không làm đổi `commit_set`, nên không hỏi lại giữa chừng.

## AC
- **AC1.** Cờ tắt: luồng giống hệt T25, O15 trả 409 `pr_approval_disabled`. → `test_disabled_by_default`
- **AC2.** Cờ bật: không merge trước khi duyệt, duyệt xong thì merge. → `test_waits_for_approval`
- **AC3.** Duyệt với `commit_set` cũ: 409 `stale_commit_set`. → `test_stale_approval`
- **AC4.** Commit đổi sau khi duyệt: chờ duyệt lại. → `test_new_commit_needs_new_approval`
- **AC5.** Run đang chờ không chặn run khác merge. → `test_waiting_run_does_not_block_queue`

## Kiểm tra
`uv run pytest tests/orchestrator tests/api -q`

## Không làm
Không thêm tài khoản cho người duyệt thứ hai. Bản này chỉ có một owner, nên cờ này chưa thay được việc phân tách trách nhiệm thật sự.
