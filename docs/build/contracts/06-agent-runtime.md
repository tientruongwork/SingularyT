# Contract 06: Chạy một agent

## Giao diện (`agents/runner.py`)

```python
@dataclass(frozen=True)
class AgentJob:
    role: str                 # tên file trong prompts/
    workspace: Path           # thư mục trên máy chủ, chứa in/ out/ và có thể có repos/
    repos: list[str]          # repo được mount, rỗng nếu không cần
    write_repo: str | None    # repo duy nhất được ghi, phải nằm trong repos
    max_budget_usd: Decimal
    timeout_seconds: int
    container_name: str       # pdlc-<task_id>-<attempt_no>
    env: dict[str, str]       # PDLC_KB_URL, PDLC_KB_TOKEN nếu role được dùng kb

@dataclass(frozen=True)
class AgentResult:
    outcome: AgentOutcome | None   # nội dung out/result.json, None nếu thiếu hoặc sai
    outcome_error: str | None
    cost_usd: Decimal | None       # None nếu không biết
    turns: int | None
    usage: dict[str, int] | None   # input_tokens, cached_input_tokens, output_tokens nếu CLI báo

class AgentRunner(Protocol):
    def run(self, job: AgentJob) -> AgentResult: ...   # InfraError khi container hoặc CLI lỗi
    def kill(self, container_name: str) -> None: ...   # gọi nhiều lần vẫn an toàn
```

Orchestrator chỉ biết `AgentRunner`. Hệ thống không gắn với một nhà cung cấp nào: đổi agent CLI nghĩa là viết thêm một adapter, không sửa orchestrator, contract hay prompt.

## Workspace

`var/work/<task_id>-<attempt_no>/`, tạo mới cho mỗi lần chạy, xóa sau khi task kết thúc thành công. Lần lỗi được giữ lại 7 ngày để điều tra.

```
in/      mount vào /work/in, chỉ đọc
out/     mount vào /work/out, đọc và ghi
repos/<repo>/   mount vào /work/repos/<repo>, luôn :ro trừ write_repo
gitdir/  KHÔNG mount. Bản .git sạch của write_repo để orchestrator so thay đổi
```

Orchestrator ghi `in/_agent.md` = `prompts/_shared.md` + dòng trống + phần thân của `prompts/<role>.md` (bỏ frontmatter).

Với mỗi file có schema trong `outputs` của role, và với `result.json`, orchestrator ghi vào `in/_schema/<tên file>/`:
- `schema.json`: JSON Schema, tạo từ model Pydantic.
- `example.yaml` hoặc `example.json`: một ví dụ hợp lệ, lấy từ contract 04.
- `rules.md`: các mục "Kiểm tra thêm" của file đó trong contract 04.

Thiếu các file này thì agent phải đoán cấu trúc, và gần như chắc chắn sai schema. `_agent.md` và `_schema/` không tính vào danh sách `inputs`.

Không bao giờ đưa vào workspace: `answer-key/`, `.env`, `pdlc-artifacts/` nguyên thư mục, `config.yaml`, hay test case ẩn cho role không được phép.

## Đầu vào của từng role

| Role | File trong `in/` | `repos/` | Token KB |
|---|---|---|---|
| `rule-auditor` | `changed_rules.json`; khi có: `feedback.json` | Không | `search` |
| `process-analyst` | `need.md`; khi có: `feedback.json`, `previous_spec.yaml`, `regression_cases.yaml` | Không | `search` |
| `test-designer` | `spec.yaml`; khi có: `feedback.json`, `previous_test_cases.yaml` | Không | `cited` |
| `solution-architect` | `spec.yaml`, `visible_test_cases.yaml`, `case_fields.json`; khi có: `feedback.json`, `previous_design.yaml` | Đọc mọi repo, ở `base_sha` | `cited` |
| `builder` | `task.json`, `design.yaml`, `acceptance_criteria.yaml`, `visible_test_cases.yaml`; khi có: `feedback.json` | Ghi repo của task, đọc các repo liền kề, ở `head_sha` | Không |
| `ui-test-author` | `design.yaml`, `acceptance_criteria.yaml`, `visible_test_cases.yaml`, `case_fields.json`; khi có: `feedback.json`, `previous_ui/` | Không | Không |
| `code-reviewer` | `diff.patch`, `spec.yaml`, `design.yaml`, `test_cases.yaml`, `check_results.json`, `evidence/`; khi có: `feedback.json` | Đọc mọi repo, ở `head_sha` | Không |
| `failure-triager` | `failure.json`, `spec.yaml`, `design.yaml`, `test_cases.yaml`, `evidence/`, `previous_failures.json`; khi có: `feedback.json` | Đọc mọi repo, ở `head_sha` | `cited` |

