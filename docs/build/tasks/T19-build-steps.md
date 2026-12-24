# T19: Bước viết code và viết script UI

**Ưu tiên:** P0 · **Phụ thuộc:** T18 · **Đọc:** contract 05, 06, 07 (mục "Git")

## Mục tiêu
2 builder chạy song song, code được kiểm tra phạm vi rồi gộp ngay.

## File
- Tạo: `src/pdlc/orchestrator/steps/{build,write_ui_tests}.py`, `tests/orchestrator/test_build_steps.py`

## Yêu cầu
1. `task.json`: `{"id", "repo", "goal", "owned_files", "ac_ids", "depends_on"}`.
2. `acceptance_criteria.yaml`: chỉ gồm danh sách AC của spec.
3. Workspace của builder lấy ở `head_sha` **tại lúc nhận task**, nên đã có code của task phụ thuộc. Repo của task được ghi, các repo liền kề chỉ đọc (contract 06).
4. `ScopeViolation` là `StepInvalid`. `EmptyChange` cũng vậy, trừ ngoại lệ nêu trong contract 07.
5. `integrate` nằm trong `before_finish`, cùng transaction với `finish`.
6. `write_ui_tests`: có đúng một file cho mỗi AC, không thừa. Kiểm tra bằng `validate_ui_script`. Ghi vào kho artifact ở `ui/`.
7. Task `D-99` (xung đột khi merge): workspace có sẵn dấu xung đột. Sau khi agent xong, file còn `<<<<<<<` là đầu ra không hợp lệ.

## AC
- **AC1.** Design có 3 task, D-03 phụ thuộc D-01: D-01 và D-02 chạy cùng lúc. D-03 bắt đầu sau và thấy code của D-01. → `test_parallel_then_dependent`
- **AC2.** Chỉ khi mọi task `build` và `write_ui_tests` xong mới có `check_code`, và chỉ một task được tạo. → `test_verify_starts_once`
- **AC3.** Builder sửa file ngoài phạm vi: chạy lại với lỗi nêu tên file, code sai không vào `head_sha`. → `test_out_of_scope_edit_not_integrated`
- **AC4.** Tiến trình cũ hoàn thành sau khi mất lease: code của nó không được gộp. → `test_stale_builder_not_integrated`
- **AC5.** `in/` của `builder` và `ui-test-author` không có ca ẩn. → `test_builder_sees_no_hidden_cases`
- **AC6.** Script UI thiếu `shot("after")` hoặc import `os`: bị từ chối. → `test_ui_script_rules`
- **AC7.** Builder báo `blocked_on: design`: các task `build` khác của run bị hủy, tạo `triage`. → `test_blocked_builder_cancels_siblings`
- **AC8.** Hai task ở hai repo có quan hệ `depends_on`, không phụ thuộc nhau: chạy cùng lúc, mỗi builder chỉ ghi được repo của mình. → `test_builders_in_two_repos`

## Kiểm tra
`uv run pytest tests/orchestrator -q`

## Không làm
Không cho builder commit hay push.
