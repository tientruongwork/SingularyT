# T20: Kiểm tra code trong container

**Ưu tiên:** P0 · **Phụ thuộc:** T19 · **Đọc:** contract 07 (mục "Container kiểm tra", "check_code")

## Mục tiêu
Chạy lint và unit test của sản phẩm một cách tách biệt.

## File
- Sửa: `src/pdlc/cli.py` (gọi `kill_orphans`)
- Tạo: `docker/runner.Dockerfile`, `src/pdlc/verify/{container,checks}.py`, `src/pdlc/orchestrator/steps/check_code.py`, `tests/verify/test_checks.py`

## Interface tạo ra
```python
# container.py
@dataclass(frozen=True)
class ContainerResult: exit_code: int; output_tail: str; timed_out: bool
def run_container(cfg, *, name: str, command: list[str], mounts: list[Mount], network: bool, env: dict[str, str]) -> ContainerResult
# checks.py
def load_product_config(repo: Repo, base_sha: str) -> ProductConfig
def run_checks(cfg, *, repo: str, name_prefix: str, product: ProductConfig, repo_dir: Path) -> CheckReport
```

## Yêu cầu
1. `kill_orphans(conn) -> int` trong `container.py`: dừng mọi container tên `pdlc-<task_id>-<attempt_no>*` mà lần chạy đó không còn `running` hoặc đã hết lease. Tiến trình cha của `orchestrate` gọi lúc khởi động và mỗi 60 giây.
2. Đọc `.pdlc.yaml` ở `base_sha`, không ở `head_sha`.
3. Mã nguồn được chép vào container để ghi được, không mount thẳng bản gốc.
4. Kết quả `check_code` lưu ở `result`: exit code, thời gian và 20.000 ký tự cuối của từng lệnh.
5. Lệnh `lint` lỗi thì vẫn chạy `unit_test`, để triage có đủ thông tin.

## AC
- **AC1.** `invoice-app` bản gốc đạt cả ba lệnh. → `test_baseline_passes`
- **AC2.** Unit test sai: `StepFailed`, `log_tail` chứa tên test sai, tạo `triage`. → `test_failing_unit_test`
- **AC3.** Code cố gọi mạng khi chạy unit test: thất bại vì không có mạng. → `test_no_network_in_tests`
- **AC4.** Test chạy vô hạn: bị dừng khi quá thời gian, không còn container sót lại. → `test_check_timeout`
- **AC5.** Agent sửa `.pdlc.yaml` ở `head_sha` (giả lập): vẫn dùng lệnh ở `base_sha`. → `test_config_from_base`
- **AC6.** Hash khác bản đã duyệt: run `stopped`, không chạy container. → `test_hash_checked_first`
- **AC7.** Container không có biến môi trường chứa token nào. → `test_no_secrets_in_runner`
- **AC8.** Thư mục dự án có khoảng trắng (`E:\AI Agent\...`): mount và chạy đúng. → `test_path_with_spaces`
- **AC9.** Giết orchestrator khi container còn chạy, rồi mở lại: container cũ bị dừng, container của lần chạy còn hiệu lực thì không. → `test_orphans_killed`
- **AC10.** Chỉ repo có thay đổi được kiểm tra. Hai repo cùng lỗi thì `log_tail` nêu cả hai, có tên repo. → `test_checks_changed_repos_only`
- **AC11.** Khóa trong `service_env` không khớp `depends_on`: dừng với thông báo nêu tên repo. → `test_service_env_must_match`

## Kiểm tra
```
docker build -f docker/runner.Dockerfile -t pdlc-runner:dev .
uv run pytest tests/verify -q
```

## Không làm
Không chạy code sản phẩm trực tiếp trên máy chủ.
