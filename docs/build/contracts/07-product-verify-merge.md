# Contract 07: Repo sản phẩm, kiểm tra, merge

## Nhiều repo trong một run

- Mọi run ghim commit của **mọi** repo trong `product.repos`, bảng `run_repos`. Phần lớn run chỉ sửa một vài repo, các repo còn lại chạy ở `main` để test cùng.
- Repo **có thay đổi** khi `head_sha <> base_sha`. Chỉ các repo này được chạy `check_code` và có PR.
- `commit_set(commits) -> str` = sha256 của các dòng `<repo>:<tree sha của commit>`, sắp theo tên repo. Dùng tree nên squash merge không làm đổi giá trị. Bằng chứng, review và duyệt PR gắn với `commit_set`, không gắn với commit của một repo.

**Tương thích ngược.** Các PR được merge lần lượt, nên có lúc `main` của repo cung cấp API đã mới mà `main` của repo gọi API còn cũ. Endpoint mà repo khác đang gọi vì vậy không được bỏ, đổi tên trường, đổi nghĩa, hay thêm trường bắt buộc vào request. Chỉ thêm mới. Phần cũ được bỏ ở một run sau, khi không còn repo nào gọi. Ba lớp giữ quy tắc này: `solution-architect` thiết kế theo nó, `check_ui` chạy thử trạng thái merge dở, `code-reviewer` coi vi phạm là `blocker`.

## `.pdlc.yaml` ở gốc mỗi repo sản phẩm

```yaml
install: ["uv", "sync", "--frozen"]
lint: ["uv", "run", "ruff", "check", "."]
unit_test: ["uv", "run", "pytest", "-q"]
init_db: ["uv", "run", "python", "-m", "invoice_app.db", "init"]
start: ["uv", "run", "uvicorn", "invoice_app.main:app", "--host", "127.0.0.1", "--port", "{port}"]
health_path: /health
database: {kind: sqlite, path_env: INVOICE_DB}   # null nếu repo không có database
service_env: {}                # repo mà app này gọi -> biến môi trường nhận địa chỉ của nó
```

Ví dụ `service_env: {supplier-api: SUPPLIER_API_URL}`: runner đặt `SUPPLIER_API_URL=http://127.0.0.1:<cổng của supplier-api>`. Các khóa phải trùng đúng với `depends_on` của repo trong `config.yaml`, sai thì dừng với thông báo nêu tên repo. `database` là `null` thì `init_db` cũng phải là `null`.

Mỗi repo có file riêng, đọc từ `base_sha` của repo đó, không đọc từ code của agent, để agent không đổi được cách kiểm tra. File này thuộc `protected_paths`.

## Git (`gitops.py`)

- `var/mirrors/<repo>.git`: bản bare của từng repo, `origin` là `url` trong `config.yaml`.
- Git tới GitHub đăng nhập bằng `gh`: thêm `-c credential.helper= -c "credential.helper=!gh auth git-credential"` cho `fetch` và `push`. Cần nêu rõ vì cấu hình Git của máy bị tắt (T17).
- Branch của run: `run/<run_id>`, cùng tên ở mọi repo. `run_repos.head_sha` là giá trị chuẩn. Trước mỗi thao tác, đặt lại ref của branch theo `head_sha`.
- Workspace lấy bằng `git clone --no-hardlinks --single-branch --no-tags --branch run/<run_id>`. Bắt buộc `--single-branch`: branch `evidence` chứa kết quả của test case ẩn.
- Repo chỉ đọc: clone rồi xóa `.git`.
- Repo được ghi: chuyển `.git` thật sang `gitdir/`, tạo một `.git` mới trong `repos/<repo>/` chỉ có một commit gốc. Agent xem diff được, còn orchestrator luôn so bằng `git --git-dir=<ws>/gitdir --work-tree=<ws>/repos/<repo>`. Agent có sửa hook hay config trong `.git` của nó thì cũng không tác động tới máy chủ.

