# T15: Trang web cho owner

**Ưu tiên:** P0 · **Phụ thuộc:** T14 · **Đọc:** contract 03 (mục "Trang web"), design doc mục 7

## Mục tiêu
Owner review AC và test case cạnh nguyên văn work instruction, trên một trang.

## File
- Tạo: `src/pdlc/api/pages.py`, `src/pdlc/api/templates/*.html`, `src/pdlc/api/static/{app.js,app.css}`, `tests/pages/test_pages.py`

## Bố cục trang review
1. Đầu trang: need, số AC, số test case, số cờ chưa trả lời, chi phí.
2. Cảnh báo, nếu có.
3. Cách làm hiện tại và ngoại lệ, mở sẵn.
4. **Cờ cần trả lời**: câu hỏi, đoạn gốc của từng bên, các lựa chọn. Lựa chọn đề xuất ghi chữ "Đề xuất" nhưng **không chọn sẵn**, để owner phải đọc. Có ô "Khác".
5. **Từng AC**: bên trái là given/when/then, bên phải là đoạn gốc. Dưới là bảng test case. Mỗi AC có ô ghi chú.
6. AC `unchanged` thu gọn, chỉ hiện tiêu đề. AC `changed` có nhãn "Đã đổi".
7. WI đã xem, gồm cả WI bị loại kèm lý do. Test case cũ bị thay. Phần ngoài phạm vi.
8. Thanh cố định cuối trang: **Duyệt** và **Yêu cầu sửa**, kèm lý do khi nút bị khóa.

## Yêu cầu
1. Nút **Duyệt** bị khóa khi: còn cờ chưa trả lời, có ghi chú, hoặc có câu trả lời khác đề xuất. Mỗi trường hợp nêu lý do bằng chữ.
2. Ghi chú và câu trả lời đang nhập được giữ trong `sessionStorage` theo `run_id` và `ac_hash`.
3. Trang run tự cập nhật mỗi 5 giây bằng O12, dừng khi run kết thúc.
4. Giao diện tiếng Việt. Dùng được bằng bàn phím. Mỗi ô nhập có nhãn. Trạng thái không chỉ phân biệt bằng màu.
5. Có trạng thái rỗng, đang tải và lỗi cho mọi trang.

## AC
- **AC1.** Bằng Playwright: đăng nhập, tạo need, mở review, trả lời cờ, duyệt, run sang `designing`. → `test_owner_happy_path`
- **AC2.** Đoạn gốc hiển thị đúng nguyên văn trong database. → `test_source_text_is_verbatim`
- **AC3.** Nút Duyệt bị khóa đúng ba trường hợp, và hiện đúng lý do. → `test_approve_button_rules`
- **AC4.** Need hoặc WI chứa `<script>` và `<img onerror>` hiện thành chữ, không chạy. → `test_no_html_injection`
- **AC5.** Trang mở sẵn khi AC đã đổi: gửi thì hiện thông báo tải lại, ghi chú không bị mất. → `test_stale_page_keeps_notes`
- **AC6.** Tải lại trang giữa chừng: ghi chú còn nguyên. → `test_draft_survives_reload`
- **AC7.** Trang review với 20 AC và 80 test case, ở bề rộng 1280 và 390, không bị cuộn ngang. → `test_large_review_layout`
- **AC8.** Bấm đúp nút tạo run hoặc nút duyệt chỉ gửi một request. Nút bị khóa cho tới khi có trả lời. → `test_double_click_sends_once`

## Kiểm tra
`uv run playwright install chromium` (một lần), `uv run pytest tests/pages -q`, rồi mở `http://127.0.0.1:8100` và xem trang review bằng mắt.

## Không làm
Không dùng framework JavaScript hay thư viện CSS từ CDN.
