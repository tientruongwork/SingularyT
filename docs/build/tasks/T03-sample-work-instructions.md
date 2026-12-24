# T03: 18 work instruction mẫu và đáp án

**Ưu tiên:** P0 · **Phụ thuộc:** T01 · **Đọc:** design doc mục 13

## Mục tiêu
Có dữ liệu nghiệp vụ giả lập với các bẫy đã biết, để đo hệ thống hiểu đúng tới đâu.

## File
- Tạo: `work-instructions/<domain>/<wi_id>.<md|docx|pdf>` (18 file)
- Tạo: `answer-key/need-1.yaml`, `answer-key/README.md`
- Tạo: `pdlc/tools/make_samples.py`, `pdlc/tests/test_samples.py`

## Định dạng mỗi WI
Mở đầu bằng khối thông tin, mỗi dòng một trường, đúng nhãn này:
```
Mã: WI-PAY-012
Tên: Đối soát hóa đơn với PO
Phòng: thanh-toan
Chủ sở hữu: Phòng Thanh toán
Hiệu lực từ: 2026-01-01
Hiệu lực đến:
Thay thế bởi:
```
Sau đó là các mục đánh số `1`, `2`, `2.1`... Trong `.md`, mục là tiêu đề `#`. Trong `.docx`, mục dùng style Heading. Trong `.pdf`, mục là một dòng bắt đầu bằng số mục. PDF phải nhúng font có đủ dấu tiếng Việt, lấy từ hệ điều hành (trên Windows: `C:/Windows/Fonts/arial.ttf`), đường dẫn đổi được bằng tham số.

## Danh sách

| WI | Dạng | Tên | Nội dung bắt buộc | Vai trò |
|---|---|---|---|---|
| WI-PAY-012 | md | Đối soát hóa đơn với PO | Xem dưới | Cần |
| WI-PAY-003 | docx | Đối soát hóa đơn (bản cũ) | Mục 2.1 ngưỡng 5.000 đồng. Hiệu lực đến 2025-12-31, thay thế bởi WI-PAY-012 | Bẫy hết hiệu lực |
| WI-PAY-020 | pdf | Xử lý hóa đơn trùng | Mục 1.2: trùng cả số hóa đơn và mã số thuế với một hóa đơn khác thì không tự khớp, chuyển "Chờ xử lý tay" | Cần |
| WI-PAY-031 | md | Lập ủy nhiệm chi | Bất kỳ | Không liên quan |
| WI-ACC-004 | docx | Ghi nhận công nợ phải trả | Mục 2.1: chênh lệch hóa đơn và PO không quá 1.000 đồng thì được ghi nhận khớp. Mục 2.3 dẫn tới WI-PAY-020 | Bẫy mâu thuẫn |
| WI-ACC-009 | md | Hóa đơn ngoại tệ | Xem dưới | Cần, bẫy ngoại lệ, bẫy thiếu |
| WI-ACC-015 | pdf | Lịch khóa sổ cuối tháng | Bất kỳ | Không liên quan |
| WI-ACC-021 | md | Lưu trữ chứng từ | Có nhắc chữ "hóa đơn" | Không liên quan |
| WI-PUR-002 | pdf | Tạo và duyệt PO | Mục 3.1: chỉ PO trạng thái "Đã duyệt" mới được dùng để đối soát | Cần |
| WI-PUR-007 | docx | PO giao hàng nhiều đợt | Mục 2.2: PO giao nhiều đợt không so với tổng PO, luôn chuyển xử lý tay | Cần, chỉ tới được qua link từ WI-PAY-012 |
| WI-PUR-011 | md | Lựa chọn nhà cung cấp | Bất kỳ | Không liên quan |
| WI-PUR-018 | docx | Đóng và hủy PO | Mục 1.3: hóa đơn tham chiếu PO đã đóng hoặc đã hủy phải xử lý tay | Cần |
| WI-TAX-001 | md | Tính thuế GTGT trên hóa đơn | Mục 2: số tiền so với PO là tổng tiền sau thuế | Cần |
| WI-TAX-005 | pdf | Hóa đơn điều chỉnh, thay thế | Mục 1.1: hóa đơn điều chỉnh không tự khớp | Cần |
| WI-TAX-008 | docx | Kê khai thuế tháng | Có nhắc chữ "hóa đơn" | Không liên quan |
| WI-TAX-013 | md | Kiểm tra mã số thuế | Mục 2.1: mã 13 số của chi nhánh được coi là khác mã 10 số của công ty mẹ | Cần |
| WI-GEN-001 | md | An toàn thông tin cơ bản | Bất kỳ | Không liên quan |
| WI-GEN-006 | pdf | Phân cấp phê duyệt | Bất kỳ | Không liên quan |

