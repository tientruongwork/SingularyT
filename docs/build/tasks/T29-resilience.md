# T29: Thử các tình huống xấu

**Ưu tiên:** P1 · **Phụ thuộc:** T26, T28 · **Đọc:** design doc mục 14 (tiêu chí 4 đến 8)

## Mục tiêu
Chứng minh hệ thống chịu được crash, chạy song song, và thay đổi giữa chừng.

## File
- Tạo: `tests/e2e/test_resilience.py`, `docs/build/reports/resilience.md`

## Yêu cầu
1. Mỗi tình huống dùng lại kịch bản và hàm hỗ trợ của T27, không viết lại bộ khung.
2. `resilience.md` ghi từng tình huống: đã làm gì, kết quả, thời gian hồi phục.

## AC (tự động, dùng `FakeRunner`)
- **AC1.** Giết cứng tiến trình đang chạy builder: run vẫn `merged`, mỗi design task có đúng một commit được gộp. → `test_kill_during_build`
- **AC2.** Hai run cùng sửa `invoices.py`: cả hai `merged`, `main` có cả hai tính năng, mọi test case của cả hai đạt. → `test_two_runs_same_area`
- **AC3.** Sửa ngưỡng trong WI-PAY-012 từ 500 thành 700 lúc run đang build: hệ thống phát hiện trước merge và đưa owner review lại. → `test_rule_changes_mid_run`
- **AC4.** Sửa `test_cases.yaml` trong kho artifact sau khi duyệt: run `stopped` với `hash_mismatch`. → `test_edited_cases_blocked`
- **AC5.** Postgres khởi động lại giữa run: các tiến trình tự kết nối lại, run đi tiếp. → `test_database_restart`
- **AC6.** Docker dừng giữa run: run `stopped` với `infra` sau 3 lần, chạy tiếp được sau khi Docker hoạt động. → `test_docker_down_then_resume`

## AC (agent thật, cần owner đồng ý chi phí)
- **AC7.** Sau khi need 1 đã merge, chạy cùng lúc hai need: "Cho phép tải danh sách hóa đơn đang chờ xử lý tay ra file CSV." và "Hiện số tiền chênh lệch với PO và lý do chờ xử lý trên danh sách hóa đơn." Cả hai `merged`. → ghi vào `resilience.md`

## Kiểm tra
`uv run pytest tests/e2e -q`

## Không làm
Không tăng timeout hay số lần thử để che lỗi. Tìm nguyên nhân.
