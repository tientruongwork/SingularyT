# T06: KB API và lệnh `kb`

**Ưu tiên:** P0 · **Phụ thuộc:** T05 · **Đọc:** contract 03 (KB API), contract 02 (`agent_tokens`, `kb_access_log`)

## Mục tiêu
Agent tra cứu được rule rải rác ở nhiều WI, trong đúng snapshot và đúng quyền.

## File
- Tạo: `src/pdlc/kb/search.py`, `src/pdlc/board/tokens.py`, `src/pdlc/api/{app,auth,kb_routes}.py`, `docker/kb`
- Tạo: `tests/api/test_kb_api.py`, `tests/test_kb_cli.py`
- Sửa: `src/pdlc/cli.py` (thêm `serve`, lúc này chỉ chạy KB API)

## Interface tạo ra
```python
# tokens.py
def issue_token(conn, *, task_id: int, attempt_no: int, kb_access: str, snapshot_id: int, cited_refs: list[str], ttl_seconds: int) -> str
def verify_token(conn, token: str) -> TokenClaims            # ném Unauthorized
# app.py
def create_kb_app(cfg: Config) -> FastAPI
```

## Yêu cầu
1. Cài K1 đến K6 đúng contract 03, kể cả dạng lỗi chung.
2. Token là `secrets.token_urlsafe(32)`, database chỉ lưu sha256.
3. Token hợp lệ khi: còn hạn, task đang `running`, và `attempt_no` của token bằng `attempt_no` của task.
4. `kb` là một file Python chỉ dùng thư viện chuẩn, chạy được với Python 3.11 trở lên.
5. Ghi `kb_access_log` trong cùng transaction với lần đọc.

## AC
- **AC1.** Tìm `doi soat hoa don` và `Đối soát hóa đơn` cho cùng kết quả, có WI-PAY-012. → `test_search_ignores_accents`
- **AC2.** Đọc WI-PAY-012#3.4, đi theo link, tới được WI-PUR-007. `incoming` của WI-PUR-007#2.2 có WI-PAY-012#3.4. → `test_links_both_directions`
- **AC3.** Rule có cờ thì cờ đi kèm trong K1, K2, K5. → `test_flags_travel_with_rules`
- **AC4.** Token `cited`: đọc rule được trích thì 200. Đọc rule khác, tìm kiếm, hoặc xem danh mục thì 403 `kb_not_allowed`. → `test_cited_token_scope`
- **AC5.** Token của lần chạy cũ, task đã xong, hoặc hết hạn: 401. → `test_stale_token_rejected`
- **AC6.** Có snapshot mới, token cũ vẫn chỉ thấy snapshot của nó. → `test_snapshot_is_pinned`
- **AC7.** `q` chứa ký tự đặc biệt (`'`, `"`, `%`, `&`, `:*`) không gây lỗi 500. → `test_search_special_characters`
- **AC8.** Mỗi request thành công có đúng một dòng log với `rule_refs` đã trả về. → `test_access_logged`
- **AC9.** `kb rule 'WI-PAY-012#3.2@1'` in JSON và exit 0. Không tồn tại: exit 1, stderr `rule_not_found: ...`. Sai cú pháp: exit 2. → `test_cli_exit_codes`
- **AC10.** Log và thông báo lỗi không chứa token. → `test_token_never_logged`

## Kiểm tra
```
uv run pytest tests/api/test_kb_api.py tests/test_kb_cli.py -q
```

## Không làm
Không thêm endpoint ghi. Không làm tìm theo nghĩa.