`collect_changes(ws, owned_files, protected_paths) -> list[str]`:
- Lấy danh sách file đổi bằng `status --porcelain=v1 -z --untracked-files=all --no-renames`.
- Có file ngoài `owned_files` hoặc thuộc `protected_paths`: `ScopeViolation(paths)`. Tính là đầu ra không hợp lệ.
- Có symlink, submodule, hoặc file lớn hơn 1 MB: `ScopeViolation`.
- Không có thay đổi nào: `EmptyChange`. Tính là đầu ra không hợp lệ, trừ khi task có feedback và lý do nằm trong `result.json`.

`integrate(run_id, task_id, attempt_no, ws, files) -> new_head_sha`: giữ khóa advisory của run, tạo commit trên `head_sha` hiện tại của repo mà task sở hữu, đặt `verified_head_sha = NULL`, message:

```
<design_task_id>: <goal>

Run: <run_id>
Task-Attempt: <task_id>/<attempt_no>
```

Hai builder chạy song song: task xong sau được áp lên `head_sha` mới. Vì `owned_files` không trùng nhau nên không xung đột. Nếu vẫn xung đột thì đó là lỗi của orchestrator, ném `InfraError`.

## Container kiểm tra (`pdlc-runner`)

Dựa trên image Playwright cho Python, có `uv`. Code sản phẩm và script UI đều do agent viết, nên chỉ chạy trong container này:

- `--network none` khi chạy lint, unit test và test UI. Riêng bước `install` có mạng, kết quả nằm trong một volume riêng cho mỗi repo và mỗi hash của `uv.lock`.
- Các lệnh sau `install` chạy với `UV_OFFLINE=1` và `UV_NO_SYNC=1`.
- Không có `.env`, token, hay kết quả đúng của test case.
- Quá `container_timeout_seconds` thì bị dừng.

## `check_code`

1. So `ac_hash` và `cases_hash` của artifact với bản đã duyệt.
2. Với từng repo có thay đổi: checkout `head_sha`, chạy `install`, `lint`, `unit_test`. Một repo không đạt thì vẫn chạy các repo còn lại.
3. Đạt khi mọi lệnh của mọi repo đó có exit code 0. `install` lỗi là lỗi hạ tầng, trừ khi `pyproject.toml` đã đổi so với `base_sha`.

## `check_ui`

Orchestrator chuẩn bị `/work/in/`:
- `cases.json`: `[{"case_ref", "ac_id", "setup", "action", "script"}]`. **Không có kết quả đúng.**
- `field_map.json`, `ui/<run_id>/<ac_id>.py`, `product.json` (`.pdlc.yaml` và `depends_on` của mọi repo).
- Mã nguồn của mọi repo, ở `head_sha`.
- Gồm ca hiện, ca ẩn của run này và mọi ca hồi quy còn hiệu lực, trừ ca nằm trong `replaced_test_cases`. Ca hồi quy dùng script và `field_map` của run đã tạo ra nó.

`uicheck.py` làm cho từng ca, tuần tự:
1. Với mỗi repo có database: tạo file trống, chạy `init_db`. Chèn `setup` vào đúng repo và bảng theo `field_map` (cộng `defaults`), dùng câu lệnh có tham số.
2. Khởi động app của mọi repo, repo được phụ thuộc trước, mỗi app một cổng trống và một môi trường thư viện riêng. Đặt các biến trong `service_env`. Chờ `health_path` của từng app tối đa 30 giây.
3. Mở context mới: `1280x800`, `locale=vi-VN`, `timezone_id=Asia/Ho_Chi_Minh`, `reduced_motion=reduce`, timeout mỗi thao tác 10 giây.
4. Gọi `run(page, action, shot, url)`. `shot(step)` chụp cả trang, tên file `<ca>-<số thứ tự>-<step>.png`. Script lỗi thì chụp thêm `error`.
5. Đọc mọi dòng của các bảng trong `field_map.entities`.
6. Tắt mọi app, xóa mọi database.

Ghi `/work/out/results.json`: `[{"case_ref", "screen": {...} | null, "tables": {"invoice-app": {"invoices": [{...}]}}, "shots": [...], "error": null | "...", "app_log_tail": {"invoice-app": "..."}}]`.

**So kết quả nằm ở orchestrator (`compare.py`), ngoài container**, để code của agent không thể tự báo đạt:

