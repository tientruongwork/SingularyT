# T28: Lần chạy thật đầu tiên và chấm điểm

**Ưu tiên:** P0 · **Phụ thuộc:** T11, T15, T27 · **Đọc:** design doc mục 14 · **Cần owner:** đồng ý chi phí, tự review AC và test case

## Mục tiêu
Một need thật đi đến PR merged trên GitHub bằng agent thật, và biết hệ thống hiểu nghiệp vụ đúng tới đâu.

## File
- Tạo: `src/pdlc/score.py`, `tests/test_score.py`, `docs/build/reports/first-run.md`, `pdlc/README.md`
- Sửa: `src/pdlc/cli.py` (thêm `score`)

## Yêu cầu
1. `pdlc score --run RUN_ID` so với `answer-key/need-1.yaml`, in ra và ghi JSON:
   - `rules_found`, `rules_missed`: rule bắt buộc có hoặc không có trong `spec`.
   - `irrelevant_cited`: WI không liên quan bị trích.
   - `flags_found`, `flags_missed`, `flags_extra`: tính trên kho và trên spec, tách riêng.
   - `behaviours_passed`, `behaviours_failed`: với mỗi hành vi, tạo database sạch, chèn `setup`, chạy đối soát, rồi so `invoices.status`. Cách bấm đối soát do agent thiết kế nên không biết trước: người chạy viết tay một file `trigger.py` có `def trigger(page, url, invoice_no) -> None` sau khi xem màn hình thật, và truyền bằng `--trigger PATH`. Không có `--trigger` thì ghi là "chưa chấm".
   - Chi phí, thời gian, số vòng, số lần owner bị gọi.
2. `README.md`: cách cài, chạy, đăng nhập, đọc báo cáo dừng, sao lưu database. Viết cho người chưa biết dự án.
3. Báo cáo ghi số liệu thật, kể cả khi thấp. Chỉnh `budget`, `max_turns` và model dựa trên số đo được, ghi giá trị cũ và mới.

## AC
- **AC1.** `score` cho đúng kết quả trên spec cố ý thiếu một rule và thừa một WI. → `test_score_counts`
- **AC2.** Người mới làm theo `README.md` trên máy sạch chạy được tới trang đăng nhập. → làm thử từng lệnh
- **AC3.** Need 1 đạt `merged`, owner chỉ nhập need và review. → `events` của run
- **AC4.** Báo cáo nêu rõ rule bị sót và cờ bị sót, hoặc ghi "không sót". → `first-run.md`
- **AC5.** Mọi AC có rule, test đạt, ảnh, và có trong PR thật. → mở PR và đối chiếu

## Kiểm tra
Chạy theo `README.md`. Nếu run `stopped`, đọc báo cáo, ghi nguyên nhân vào `first-run.md`, sửa đúng chỗ rồi chạy lại. Không sửa đáp án để điểm cao hơn.

## Không làm
Không tự bấm duyệt thay owner. Không dùng `answer-key/` để sửa prompt cho khớp riêng bộ mẫu này.
