# Contract 01: Cấu trúc, công nghệ, cấu hình

## Công nghệ

| Thành phần | Chọn | Ghi chú |
|---|---|---|
| Python | 3.12 | Quản lý bằng `uv`. Không dùng Python có sẵn của máy |
| Web | FastAPI, Uvicorn, Jinja2 | JavaScript thuần, không framework |
| Database | Postgres 16 trong Docker | Truy cập bằng `psycopg` 3, SQL viết tay, không ORM |
| Schema | Pydantic v2 | `extra="forbid"` cho mọi model |
| Đọc tài liệu | `python-docx`, `pypdf` | |
| Test UI | Playwright cho Python | Chạy trong container |
| HTTP client | `httpx` | |
| Tiện ích | `PyYAML`, `tzdata` | `tzdata` bắt buộc trên Windows để dùng `zoneinfo`. CLI dùng `argparse` |
| Test | `pytest`, `ruff` | Test database dùng Postgres thật, không mock |

Mọi code là đồng bộ (không `async`). Phiên bản thư viện được khóa bằng `uv.lock`, và `uv.lock` phải được commit.

Không thêm thư viện ngoài danh sách này. `reportlab` chỉ dùng trong nhóm `dev` để tạo PDF mẫu. `python-multipart` chỉ dùng trong `invoice-app`, để đọc form.

## Thư mục

```
AutonomousAILearning/
  docs/
  pdlc/                               repo 1: hệ thống
    pyproject.toml  uv.lock  config.yaml  docker-compose.yml  .env.example  .gitignore
    migrations/001_init.sql           chép nguyên từ contracts/02-database.sql
    prompts/                          ĐÃ CÓ, không sửa khi build
    docker/agent.Dockerfile           image chạy agent
    docker/runner.Dockerfile          image chạy lint, unit test, test UI
    docker/kb                         CLI `kb`, chỉ dùng thư viện chuẩn
    docker/uicheck.py                 chạy trong container runner
    src/pdlc/
      config.py  env_file.py  db.py  models.py  hashing.py  errors.py  cli.py  review.py  score.py
      schemas/     <tên file đầu ra>/{example.*, rules.md}
      kb/          extract.py  split.py  ingest.py  search.py
      board/       runs.py  tasks.py  budget.py  events.py  tokens.py
      agents/      definition.py  workspace.py  runner.py  cli_runner.py  fake_runner.py
                   adapters/<provider>.py
      orchestrator/ loop.py  flow.py  steps/<kind>.py
      artifacts.py  gitops.py  forge.py  pr_body.py  evidence.py
      verify/      container.py  checks.py  ui.py  compare.py  hidden_guard.py
      api/         app.py  auth.py  kb_routes.py  run_routes.py  pages.py  templates/  static/
    tests/                            test_agent_definitions.py ĐÃ CÓ
    var/                              dữ liệu lúc chạy, nằm trong .gitignore
      mirrors/<repo>.git  work/<task_id>-<attempt_no>/  evidence/<run_id>/<commit_set>/  logs/
  pdlc-artifacts/                     repo 2
  work-instructions/                  file mẫu
  invoice-app/                        repo sản phẩm mẫu
  answer-key/                         đáp án, không bao giờ mount vào container agent
```

## `config.yaml`

```yaml
database_url_env: PDLC_DATABASE_URL
owner_api: {host: 127.0.0.1, port: 8100}
kb_api: {host: 127.0.0.1, port: 8101}
kb_url_from_container: http://host.docker.internal:8101
paths:
  work_instructions: ../work-instructions
  artifacts_repo: ../pdlc-artifacts
  var: ./var
product:
  repos:                       # một hoặc nhiều repo tạo thành một sản phẩm
    - name: invoice-app
      url: ../invoice-app      # đường dẫn local hoặc URL Git, không chứa mật khẩu hay token
      github_repo: null        # "owner/name", điền ở T24 sau khi owner tạo repo
      main_branch: main
      depends_on: []           # repo mà repo này gọi API
  protected_paths: [".pdlc.yaml", ".github/"]
orchestrator:
  processes: 4
  poll_seconds: 2
  lease_seconds: 120
  heartbeat_seconds: 30
  max_crashes: 3
  builders_per_run: 2
limits:
  rounds_per_origin: 3
  rounds_total: 6
  invalid_output_retries: 2
  agent_timeout_seconds: 1800
  container_timeout_seconds: 900
agent:
  provider: null               # tên một adapter, owner chọn ở T11. null: chỉ chạy được với FakeRunner
  image: pdlc-agent:dev
  models: {strong: null, standard: null}          # tên model của nhà cung cấp
  auth_env: []                 # tên biến môi trường được chuyển vào container agent
  prices: null                 # {strong: {input_per_mtok, cached_input_per_mtok, output_per_mtok}, standard: {...}}
                               # cần khi CLI không tự báo chi phí
budget:
  run_cap_usd: 20
  audit_cap_usd: 10            # cho mỗi snapshot
  per_call_usd:                # số giữ chỗ cho một lần gọi
    rule-auditor: 1.0
    process-analyst: 3.0
    test-designer: 1.5
    solution-architect: 2.5
    builder: 2.0
    ui-test-author: 1.5
    code-reviewer: 2.5
    failure-triager: 1.5
require_human_pr_approval: false
```