- Chuỗi: NFC, `strip`, gộp khoảng trắng liền nhau, phân biệt hoa thường. Số nguyên và boolean: đúng kiểu, đúng giá trị. SQLite lưu boolean là `0` hoặc `1`, chấp nhận khi giá trị đúng là boolean.
- `match` phải tìm được đúng một dòng khi `exists: true`, không dòng nào khi `exists: false`. Nhiều hơn một dòng là không đạt.
- `expected_screen`: mọi trường phải có trong kết quả và bằng nhau. Trường thừa bị bỏ qua.
- Ca có `error` là không đạt cả hai lớp.

Bước này đạt khi: mọi ca có kết quả, `data_ok` và `screen_ok` đều đúng, mỗi ca có ảnh `before` và `after` mở được. Thiếu ca trong `results.json` là lỗi hạ tầng.

**Chạy thử trạng thái merge dở (T31).** Khi có từ hai repo thay đổi trở lên: xếp chúng theo `merge_position`, rồi với mỗi repo trừ repo cuối, dựng bộ commit gồm các repo tới vị trí đó ở `head_sha` và các repo còn lại ở `base_sha`. Chạy mọi ca hồi quy còn hiệu lực trên bộ đó, trừ ca trong `replaced_test_cases`. Ca không đạt làm cả bước không đạt. Bằng chứng ghi với `stage = "after:<repo>"`. Bộ hồi quy còn ít ca thì lớp này yếu, khi đó chỉ còn architect và reviewer giữ quy tắc tương thích ngược.

Đạt thì ghi `verified_head_sha = head_sha` cho **mọi** repo. Ảnh lưu ở `var/evidence/<run_id>/<commit_set>/`.

## Giữ kín test case ẩn (`hidden_guard.py`)

`find_leaks(text, hidden_cases, visible_cases, spec) -> list[str]`: lấy mọi giá trị trong `input` và kết quả đúng của ca ẩn, giữ lại chuỗi từ 4 ký tự và số từ 3 chữ số không xuất hiện trong ca hiện hay trong spec, rồi tìm trong `text`. Với số, tìm cả dạng có dấu chấm hoặc dấu phẩy ngăn cách hàng nghìn.

Áp dụng cho: `triage.feedback`, `review.findings`, và mọi `feedback.json` gửi tới `solution-architect`, `builder`, `ui-test-author`. Có rò rỉ thì đầu ra không hợp lệ, agent phải viết lại. Thông báo lỗi chỉ nêu tên trường, không nhắc lại giá trị.

## Pull request (`forge.py`)

```python
class Forge(Protocol):                                                      # một đối tượng cho mỗi repo
    def fetch(self) -> str: ...                                             # trả main sha
    def push_branch(self, branch: str, sha: str) -> None: ...
    def publish_evidence(self, run_id: str, commit_set: str, files: list[Path]) -> dict[str, str]: ...  # tên file -> URL
    def upsert_pr(self, branch: str, title: str, body: str) -> tuple[int, str]: ...
    def pr_state(self, number: int) -> PrState: ...                         # state, head_sha, merge_sha, blocked_reason
    def close_pr(self, number: int, comment: str) -> None: ...              # đóng PR, không xóa branch
    def merge(self, number: int, head_sha: str) -> str: ...                 # trả merge sha
```

- `GitHubForge` dùng `git` và `gh`. `LocalForge` dùng repo bare ở local, cho test tự động.
- `push_branch` dùng `--force-with-lease`, và chỉ với branch `run/*`. Không bao giờ force push `main` hay `evidence`.
- Ảnh nằm ở branch `evidence` (orphan), đường dẫn `<run_id>/<commit_set>/<file>`. Mỗi repo chỉ nhận ảnh của các AC có mặt trong PR của nó, để người xem không cần quyền vào repo khác. URL: `https://github.com/<repo>/blob/evidence/<đường dẫn>?raw=true`.

Mỗi repo có thay đổi có một PR. Bảng bằng chứng gồm các AC có design task ở repo đó. Tạo mọi PR trước, rồi cập nhật lại nội dung để PR nào cũng có link tới các PR còn lại.

Nội dung PR, tạo bằng code:

