# T05: Nạp vào kho, version và snapshot

**Ưu tiên:** P0 · **Phụ thuộc:** T04 · **Đọc:** contract 02 (phần kho rule), design doc mục 5.1

## Mục tiêu
Mỗi lần nạp tạo một bản chụp bất biến của toàn bộ rule.

## File
- Tạo: `src/pdlc/kb/ingest.py`, `src/pdlc/board/events.py`, `tests/kb/test_ingest.py`
- Sửa: `src/pdlc/cli.py` (thêm `ingest`)

## Interface tạo ra
```python
@dataclass(frozen=True)
class IngestResult: snapshot_id: int; created: bool; documents: int; rules: int; changed_refs: list[str]
def ingest(conn, source_dir: Path) -> IngestResult          # IngestFailed(files: list[{file, error}])
def current_snapshot(conn) -> int | None                    # snapshot 'ready' mới nhất
def normalize_search(text: str) -> str                      # chữ thường, bỏ dấu, đ -> d
# events.py
def emit(conn, type: str, *, run_id=None, task_id=None, actor: str, from_status=None, to_status=None, data: dict | None = None) -> int
```

## Yêu cầu
1. `content_hash` = sha256 của `heading`, `text`, `effective_from`, `effective_to`, `replaced_by`.
2. So với **snapshot mới nhất không phải `failed`**: hash giống thì dùng lại version. Khác thì version mới = version lớn nhất từng có của `rule_id` + 1. Rule mới bắt đầu ở 1. Rule biến mất thì không có trong snapshot mới. Mỗi snapshot có đủ dòng `snapshot_rules` cho mọi rule của nó, kể cả rule không đổi.
3. Nội dung rule và danh sách cờ do code tạo không khác snapshot mới nhất không phải `failed`: không tạo snapshot, trả `created=False`.
4. Link lưu vào `rule_links`: tìm `WI-[A-Z]+-\d{3}` trong `text`, và số mục đi ngay sau dạng "mục 3.2". Bỏ link tới chính WI đó. `resolved` là `true` khi WI (và mục, nếu có) tồn tại trong snapshot.
5. Cờ do code tạo: `missing` cho link không `resolved`, `outdated` cho rule có `effective_to` đã qua, `effective_from` chưa tới, hoặc `replaced_by` khác rỗng. `explanation` nói rõ là trường hợp nào. "Hôm nay" tính theo `Asia/Ho_Chi_Minh`. `quotes` là câu chứa mã WI, hoặc 200 ký tự đầu của mục.
6. Bất kỳ file nào lỗi thì cả lần nạp thất bại: snapshot `failed`, không bỏ qua file lặng lẽ. Snapshot cũ vẫn dùng được.
7. Snapshot tạo xong ở trạng thái `auditing`. Ở task này, `ingest` chuyển luôn sang `ready`. T12 sẽ thay bước đó bằng việc soát rule.
8. Toàn bộ ghi trong một transaction, giữ `pg_advisory_xact_lock(hashtext('ingest'))`. Khi lỗi: hủy transaction đó, rồi ghi dòng snapshot `failed` bằng một transaction riêng.
9. Bỏ qua file bắt đầu bằng `~$` hoặc `.`. Đuôi file khác `.md`, `.docx`, `.pdf` là lỗi. Hai file cùng `wi_id` là lỗi.

## AC
- **AC1.** Nạp 18 file mẫu: 18 tài liệu, mọi rule version 1, snapshot `ready`. → `test_first_ingest`
- **AC2.** Nạp lại không đổi: `created=False`, không có dòng mới ở bảng nào. → `test_no_change_no_snapshot`
- **AC3.** Sửa một mục: đúng một rule lên version 2, snapshot cũ vẫn trỏ version 1. → `test_changed_section_bumps_one_rule`
- **AC4.** Đổi ngày hiệu lực của một WI: mọi rule của WI đó lên version mới. → `test_effective_date_is_content`
- **AC5.** Có đúng cờ `missing` cho WI-ACC-009#2.3, và cờ `outdated` cho mọi rule của WI-PAY-003. → `test_code_flags`
- **AC6.** Một file hỏng: snapshot `failed`, `current_snapshot` vẫn trả bản cũ, lỗi nêu tên file. → `test_broken_file_fails_whole_ingest`
- **AC7.** Hai lần nạp chạy cùng lúc cho kết quả như chạy tuần tự. → `test_concurrent_ingest`
- **AC8.** Rule đổi A → B → A có version 1, 2, 3. → `test_version_never_reused`
- **AC9.** File đang bị chương trình khác khóa (Word đang mở trên Windows): lỗi nêu tên file, snapshot `failed`, lệnh không văng traceback. → `test_locked_file_reported`
- **AC10.** File không đổi nhưng rule vừa hết hiệu lực theo ngày: có snapshot mới với cờ `outdated`, `changed_refs` rỗng. Rule chưa tới ngày hiệu lực cũng có cờ. → `test_expiry_without_file_change`

## Kiểm tra
```
uv run pytest tests/kb -q
uv run pdlc ingest        # in snapshot_id, số tài liệu, số rule
```

## Không làm
Không xóa hay sửa rule cũ. Không gọi agent.
