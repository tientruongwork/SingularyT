# T22: Bước review code

**Ưu tiên:** P0 · **Phụ thuộc:** T21 · **Đọc:** contract 04 (`review.json`), 06, 07 (`hidden_guard`)

## Mục tiêu
Một agent có context sạch quyết định thay đổi có đủ tốt để merge không.

## File
- Tạo: `src/pdlc/orchestrator/steps/review_code.py`, `tests/orchestrator/test_review_step.py`

## Yêu cầu
1. `diff.patch` ghép diff từ `base_sha` tới `head_sha` của mọi repo có thay đổi, đường dẫn có tiền tố tên repo. Lớn hơn 1 MB thì `StepFailed` với tóm tắt "thay đổi quá lớn".
2. `evidence/` gồm mọi ảnh của `commit_set` hiện tại, và `index.json` nối ảnh với AC và test case.
3. Chỉ chạy khi mọi repo có `verified_head_sha = head_sha`. Khác thì `InfraError`.
4. Kiểm tra `find_leaks` trên `findings`. `pr_summary` cũng được kiểm tra.
5. `approve`: lưu `review.json`, tạo `merge`, thêm vào `merge_queue`. `reject`: `StepFailed`, `detail.findings` gồm các `blocker`.

## AC
- **AC1.** `approve` hợp lệ: run `merging`, có đúng một dòng trong `merge_queue`. → `test_approve_enqueues_merge`
- **AC2.** `reject` kèm `blocker`: tạo `triage`, chưa có PR. → `test_reject_goes_to_triage`
- **AC3.** `approve` nhưng có `blocker`, hoặc thiếu một AC trong `ac_coverage`: không hợp lệ, chạy lại. → `test_inconsistent_review_rejected`
- **AC4.** Finding chứa giá trị của ca ẩn: không hợp lệ. → `test_review_leak_rejected`
- **AC5.** `minor` không chặn merge, và có mặt trong nội dung PR sau này (`result.minor_findings`). → `test_minor_findings_kept`
- **AC6.** Container của reviewer có mọi repo ở chế độ chỉ đọc. → `test_reviewer_repo_read_only`

## Kiểm tra
`uv run pytest tests/orchestrator/test_review_step.py -q`

## Không làm
Không để reviewer sửa code.
