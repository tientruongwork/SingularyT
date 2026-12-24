# T23: Phân loại lỗi, trả về đúng nơi, dừng và chạy tiếp

**Ưu tiên:** P0 · **Phụ thuộc:** T22 · **Đọc:** contract 05 (mục "Khi một bước không đạt" tới "Dừng, chạy tiếp, hủy")

## Mục tiêu
Mọi lỗi sau khi owner duyệt được tự sửa ở đúng nơi, hoặc dừng với báo cáo rõ ràng.

## File
- Tạo: `src/pdlc/orchestrator/steps/triage.py`, `tests/orchestrator/test_triage.py`
- Sửa: `templates/run.html` (tiến độ merge từng repo, báo cáo dừng, nút chạy tiếp và hủy)

## Yêu cầu
1. Dựng `failure.json` cho từng loại lỗi: `check_code`, `check_ui`, `review_code`, và agent `blocked`.
2. `previous_failures.json` chỉ gồm lỗi của `revision` hiện tại.
3. Ghi kết quả vào dòng `failures` đang chờ, rồi mới tính số vòng.
4. Quay về `design` khi run đã merge một phần: `feedback.items` có thêm một mục cho mỗi repo đã merge.
5. `stop_report` tạo từ database. `suggestion` theo bảng cố định:

| `stop_reason` | Gợi ý |
|---|---|
| `max_rounds` | Xem các lần thử, thêm ghi chú hướng dẫn rồi chạy tiếp |
| `budget` | Tăng ngân sách rồi chạy tiếp |
| `invalid_output` | Agent không tạo được file đúng định dạng, xem lỗi kèm theo |
| `infra` | Kiểm tra Docker, mạng, token rồi chạy tiếp |
| `blocked` | Bổ sung thông tin vào need hoặc work instruction |
| `hash_mismatch` | AC hoặc test case đã bị sửa ngoài hệ thống, cần review lại |

## AC
- **AC1.** Bốn origin đi đúng đường, feedback tới đúng role. → `test_route_code`, `test_route_ui_script`, `test_route_design`, `test_route_acceptance`
- **AC2.** Lỗi do ca ẩn: feedback cho `builder` có `ac_id` và mô tả hành vi, không có giá trị của ca ẩn. → `test_hidden_failure_feedback`
- **AC3.** Sửa `acceptance` làm AC đổi: run `awaiting_review`, chỉ phần đổi được đánh dấu. → `test_acceptance_fix_needs_owner`
- **AC4.** Triage kết luận `infra`: task gốc chạy lại, số vòng không tăng. → `test_infra_not_counted`
- **AC5.** Quá số vòng: trang run hiện AC chưa đạt, các lần đã thử, ảnh lỗi và gợi ý. → `test_stop_report_page`
- **AC6.** Chạy tiếp với ghi chú: agent nhận ghi chú trong `feedback.owner_note`, bộ đếm về 0. → `test_resume_with_note`
- **AC7.** Kịch bản đầy đủ với `FakeRunner`: code sai lần một, triage, sửa, đạt. Có bằng chứng của cả hai commit. → `test_self_heal_round_trip`

## Kiểm tra
`uv run pytest tests/orchestrator tests/pages -q`

## Không làm
Không thêm đường tắt kiểu "đạt một phần thì cho qua".