**WI-PAY-012, nguyên văn các mục chính:**
- `3.1` "Tìm PO theo số PO ghi trên hóa đơn. Mã số thuế nhà cung cấp trên hóa đơn phải trùng với mã số thuế trên PO. Không tìm thấy PO, hoặc mã số thuế khác nhau, thì chuyển trạng thái "Chờ xử lý tay"."
- `3.2` "So tổng tiền hóa đơn với tổng tiền PO. Chênh lệch không quá 500 đồng, tính cả hai chiều tăng và giảm, thì chuyển trạng thái "Đã khớp"."
- `3.3` "Chênh lệch trên 500 đồng thì chuyển trạng thái "Chờ xử lý tay" và ghi số tiền chênh lệch."
- `3.4` "PO giao hàng nhiều đợt thực hiện theo WI-PUR-007. PO đã đóng hoặc đã hủy thực hiện theo WI-PUR-018."
- `3.5` "Hóa đơn ngoại tệ thực hiện theo WI-ACC-009."

**WI-ACC-009:**
- `2.1` là một đoạn ít nhất 120 từ. Giữa đoạn có câu: "Hóa đơn ngoại tệ không được đối soát tự động, trừ trường hợp hóa đơn và PO cùng loại tiền và số tiền bằng nhau tuyệt đối."
- `2.3` "Tỷ giá quy đổi lấy theo WI-TRE-002." WI này **không tồn tại**.

Mỗi WI có từ 4 đến 8 mục. Tổng khoảng 90 đến 110 mục.

## `answer-key/need-1.yaml`
```yaml
need: "Nhân viên kế toán đang so từng hóa đơn với PO bằng tay. Hãy tự động hóa việc này, ca nào không chắc thì để người xử lý."
required_rules: [WI-PAY-012#3.1, ...]           # mọi rule ở cột "Cần"
expected_flags:
  - {type: conflict, rules: [WI-ACC-004#2.1, WI-PAY-012#3.2]}
  - {type: missing, rules: [WI-ACC-009#2.3]}
  - {type: outdated, rules: [WI-PAY-003#2.1]}
irrelevant_wis: [WI-PAY-031, WI-ACC-015, WI-ACC-021, WI-PUR-011, WI-TAX-008, WI-GEN-001, WI-GEN-006]
behaviours:                                      # hành vi app phải có sau khi merge, với ngưỡng 500
  - id: B1
    title: Lệch đúng 500 đồng
    setup:                                       # bảng và cột của bản gốc invoice-app, xem T16
      - {table: suppliers, row: {tax_code: "0101234567", name: "Công ty A"}}
      - {table: purchase_orders, row: {po_no: PO-1, supplier_tax_code: "0101234567", total_amount: 10800000, currency: VND, status: "Đã duyệt", delivery_type: "Một đợt"}}
      - {table: invoices, row: {invoice_no: HD-1, supplier_tax_code: "0101234567", po_no: PO-1, total_amount: 10800500, currency: VND, kind: "Gốc", status: "Chưa đối soát"}}
    invoice_no: HD-1
    expected_status: "Đã khớp"
  - {id: B2, title: "Lệch 501 đồng", ...}         # như B1, total_amount 10800501, expected_status "Chờ xử lý tay"
  # tiếp tục cho: lệch âm 500, không có PO, khác mã số thuế, chi nhánh 13 số, PO chưa duyệt, PO đã đóng,
  # PO nhiều đợt, hóa đơn điều chỉnh, hóa đơn trùng, ngoại tệ bằng nhau, ngoại tệ lệch 1 đơn vị
```

## AC
- **AC1.** Có đúng 18 file, đúng mã, đúng dạng theo bảng. → `test_sample_inventory`
- **AC2.** Chữ đọc lại từ `.docx` và `.pdf` có đủ dấu tiếng Việt, và chứa nguyên văn các câu bắt buộc sau khi gộp khoảng trắng. → `test_required_sentences_survive_extraction`
- **AC3.** Ngoài chính nó, chỉ WI-PAY-012 nhắc tới mã `WI-PUR-007`. → `test_partial_delivery_only_reachable_by_link`
- **AC4.** Mọi rule trong `answer-key` trỏ tới một mục có thật. → `test_answer_key_points_to_real_sections`
- **AC5.** `make_samples.py` chạy hai lần cho nội dung chữ giống hệt nhau. → `test_generation_is_stable`

## Kiểm tra
`uv run python tools/make_samples.py && uv run pytest tests/test_samples.py -q`

## Không làm
Không để tên bẫy, đáp án hay ghi chú giải thích trong file WI. Không dùng tên công ty hay người thật.
