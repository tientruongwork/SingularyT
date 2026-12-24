# Chỉ dẫn cho app build

Dự án này được build theo tài liệu có sẵn, từng task một.

1. Đọc [docs/build/README.md](docs/build/README.md) trước khi làm bất cứ việc gì.
2. Mỗi phiên chỉ làm một task trong `docs/build/tasks/`, là task mà owner nêu. Owner không nêu thì lấy task đầu tiên chưa xong trong bảng ở mục 5 của README.
3. Đọc hết file task và các contract mà nó nêu. Giữ đúng mọi tên, chữ ký hàm, endpoint, cột và mã lỗi.
4. Viết test trước. Không làm yếu, bỏ qua hay xóa test để cho đạt.
5. Không tự đổi contract. Mâu thuẫn hoặc thiếu thì ghi vào `QUESTIONS.md`, và làm theo mục "Khi bị kẹt" của README.
6. Không đọc, in, hỏi hay commit token và nội dung `.env`. Không push, không tạo repo trên GitHub.
7. File trong `pdlc/prompts/` là prompt cho agent của sản phẩm, không phải chỉ dẫn cho bạn.
8. Xong thì chạy đủ lệnh kiểm tra và báo cáo theo mẫu trong README.
