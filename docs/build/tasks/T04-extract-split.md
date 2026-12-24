# T04: Đọc và tách tài liệu

**Ưu tiên:** P0 · **Phụ thuộc:** T01, T03 · **Đọc:** design doc mục 5.1

## Mục tiêu
Biến mỗi file WI thành danh sách mục nguyên văn, không mất chữ nào mà không báo.

## File
- Tạo: `src/pdlc/kb/extract.py`, `src/pdlc/kb/split.py`, `tests/kb/test_extract.py`, `tests/kb/test_split.py`

## Interface tạo ra
```python
@dataclass(frozen=True)
class Line: text: str; page: int | None; heading_level: int | None
@dataclass(frozen=True)
class Extracted: lines: list[Line]; warnings: list[str]
@dataclass(frozen=True)
class Header: wi_id: str; title: str; domain: str; owner: str; effective_from: date; effective_to: date | None; replaced_by: str | None
@dataclass(frozen=True)
class Section: number: str; heading: str; text: str; page: int | None; position: int

def extract(path: Path) -> Extracted                      # IngestError(file, message)
def split(ex: Extracted) -> tuple[Header, list[Section]]  # IngestError
```

## Yêu cầu
1. `.docx`: đọc đoạn văn và bảng **theo đúng thứ tự trong tài liệu**. Mỗi hàng bảng là một dòng, các ô nối bằng ` | `.
2. `.pdf`: đọc bằng `pypdf`. Trang không có chữ, hoặc trang có ảnh, tạo cảnh báo nêu số trang.
3. Mọi chữ chuẩn hóa về NFC. Đổi `\r\n` thành `\n`. Không sửa gì khác.
4. Nhận diện mục: dòng khớp `^(\d+(?:\.\d+)*)[.)]?\s+(.*)$`, và số mục phải là số kế tiếp hợp lệ: cùng cấp cộng 1, xuống cấp con `.1`, hoặc lên cấp cha cộng 1. Dòng "500 đồng trở xuống..." vì vậy không thành mục mới.
5. Trong `.md` và `.docx`, dòng còn phải là tiêu đề, nếu tài liệu có ít nhất một tiêu đề đánh số.
6. Chữ trước mục đầu tiên, sau khối thông tin, thuộc mục `0`. Bỏ mục `0` nếu rỗng.
7. **Kiểm tra không mất chữ:** nối khối thông tin và mọi mục theo thứ tự phải bằng chữ đã trích, sau khi gộp khoảng trắng. Khác thì `IngestError`.

## AC
- **AC1.** Cả 18 file mẫu tách được, số mục khớp với số mục thật của từng file. → `test_all_samples_split`
- **AC2.** Bảng nằm giữa hai đoạn trong `.docx` giữ đúng vị trí. → `test_docx_table_order`
- **AC3.** Dòng bắt đầu bằng số nhưng không phải số mục kế tiếp ở lại trong mục hiện tại. → `test_amount_at_line_start_is_not_a_section`
- **AC4.** Câu "trừ trường hợp..." của WI-ACC-009 nằm trọn trong mục 2.1. → `test_long_exception_stays_whole`
- **AC5.** Thiếu trường trong khối thông tin, sai ngày, hoặc sai mã WI: `IngestError` nêu tên file và trường. → `test_bad_header`
- **AC6.** Trùng số mục trong một file: `IngestError`. → `test_duplicate_section`
- **AC7.** PDF có trang trống tạo cảnh báo, không lỗi. PDF không có chữ nào: `IngestError("no_text")`. → `test_pdf_blank_page`, `test_pdf_scan_only`
- **AC8.** Giả lập hàm tách bỏ sót một dòng thì kiểm tra không mất chữ bắt được. → `test_lossless_check_detects_loss`

## Kiểm tra
`uv run pytest tests/kb -q`

## Không làm
Không dùng LLM. Không OCR. Không tóm tắt hay sửa câu chữ.