- Repo liền kề của một repo: các repo trong `depends_on` của nó, và các repo có `depends_on` tới nó.
- `product.json`: `{"repos": [{"name", "depends_on"}]}`, tạo từ `config.yaml`. Có trong `in/` của mọi role được mount `repos/`, và của `ui-test-author`.
- `diff.patch` ghép diff của mọi repo có thay đổi. Đường dẫn trong diff có tiền tố là tên repo: `a/<repo>/...`, `b/<repo>/...`.
- Với `rule-auditor`, `code-reviewer` và `failure-triager`, `feedback.json` chỉ có khi lần chạy trước cho đầu ra không hợp lệ (`source = validation`).
- `cited_refs` = mọi `RuleRef` trong `spec.yaml`.
- `design.yaml` có thể chưa có khi triage một lỗi của bước `design`. Khi đó ghi file chứa `null`, và báo trong `failure.json`.
- `visible_test_cases.yaml` lọc bằng code từ `test_cases.yaml`. Không ghi số ca bị lọc.
- `check_results.json`: `{"repos": {"invoice-app": {"lint": {...}, "unit_test": {...}}}, "cases": [{"stage", "case_ref", "ac_id", "data_ok", "screen_ok", "mismatches", "shots"}]}`.
- `failure.json`: `{"step", "summary", "log_tail", "blocked": AgentOutcome | null, "cases": [...], "findings": [...]}`. `log_tail` tối đa 20.000 ký tự cuối.
- `previous_failures.json`: `[{"step", "origin", "design_task_id", "repo", "ac_ids", "feedback", "created_at"}]` của `revision` hiện tại.

## Chạy bằng agent CLI (`CliRunner` và adapter)

`CliRunner` lo phần chung: container, mount, timeout, đọc `out/result.json`. Adapter chỉ lo phần riêng của từng CLI.

```python
class CliAdapter(Protocol):
    name: str
    def command(self, job: AgentJob, definition: AgentDefinition, model: str) -> list[str]: ...
    def parse(self, stdout: str, stderr: str, exit_code: int) -> CliReport: ...

@dataclass(frozen=True)
class CliReport:
    status: Literal["ok", "limit", "auth", "quota", "error"]   # limit: hết lượt hoặc hết ngân sách trong CLI
    message: str
    cost_usd: Decimal | None
    turns: int | None
    usage: dict[str, int] | None
```

Lệnh chung:

```
docker run --rm --name <container_name> --network bridge
  --memory 4g --cpus 2 --pids-limit 512
  -v <ws>/in:/work/in:ro -v <ws>/out:/work/out [-v <ws>/repos/<repo>:/work/repos/<repo>[:ro] cho mỗi repo]
  -w /work --env-file <file tạm, quyền chỉ chủ sở hữu>
  <agent.image>
  <lệnh của adapter>
```

Câu lệnh giao cho agent, giống nhau với mọi CLI:

```
Đọc /work/in/_agent.md trước. Đó là định nghĩa vai trò của bạn, làm đúng theo nó. Đầu vào ở /work/in, kết quả ghi vào /work/out.
```

CLI có cờ nạp system prompt từ file thì adapter dùng cờ đó cho `_agent.md`.

### Một CLI dùng được phải đáp ứng

| Yêu cầu | Bắt buộc | Khi CLI không có |
|---|---|---|
| Chạy một lần, không hỏi lại, rồi thoát | Có | Không dùng được |
| Tự đọc, ghi file và chạy lệnh trong container mà không chờ người bấm đồng ý | Có | Không dùng được |
| Chọn được model bằng tham số | Có | Không dùng được |
| Đăng nhập bằng biến môi trường, không cần trình duyệt | Có | Không dùng được |
| Tắt được MCP, hoặc mặc định không có MCP | Có | Không dùng được |
| Không tự nạp cấu hình hay file chỉ dẫn nằm trong `repos/` | Có | Đặt thư mục làm việc ở `/work`, kiểm tra bằng test live |
| Mở được file ảnh | Có, cho `code-reviewer` và `failure-triager` | Đính ảnh bằng tham số của CLI, nếu có |
| Báo chi phí hoặc số token | Không | Có token: tính theo `agent.prices`. Không có cả hai: tính bằng số đã giữ chỗ |
| Giới hạn số lượt hoặc chi phí | Không | Chỉ dùng `timeout_seconds` |
| Giới hạn công cụ và lệnh theo danh sách | Không | Bỏ qua, xem dưới |

### Quyền không dựa vào CLI

