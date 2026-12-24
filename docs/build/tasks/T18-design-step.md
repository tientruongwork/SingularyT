# T18: Bước thiết kế

**Ưu tiên:** P0 · **Phụ thuộc:** T13, T17 · **Đọc:** contract 04 (`case_fields.json`, `design.yaml`), 05, 06

## Mục tiêu
Sau khi owner duyệt, tạo thiết kế hợp lệ và các task build.

## File
- Tạo: `src/pdlc/orchestrator/steps/design.py`, `src/pdlc/verify/hidden_guard.py`, `tests/orchestrator/test_design_step.py`, `tests/verify/test_hidden_guard.py`

## Yêu cầu
1. Trước khi chạy agent: so `ac_hash`, `cases_hash` với bản đã duyệt.
2. Sau khi hash khớp, gọi `reset_run_branches` cho mọi repo rồi mới lấy workspace ở `base_sha`. Architect thấy mọi repo, chỉ đọc. Chạy lại task `design` thì reset lại, không gây hại vì chưa có code nào được gộp.
3. `visible_test_cases.yaml` và `case_fields.json` tạo bằng code.
4. `find_leaks` theo contract 07. Mọi `feedback.json` gửi tới `solution-architect`, `builder`, `ui-test-author` phải qua hàm này. Đặt kiểm tra ở `run_agent_step`, để không bước nào quên.
5. Design hợp lệ: tạo một task `build` cho mỗi design task với đúng `repo`, phụ thuộc và `owned_files`, và một task `write_ui_tests` không phụ thuộc task nào.
6. Task `build` có `payload.design_sha` để biết nó thuộc bản thiết kế nào.

## AC
- **AC1.** Duyệt xong, chạy bước thiết kế: số task `build` và phụ thuộc khớp với design. → `test_design_creates_build_tasks`
- **AC2.** `in/` của `solution-architect` không chứa ca ẩn, giá trị của ca ẩn, hay số lượng ca ẩn. → `test_architect_sees_no_hidden_values`
- **AC3.** Artifact bị sửa sau khi duyệt: run `stopped` với `hash_mismatch`, agent không được gọi. → `test_tampered_artifact_stops_run`
- **AC4.** `solution-architect` báo `blocked`: tạo `triage`, không tạo task `build`. → `test_blocked_design_goes_to_triage`
- **AC5.** `find_leaks` bắt được `10801500`, `10.801.500`, `10,801,500`, và bỏ qua giá trị có trong AC. → `test_leak_formats`
- **AC6.** Thông báo lỗi của `find_leaks` không chứa giá trị bị lộ. → `test_leak_message_is_safe`
- **AC7.** Thiết kế lại: task cũ bị hủy, `head_sha` của mọi repo về `base_sha` mới. → `test_redesign_resets_branch`

## Kiểm tra
`uv run pytest tests/orchestrator tests/verify -q`

## Không làm
Không đoán hay sửa thiết kế thay agent.
