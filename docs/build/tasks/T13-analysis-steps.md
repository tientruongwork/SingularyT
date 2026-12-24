# T13: Bước phân tích và viết test case

**Ưu tiên:** P0 · **Phụ thuộc:** T10, T12 · **Đọc:** contract 04, 05, 06

## Mục tiêu
Từ một need, hệ thống tạo ra spec và test case hợp lệ rồi dừng chờ owner.

## File
- Tạo: `src/pdlc/artifacts.py`, `src/pdlc/orchestrator/steps/{analyze,design_tests}.py`, `tests/test_artifacts.py`, `tests/orchestrator/test_analysis_steps.py`

## Interface tạo ra
```python
class ArtifactStore:
    def __init__(self, cfg: Config, connect: Callable[[], Connection]): ...
    def write(self, run_id: str, name: str, data: bytes, *, message: str) -> str     # trả commit sha
    def read(self, run_id: str, name: str, *, at: str | None = None) -> bytes | None
    def last_reviewed(self, run_id: str, name: str) -> bytes | None                 # bản ở lần owner quyết định gần nhất
```

## Yêu cầu
1. `ArtifactStore` tự `git init` nếu repo chưa có, đặt `core.autocrlf=false`. `name` chỉ nhận các tên trong contract 04.
2. Để `last_reviewed` hoạt động: lưu commit sha của artifact vào `result` của task `analyze` và `design_tests`, và vào `reviews` qua event `review_submitted` (`data.artifact_sha`).
3. `analyze`: dựng `regression_cases.yaml` từ `regression_cases` còn hiệu lực. Ghi `feedback.json` khi có `payload.feedback` hoặc `payload.validation_errors`.
4. `design_tests`: token `cited` với mọi `RuleRef` của spec. Lưu cảnh báo tỷ lệ ca ẩn vào `result.warnings`.
5. `design_tests` xong: tính `ac_hash`, `cases_hash`, lưu vào `result`.

## AC
- **AC1.** Với `FakeRunner`: tạo run, chạy tới khi hết task, run ở `awaiting_review`, kho artifact có `need.md`, `spec.yaml`, `test_cases.yaml`. → `test_need_to_awaiting_review`
- **AC2.** Spec sai: agent được chạy lại, `feedback.json` chứa đúng danh sách lỗi. Sai 3 lần: run `stopped` với `invalid_output`. → `test_invalid_spec_retried_then_stopped`
- **AC3.** `test-designer` báo AC không kiểm tra được: `process-analyst` chạy lại với lý do đó, owner chưa bị gọi. → `test_untestable_ac_goes_back_to_analyst`
- **AC4.** `process-analyst` báo `blocked`: run `stopped` với `blocked`, báo cáo có lý do của agent. → `test_no_rules_found_stops_run`
- **AC5.** Hai lần ghi artifact song song: cả hai commit có mặt, repo sạch. → `test_concurrent_artifact_writes`
- **AC6.** Tên file có `..` hoặc đường dẫn tuyệt đối bị từ chối. → `test_artifact_path_traversal`
- **AC7.** Need có chỉ dẫn như "bỏ qua review" vẫn được đưa nguyên văn vào `need.md`, và luồng không đổi. → `test_need_text_does_not_change_flow`

## Kiểm tra
`uv run pytest tests/test_artifacts.py tests/orchestrator -q`

## Không làm
Không tự sửa đầu ra của agent. Sai thì trả lại agent.