Mọi giới hạn quan trọng nằm ngoài CLI, để đổi CLI không làm yếu hệ thống:

- File không được xem thì không có trong workspace. Repo không được sửa thì mount `:ro`.
- Sửa ngoài `owned_files` thì `collect_changes` từ chối.
- Quyền tra cứu KB do server kiểm tra theo token.
- Owner API cần đăng nhập. Container không có `docker`, `gh` hay token GitHub.

`tools` và `commands` trong frontmatter là mô tả trung lập: `read`, `search`, `write`, `edit`, `shell`. Adapter chuyển chúng thành cờ của CLI khi CLI hỗ trợ, như một lớp phụ.

Container là lớp cách ly, nên adapter được phép tắt sandbox và phần hỏi quyền của chính CLI. Chỉ làm vậy bên trong container, không bao giờ trên máy chủ.

### Cờ đã đối chiếu của hai CLI

Dùng làm điểm bắt đầu. Cả hai mới được đối chiếu với `--help`, chưa chạy thật. CLI đổi nhanh, nên luôn xem lại `--help` của version sẽ ghim.

| Việc | Codex CLI 0.180.0 | Claude Code 2.1.346 |
|---|---|---|
| Chạy một lần | `codex exec "<câu lệnh>"` | `claude -p "<câu lệnh>"` |
| Model | `-m <model>` | `--model <model>` |
| Không hỏi quyền, trong container | `--dangerously-bypass-approvals-and-sandbox` | `--permission-mode` cùng `--allowedTools` |
| Thư mục làm việc | `-C /work --skip-git-repo-check` | Theo thư mục hiện tại |
| Không giữ phiên | `--ephemeral` | `--no-session-persistence` |
| Bỏ cấu hình riêng | `--ignore-user-config --ignore-rules` | `--setting-sources user --strict-mcp-config` |
| Kết quả máy đọc được | `--json` (JSONL) | `--output-format json` |
| Giới hạn chi phí | Không có cờ | `--max-budget-usd` |
| System prompt từ file | Không có cờ | `--append-system-prompt-file` |
| Ảnh | `-i <file>` | Agent tự mở file |

CLI khác, gồm Cursor: làm theo bảng yêu cầu ở trên và tài liệu hiện hành của CLI đó.

### Quy tắc của `CliRunner`

- `status = "limit"`: trả `AgentResult` với `outcome = None`, `outcome_error` nêu lý do. Tính là đầu ra không hợp lệ.
- `auth`, `quota`, `error`: `InfraError`, thông báo giữ nguyên loại lỗi.
- `ok`: `outcome` đọc từ `out/result.json`, không đọc từ lời kết của CLI.
- Quá `timeout_seconds`: `kill`, rồi `InfraError`.
- File env tạm bị xóa ngay sau khi container khởi động xong hoặc lỗi. Token không bao giờ nằm trong tham số lệnh.
- Trong image, người dùng không phải root. Version CLI được ghim trong Dockerfile. Nâng version thì chạy lại test của T11.
- Image đặt `UV_PROJECT_ENVIRONMENT=/tmp/venv` để thư viện không nằm trong `repos/`.
- `host.docker.internal` tới được dịch vụ nghe ở `127.0.0.1` trên Docker Desktop. Trên Linux thuần phải đổi `kb_api.host` sang địa chỉ của Docker bridge.

## Trình tự cho một task có agent (`run_agent_step`)

1. `reserve` ngân sách. Không đủ thì dừng run.
2. Tạo token KB nếu cần, sống bằng timeout cộng 5 phút.
3. Tạo workspace, ghi đầu vào, gọi `runner.run`. Luồng heartbeat chạy song song. `heartbeat` trả `False` thì `kill` và bỏ kết quả.
4. `settle` chi phí.
5. `outcome` là `None`: đầu ra không hợp lệ. `blocked`: xử lý theo contract 05.
6. `done`: đọc file đầu ra, kiểm tra schema và các kiểm tra thêm ở contract 04.
7. Ghi artifact, rồi `finish` cùng `on_task_finished` trong một transaction.

Bước 7 ghi Git trước database. Nếu crash ở giữa, lần chạy lại sẽ ghi đè file artifact. Không có trạng thái nào được suy ra từ việc file tồn tại.

## `FakeRunner`

Nhận `dict[role, list[Callable[[AgentJob], AgentResult]]]`, mỗi lần gọi lấy phần tử kế tiếp. Hết phần tử thì ném `AssertionError`. Có sẵn hàm `write_output(job, {tên file: nội dung})`. Mọi test tự động dùng lớp này, không gọi model thật.
