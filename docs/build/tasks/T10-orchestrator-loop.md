# T10: Vòng lặp orchestrator

**Ưu tiên:** P0 · **Phụ thuộc:** T08, T09 · **Đọc:** contract 05, contract 06 (mục "Trình tự cho một task có agent")

## Mục tiêu
Có khung chạy task: nhận, giữ lease, gọi bước, ghi kết quả, xử lý lỗi. Các bước cụ thể được thêm ở task sau.

## File
- Tạo: `src/pdlc/orchestrator/{loop,flow}.py`, `src/pdlc/orchestrator/steps/{__init__,base}.py`, `tests/orchestrator/test_loop.py`, `tests/orchestrator/test_flow.py`
- Sửa: `src/pdlc/cli.py` (thêm `orchestrate`)

## Interface tạo ra
```python
# steps/base.py
@dataclass
class StepContext: cfg: Config; runner: AgentRunner; forges: dict[str, Forge]; connect: Callable[[], psycopg.Connection]
@dataclass(frozen=True)
class StepOk: result: dict; before_finish: Callable[[Connection], None] | None = None
@dataclass(frozen=True)
class StepInvalid: errors: list[str]
@dataclass(frozen=True)
class StepFailed: summary: str; detail: dict                 # không đạt, cần triage
@dataclass(frozen=True)
class StepBlocked: outcome: AgentOutcome
@dataclass(frozen=True)
class StepStop: reason: str; summary: str
StepResult = StepOk | StepInvalid | StepFailed | StepBlocked | StepStop
STEPS: dict[str, Callable[[StepContext, Task], StepResult]]  # đăng ký theo kind
def run_agent_step(ctx, task, *, role, inputs: dict[str, bytes], repos=(), write_repo=None, prepare_repos=None, cited_refs=(), snapshot_id=None, handle: Callable[[Path], StepResult]) -> StepResult
# loop.py
def work_once(ctx, worker_id: str) -> bool                   # True nếu đã xử lý một task
def run_worker(ctx, worker_id: str, stop: threading.Event) -> None
# flow.py
def on_task_finished(conn, cfg, task: Task, result: StepResult) -> None
```

## Yêu cầu
1. `on_task_finished` chỉ ghi database, không gọi Git. Nó cài đủ bảng "Luồng của run", "Khi một bước không đạt", "Đường đi sau triage" và "Số vòng" của contract 05. Viết theo bảng, mỗi dòng của bảng là một nhánh có test.
2. Heartbeat chạy ở luồng riêng với kết nối database riêng. Khi `heartbeat` trả `False`: gọi `runner.kill`, bỏ kết quả, không ghi gì.
3. Exception không lường trước trong một bước: gọi `crash`, tiến trình vẫn sống và nhận task khác.
4. Nhận tín hiệu dừng (Ctrl+C, SIGTERM): không nhận task mới, dừng container đang chạy, gọi `release` để trả task về `ready`.
5. `StepContext` sẽ có thêm `store: ArtifactStore` ở T13 và `repos: dict[str, Repo]` ở T17.
6. `orchestrate` khi `agent.provider` là `null` thì không khởi động, thông báo nêu cần làm T11. Test truyền `FakeRunner` thẳng vào `StepContext`. Khi đó `agent_calls.model` là `fake`.
7. `orchestrate` mở `processes` tiến trình. Một tiến trình chết thì mở lại sau 5 giây.
8. Kiểm tra lại `status` của run trước khi ghi kết quả. Run đã dừng hoặc hủy thì bỏ kết quả.
9. Snapshot `failed`: mọi run có task `analyze` đang chờ audit của snapshot đó bị dừng với `infra`.

## AC
- **AC1.** Mỗi dòng trong bốn bảng của contract 05 có một test riêng. → `test_flow_<tên dòng>`
- **AC2.** Bước ném exception: task về `ready`, tiến trình xử lý tiếp task khác. → `test_unexpected_error_does_not_kill_worker`
- **AC3.** Hủy run lúc agent đang chạy: container bị dừng trong vòng một chu kỳ heartbeat, không có artifact hay task mới. → `test_cancel_stops_container`
- **AC4.** Giết cứng một tiến trình (`kill -9` hoặc `TerminateProcess`): sau khi hết lease, tiến trình khác làm lại task và run đi tiếp. → `test_hard_kill_recovers`
- **AC5.** Crash ngay trước khi commit kết quả: không có task kế tiếp nào được tạo dở. → `test_finish_and_next_task_are_atomic`
- **AC6.** Lần lỗi `code` thứ 4 trong cùng `revision`, hoặc lỗi thứ 7 tính tổng: run `stopped` với `max_rounds`, `resume_task` là task sửa. → `test_round_limits`
- **AC7.** Ctrl+C lúc đang chạy: `crash_count` không tăng. → `test_graceful_shutdown`
- **AC8.** Tự duyệt chỉ xảy ra khi đủ cả ba điều kiện. Test đủ 8 tổ hợp. → `test_auto_approve_conditions`
- **AC9.** Hai task `build` cuối cùng kết thúc đúng cùng lúc, lặp 50 lần: luôn có đúng một `check_code`. → `test_last_two_builds_finish_together`

## Kiểm tra
`uv run pytest tests/orchestrator -q`

## Không làm
Chưa cần `Forge` thật: `StepContext.forges` là dict rỗng tới T24, sau đó có một `Forge` cho mỗi repo. Không gọi LLM trong `flow.py` và `loop.py`. Không viết bước cụ thể, test dùng bước giả.
