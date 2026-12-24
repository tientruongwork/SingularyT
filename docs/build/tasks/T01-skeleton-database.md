# T01: Khung dự án, cấu hình, database

**Ưu tiên:** P0 · **Phụ thuộc:** không · **Đọc:** contract 01, 02

## Mục tiêu
Có một gói Python chạy được, đọc cấu hình, và tạo được database từ con số không.

## File
- Tạo: `pyproject.toml`, `uv.lock`, `config.yaml`, `docker-compose.yml`, `.env.example`, `.gitignore`, `migrations/001_init.sql`
- Tạo: `src/pdlc/{__init__,config,db,errors,cli}.py`, `src/pdlc/env_file.py`, `tests/conftest.py`, `tests/test_config.py`, `tests/test_db.py`
- Giữ nguyên: `prompts/`, `tests/test_agent_definitions.py`

## Interface tạo ra
```python
# config.py
def load_config(path: Path | None = None) -> Config        # Config là Pydantic model, extra="forbid"
# db.py
def connect(cfg: Config) -> psycopg.Connection              # row_factory=dict_row, autocommit=False
def migrate(conn) -> list[str]                              # trả tên migration vừa chạy
# conftest.py
@pytest.fixture def conn() -> psycopg.Connection            # database riêng cho mỗi test, đã migrate
```

## Yêu cầu
1. `config.py` có `merge_order(cfg: Config) -> list[str]` và các kiểm tra ở mục "Sản phẩm gồm nhiều repo" của contract 01.
2. Chạy `git init` trong `pdlc/`. Commit đầu tiên gồm `prompts/` và test có sẵn.
3. `docker-compose.yml`: Postgres 16, cổng chỉ mở ở `127.0.0.1:5433`, volume có tên, healthcheck. Mật khẩu lấy từ `PDLC_DB_PASSWORD`, thiếu thì không khởi động (`${PDLC_DB_PASSWORD:?}`).
4. `001_init.sql` chép nguyên từ contract 02. Bảng `schema_migrations(name, sha256, applied_at)` do `migrate` tạo.
5. `migrate` chạy mỗi file trong một transaction, giữ `pg_advisory_lock` để hai tiến trình không chạy cùng lúc.
6. Đường dẫn trong `paths` được đổi thành tuyệt đối, tính từ thư mục chứa `config.yaml`.
7. `conftest.py` tạo database tên ngẫu nhiên từ một database template đã migrate, xóa khi xong. Không dùng SQLite, không mock.
8. `init-env` theo contract 01, dùng `secrets.token_urlsafe(32)`. App build được chạy lệnh này, nhưng không được mở file `.env`.

## AC
- **AC1.** `migrate` trên database trống tạo đủ bảng trong contract 02, chạy lần hai trả `[]`. → `test_migrate_is_idempotent`
- **AC2.** File migration đã chạy mà bị sửa nội dung thì `migrate` ném `PdlcError("migration_changed")`. → `test_changed_migration_is_rejected`
- **AC3.** `config.yaml` có khóa lạ hoặc thiếu khóa thì báo lỗi nêu tên khóa. → `test_unknown_key_rejected`, `test_missing_key_rejected`
- **AC4.** `UPDATE` hoặc `DELETE` trên `events`, `rules`, `reviews`, `kb_access_log` đều lỗi. → `test_append_only_tables`
- **AC5.** Thiếu biến môi trường thì lỗi nêu tên biến, không in giá trị của biến khác. → `test_missing_env_names_variable_only`
- **AC6.** `.env`, `var/` nằm trong `.gitignore`. → kiểm tra bằng `git check-ignore .env var/x`
- **AC7.** `depends_on` có vòng, trỏ tới tên lạ hoặc chính nó, tên repo sai dạng, `url` có mật khẩu: đều bị từ chối, và thông báo không in mật khẩu. → `test_product_repos_validation`
- **AC8.** `merge_order` cho repo được phụ thuộc đứng trước, và luôn cho cùng kết quả. → `test_merge_order`
- **AC9.** `init-env` chạy hai lần không đổi giá trị cũ, và không in giá trị nào ra màn hình. → `test_init_env_is_idempotent_and_silent`

## Kiểm tra
```
uv run pdlc init-env
docker compose up -d --wait
uv run pdlc migrate
uv run pytest -q
uv run ruff check . && uv run ruff format --check .
```

## Không làm
Không tạo trước module của task sau. `cli.py` chỉ có lệnh `init-env` và `migrate`.
