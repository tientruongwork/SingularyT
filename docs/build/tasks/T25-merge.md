# T25: Hàng đợi merge và tự merge

**Ưu tiên:** P0 · **Phụ thuộc:** T23, T24 · **Đọc:** contract 07 (mục "Bước merge"), contract 05

## Mục tiêu
Chỉ merge đúng commit đã được kiểm tra với `main` mới nhất và rule mới nhất.

## File
- Tạo: `src/pdlc/orchestrator/steps/merge.py`, `tests/orchestrator/test_merge.py`

## Yêu cầu
1. Làm đúng 9 bước trong contract 07, theo thứ tự.
2. `payload.resume = "merge"` sau khi rule đổi: nếu tự duyệt được, chạy lại `merge` mà không build lại.
3. Cờ `require_human_pr_approval` đọc từ config. Khi bật mà T30 chưa làm: dừng với thông báo "chưa hỗ trợ", không được merge.
4. Viết đủ cho nhiều repo ngay từ đầu. T31 thử kỹ phần merge dở.

## AC
- **AC1.** `main` không đổi: merge ngay, run `merged`, `run_prs` có `merged_sha`, `merge_queue` trống. → `test_merge_happy_path`
- **AC2.** `main` đổi, gộp sạch: chạy lại `check_code` và `check_ui`, **không** chạy lại `review_code`, rồi merge. → `test_main_moved_reverifies`
- **AC3.** `main` đổi, xung đột: `builder` của đúng repo đó nhận task `D-99` chỉ gồm file xung đột, sau đó chạy lại cả kiểm tra và review. → `test_conflict_goes_to_builder`
- **AC4.** Rule được trích đổi nghĩa làm AC đổi: về `awaiting_review`. → `test_rule_change_needs_review`
- **AC5.** Rule được trích có version mới nhưng AC và test case giữ nguyên: tự duyệt rồi merge, owner không bị gọi. → `test_rule_reworded_no_review`
- **AC6.** Rule không được trích thay đổi: merge bình thường. → `test_unrelated_rule_change_ignored`
- **AC7.** Crash ngay sau khi GitHub merge: lần chạy lại nhận ra PR đã `MERGED` và chỉ ghi nhận. → `test_crash_after_merge`
- **AC8.** Hai run cùng chờ: run thứ hai chỉ bắt đầu khi run thứ nhất đã merge hoặc rời hàng, và kiểm tra lại với `main` mới. → `test_queue_order`
- **AC9.** Run đứng đầu bị dừng hoặc hủy: run kế tiếp đi tiếp. → `test_queue_not_stuck`
- **AC10.** Có người đẩy lên `main` ngay trước lúc GitHub merge: event `merge_tree_mismatch` và cảnh báo trên trang run. → `test_tree_mismatch_reported`
- **AC11.** Hai repo (`LocalForge`): merge đúng thứ tự `merge_position`, run chỉ `merged` sau PR cuối. → `test_two_repos_merge_in_order`
- **AC12.** Một trong hai PR bị chặn: không PR nào được merge, run dừng với link PR bị chặn. → `test_blocked_pr_stops_before_any_merge`
- **AC13.** Run đã mở PR ở hai repo, sau đó thiết kế lại và chỉ còn đổi một repo: PR của repo kia được đóng, run vẫn `merged`. → `test_stale_pr_closed_after_redesign`

## Kiểm tra
`uv run pytest tests/orchestrator/test_merge.py -q` (dùng `LocalForge`)

## Không làm
Không merge khi bất kỳ kiểm tra nào thiếu hoặc cũ.
