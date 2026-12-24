# T17: Thao tác Git an toàn

**Ưu tiên:** P0 · **Phụ thuộc:** T08, T09, T16 · **Đọc:** contract 07 (mục "Git")

## Mục tiêu
Lấy code cho agent, kiểm tra agent chỉ sửa file được phép, và gộp vào branch của run.

## File
- Tạo: `src/pdlc/gitops.py`, `tests/test_gitops.py`

## Interface tạo ra
```python
class Repo:
    def __init__(self, cfg: Config, name: str): ...                         # một đối tượng cho mỗi repo sản phẩm
    def ensure_mirror(self) -> None
    def main_sha(self, *, fetch: bool = True) -> str
    def reset_run_branch(self, conn, run_id: str) -> str                    # lấy main mới nhất, trả base_sha
    def checkout(self, sha: str, ws: Path, *, writable: bool) -> None       # tạo repos/<name>/, và gitdir/ khi writable
    def collect_changes(self, ws: Path, owned_files: list[str], protected_paths: list[str]) -> list[str]
    def integrate(self, conn, *, run_id, task_id, attempt_no, ws: Path, files: list[str], subject: str) -> str
    def diff(self, base_sha: str, head_sha: str) -> bytes
    def merge_main(self, conn, run_id: str) -> MergeResult                  # Clean(head_sha) | Conflict(files)
    def tree_sha(self, commit: str) -> str
    def show(self, sha: str, path: str) -> bytes | None

def open_repos(cfg: Config) -> dict[str, Repo]
def reset_run_branches(conn, repos: dict[str, Repo], run_id: str) -> None    # mọi repo, một transaction
def commit_set(repos: dict[str, Repo], commits: dict[str, str]) -> str       # contract 07
```

## Yêu cầu
1. Mọi lệnh Git chạy với `-c core.autocrlf=false -c core.hooksPath=<thư mục rỗng> -c protocol.file.allow=always`, và biến môi trường `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_NOSYSTEM` để cấu hình máy không ảnh hưởng. Đăng nhập GitHub theo contract 07.
2. `integrate` chạy trong transaction của caller, cập nhật `run_repos.head_sha` và xóa `verified_head_sha` trong transaction đó. Ref của branch chỉ là bản sao của `head_sha`.
3. Commit có tác giả `pdlc-orchestrator <pdlc@localhost>`, không dùng danh tính của owner.

## AC
- **AC1.** Agent sửa file ngoài `owned_files`, tạo file mới ngoài danh sách, xóa file, hoặc sửa `.pdlc.yaml`: `ScopeViolation` nêu đủ đường dẫn. → `test_scope_violations`
- **AC2.** Agent tự commit, đổi `.git/config`, hoặc thêm hook trong `repos/<name>/.git`: `collect_changes` vẫn thấy đúng thay đổi, và hook không chạy trên máy chủ. → `test_agent_git_dir_is_untrusted`
- **AC3.** Đổi tên file được báo thành một xóa và một thêm, cả hai đều phải được phép. → `test_rename_checked_both_sides`
- **AC4.** Symlink bị từ chối. → `test_symlink_rejected`
- **AC5.** Hai task cùng gốc, khác file, gộp theo thứ tự bất kỳ: `head_sha` cuối chứa cả hai. → `test_parallel_integration`
- **AC6.** Transaction bị rollback sau khi tạo commit: `head_sha` không đổi, lần gộp sau vẫn đúng. → `test_rollback_leaves_no_trace`
- **AC7.** Workspace không thấy branch khác, gồm cả `evidence`. → `test_clone_is_single_branch`
- **AC8.** File có tên tiếng Việt hoặc khoảng trắng được xử lý đúng. → `test_unicode_paths`
- **AC9.** `merge_main` có xung đột trả danh sách file, và `run_repos` không đổi. → `test_merge_conflict_reported`
- **AC10.** Hai builder ở hai repo của cùng run: mỗi commit vào đúng repo, `head_sha` của repo kia không đổi. → `test_integrate_two_repos`
- **AC11.** `commit_set` giữ nguyên sau squash merge, và đổi khi nội dung của một repo bất kỳ đổi. → `test_commit_set_uses_trees`
- **AC12.** Repo chỉ đọc trong workspace không có `.git`. → `test_read_only_repo_has_no_git`

## Kiểm tra
`uv run pytest tests/test_gitops.py -q` (phải đạt trên Windows)

## Không làm
Không thao tác trực tiếp trong thư mục `invoice-app/` của owner.
