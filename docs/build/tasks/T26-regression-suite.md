# T26: Bộ hồi quy từ các run đã merge

**Ưu tiên:** P1 · **Phụ thuộc:** T25 · **Đọc:** design doc mục 10, contract 07

## Mục tiêu
Run sau không làm hỏng hành vi mà owner đã duyệt ở run trước.

## File
- Sửa: `src/pdlc/verify/ui.py`, `src/pdlc/orchestrator/steps/{analyze,check_ui,merge}.py`, `src/pdlc/review.py`
- Tạo: `tests/verify/test_regression.py`

## Yêu cầu
1. Ca hồi quy dùng đúng `test_cases.yaml`, `design.yaml` và script UI ở commit artifact lúc run đó merge.
2. Ca nằm trong `spec.replaced_test_cases` của run hiện tại không chạy, và chỉ bị đánh dấu thay thế khi run hiện tại merge.
3. Ca hồi quy thất bại: triage nhận `case_ref` của run cũ. Kết luận `acceptance` khi need mới thật sự trái với hành vi cũ, để owner quyết định ở trang review.
4. Schema database của sản phẩm có thể đã đổi. `field_map` cũ không khớp cột thì ca đó có `error` rõ ràng, không bị bỏ qua.

## AC
- **AC1.** Run 2 làm hỏng một ca của run 1: không merge được. → `test_regression_blocks_merge`
- **AC2.** Run 2 khai báo thay ca đó: trang review hiện ca bị thay và lý do. Duyệt rồi thì merge được. → `test_replaced_case_shown_and_skipped`
- **AC3.** Run 2 bị hủy: ca của run 1 vẫn còn hiệu lực. → `test_cancelled_run_replaces_nothing`
- **AC4.** Cột cũ không còn: ca báo lỗi nêu tên cột. → `test_field_map_drift_is_visible`

## Kiểm tra
`uv run pytest tests/verify tests/orchestrator -q`

## Không làm
Không tự sửa script UI cũ.