```
## <spec.title>
<review.pr_summary>

### PR cùng thay đổi này, theo thứ tự merge       (bỏ mục này khi chỉ có một repo)
1. <owner/name>#<số>: <đã merge | chờ merge>

### Bằng chứng (<repo> <sha ngắn>, ...)
| AC | Rule gốc | Test case | Dữ liệu | Màn hình | Ảnh |

### Ghi chú nhỏ từ reviewer
### Ngoài phạm vi
Run: <run_id>
```

Ký tự `|`, xuống dòng và HTML trong nội dung của agent phải được thoát.

## Bước `merge`

Chỉ run đứng đầu `merge_queue` được chạy. Run giữ chỗ này trong lúc kiểm tra lại, nên không bị run khác chen vào mãi.

1. **Đối chiếu.** Với mỗi `run_prs` đang `open`, hỏi `pr_state`. `MERGED` thì ghi nhận như ở bước 8. Đây là trường hợp crash ngay sau khi merge. PR bị người khác đóng thì dừng run, `infra`, báo cáo nêu link PR. Không còn repo nào có thay đổi thì sang bước 9.
2. **Rule.** Nạp lại WI. So version trong snapshot mới của mọi rule mà spec trích. Có rule đổi, biến mất, hoặc vừa có thêm cờ `outdated`: `rule_changed`. Chờ snapshot `ready` bằng `task_deps` của `analyze` vào các task `audit_rules`.
3. So `ac_hash` và `cases_hash`.
4. **`main` mới.** `fetch` mọi repo. Repo nào có `main` khác `base_sha` thì gộp `main` vào branch của run. Gộp xong đặt `base_sha = main`, `verified_head_sha = NULL`. Repo không có thay đổi thì `head_sha = main`.
   - Có repo xung đột: với mỗi repo đó, tạo task `build` với `design_task_id = "D-99"`, `repo`, `owned_files` là các file xung đột, `feedback.source = merge_conflict`. File trong workspace có sẵn dấu xung đột. `after_verify = 'review'`, rời `merge_queue`. Tính một vòng `code`, dù có mấy repo.
   - Không xung đột, và có repo `verified_head_sha IS NULL`: `after_verify = 'merge'`, tạo `check_code`, task `merge` hiện tại `succeeded` với `result.outcome = "reverify"`. Giữ chỗ trong `merge_queue`.
5. Mọi repo phải có `head_sha = verified_head_sha`. Khác thì `InfraError`.
6. PR đang `open` ở repo không còn thay đổi (do thiết kế lại): `close_pr`, đặt `run_prs.status = 'closed'`, event `pr_closed`. Với mọi repo có thay đổi: `push_branch`, `publish_evidence`, `upsert_pr`. Nếu `require_human_pr_approval`: chờ owner duyệt đúng `commit_set` này.
7. **Tất cả đạt mới merge.** Hỏi `pr_state` của mọi PR đang `open`. Có PR sai `head_sha`, hoặc bị GitHub chặn (`blocked_reason`, ví dụ quy tắc bảo vệ branch): dừng run, `infra`, chưa merge PR nào. GitHub đang tính trạng thái thì chờ tối đa 60 giây.
8. **Merge lần lượt** theo `merge_position`. Trước mỗi PR: `fetch` mọi repo, có `main` nào khác `base_sha` thì quay lại bước 4. Không thì `merge(number, head_sha)`, dùng `gh pr merge --squash --match-head-commit <head_sha>`. Ngay sau đó, trong một transaction riêng cho repo này:
   - `run_prs`: `merged`, `merged_sha`. Event `repo_merged`.
   - `run_repos`: `base_sha = head_sha = merged_sha`.
   - Tree của `merged_sha` bằng tree của commit đã kiểm tra: `verified_head_sha = merged_sha`. Khác nhau (có người đẩy thẳng lên `main` đúng lúc đó): `verified_head_sha = NULL`, event `merge_tree_mismatch`, cảnh báo trên trang run. Còn repo chưa merge thì quay lại bước 4 để kiểm tra lại.
9. Khi không còn repo nào có thay đổi, trong một transaction: `merged`, thêm test case của run vào `regression_cases`, đánh dấu các ca bị thay, rời `merge_queue`.

Hàng đợi là chung cho cả sản phẩm, không chia theo repo, vì test chạy mọi repo cùng nhau.