Các số trong `budget` và `max_turns` là ước lượng ban đầu, chỉnh sau run thật đầu tiên.

### Sản phẩm gồm nhiều repo

Repo sản phẩm thật nằm ở đâu cũng được, không cần đặt trong `AutonomousAILearning/`. Orchestrator tự lấy về `var/mirrors/`. Ví dụ hai repo:

```yaml
repos:
  - {name: supplier-api, url: "https://github.com/acme/supplier-api.git", github_repo: acme/supplier-api, main_branch: main, depends_on: []}
  - {name: invoice-app, url: "https://github.com/acme/invoice-app.git", github_repo: acme/invoice-app, main_branch: main, depends_on: [supplier-api]}
```

`load_config` từ chối khi:
- `name` không khớp `^[a-z0-9][a-z0-9-]{0,49}$`, hoặc trùng nhau.
- `depends_on` có tên lạ, trỏ tới chính nó, hoặc tạo vòng.
- `url` có phần đăng nhập (`https://user:pass@...`).

`merge_order(cfg) -> list[str]`: repo được phụ thuộc đứng trước. Các repo ngang hàng xếp theo tên.

Giới hạn của bản này:
- Repo nối với nhau bằng HTTP API. Chưa hỗ trợ thư viện dùng chung phát hành thành package.
- Mỗi repo có database riêng, hoặc không có. Hai repo không dùng chung database.
- Mọi repo chạy được bằng `uv` và Python, database là SQLite. Ngôn ngữ hay database khác cần đổi image `pdlc-runner`, `pdlc-agent`, phần đọc database trong `uicheck.py`, và `commands` của `builder`.

## Biến môi trường (`.env`, không commit)

| Biến | Dùng cho | Ai điền |
|---|---|---|
| `PDLC_DB_PASSWORD`, `PDLC_DATABASE_URL` | Kết nối Postgres | `pdlc init-env` tạo ngẫu nhiên |
| `PDLC_OWNER_TOKEN` | Đăng nhập trang owner | `pdlc init-env` tạo ngẫu nhiên. Owner mở `.env` để lấy |
| Các biến nêu trong `agent.auth_env` | Đăng nhập của agent CLI | Owner tự điền |

App build không được hỏi, in ra, ghi log hay commit giá trị của các biến này. `.env.example` chỉ có tên biến.

`load_config` tự đọc `pdlc/.env` (mỗi dòng `TÊN=giá trị`, bỏ dòng trống và dòng `#`). Biến đã có trong môi trường được ưu tiên.

**Mật khẩu Postgres phải ngẫu nhiên, không có giá trị mặc định.** Container của agent tới được cổng Postgres trên máy chủ qua `host.docker.internal`. Mật khẩu đoán được thì agent sửa thẳng được database, kể cả tự duyệt AC.

## Lệnh

| Lệnh | Việc |
|---|---|
| `uv run pdlc init-env` | Tạo `.env` với mật khẩu Postgres và owner token ngẫu nhiên. Đã có biến nào thì giữ nguyên biến đó. Không in giá trị |
| `uv run pdlc migrate` | Chạy migration còn thiếu |
| `uv run pdlc ingest [--dir PATH]` | Nạp WI, tạo snapshot |
| `uv run pdlc serve` | Chạy hai API |
| `uv run pdlc orchestrate` | Chạy `orchestrator.processes` tiến trình |
| `uv run pdlc score --run RUN_ID [--trigger PATH]` | So kết quả với `answer-key/` |

## Quy ước code

- Hàm công khai có type hint đầy đủ. `ruff check` và `ruff format --check` phải đạt.
- Thời gian lưu ở UTC, hiển thị theo `Asia/Ho_Chi_Minh`.
- Đọc và ghi file luôn dùng `encoding="utf-8"`, `newline="\n"`.
- Chạy lệnh ngoài bằng danh sách tham số, `shell=False`, luôn có timeout.
- Lỗi nghiệp vụ dùng lớp trong `errors.py`: `PdlcError(code: str, message: str, details: dict | None = None)`. Lớp con: `NotFound`, `Conflict`, `Invalid`, `Forbidden`, `StaleAttempt`, `InfraError`.
- Log dạng JSON một dòng, có `run_id`, `task_id`, `attempt_no` khi có.
