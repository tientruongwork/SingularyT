# T07: Trạng thái run, event, ngân sách

**Ưu tiên:** P0 · **Phụ thuộc:** T01, T02, T05 · **Đọc:** contract 05, contract 02

## Mục tiêu
Các thao tác nền của một run, chưa có vòng lặp và agent.

## File
- Tạo: `src/pdlc/board/runs.py`, `src/pdlc/board/budget.py`, `tests/board/test_runs.py`, `tests/board/test_budget.py`

## Interface tạo ra
```python
# runs.py
def create_run(conn, cfg: Config, *, need: str, snapshot_id: int, base_shas: dict[str, str], budget_cap_usd: Decimal) -> str   # repo -> main sha, đủ mọi repo
def get_run(conn, run_id: str, *, lock: bool = False) -> Run
def set_run_status(conn, run_id: str, to: str, *, actor: str) -> None     # Conflict nếu chuyển sai
def create_task(conn, *, run_id, kind, snapshot_id=None, payload=None, design_task_id=None, repo=None, owned_files=(), depends_on=()) -> int
def stop_run(conn, run_id, *, reason: str, resume_task: dict | None, summary: str, actor: str) -> None
def resume_run(conn, cfg: Config, run_id, *, note: str | None, add_budget_usd: Decimal) -> None
def cancel_run(conn, run_id) -> None
def merge_progress(conn, run_id) -> dict | None                             # None khi chưa merge PR nào
def count_rounds(conn, run_id) -> dict[str, int]                          # theo origin, thêm "total"
# budget.py
def reserve(conn, *, run_id, task_id, attempt_no, role, model, amount: Decimal, prompt_hash: str) -> bool
def settle(conn, *, task_id, attempt_no, cost_usd: Decimal | None, turns: int | None, outcome: str) -> None
```

## Chuyển trạng thái hợp lệ

| Từ | Sang |
|---|---|
| `analyzing` | `awaiting_review`, `designing`, `merging` |
| `awaiting_review` | `designing`, `analyzing` |
| `designing` | `building`, `analyzing` |
| `building` | `verifying`, `designing`, `analyzing` |
| `verifying` | `reviewing`, `merging`, `building`, `designing`, `analyzing` |
| `reviewing` | `merging`, `building`, `designing`, `analyzing` |
| `merging` | `merged`, `verifying`, `building`, `designing`, `analyzing` |
| Mọi trạng thái trừ `merged`, `cancelled` | `stopped`, `cancelled` |
| `stopped` | Trạng thái suy từ `resume_task.kind` |

Chuyển sang cùng trạng thái hiện tại thì không làm gì và không ghi event.

## Yêu cầu
1. `run_id` = `run-<YYYYMMDD theo Asia/Ho_Chi_Minh>-<số thứ tự 3 chữ số>`, không trùng khi tạo cùng lúc.
2. `create_task` đặt `blocked` nếu còn phụ thuộc chưa `succeeded`, ngược lại `ready`.
3. Hủy task `running` chỉ đổi trạng thái và xóa `worker_id`, `lease_until`. Tiến trình đang chạy sẽ tự biết qua heartbeat.
4. `reserve` với `run_id=None` dùng cho `audit_rules`: cộng `agent_calls` của mọi task cùng `snapshot_id`, so với `audit_cap_usd`, trong khi khóa dòng `snapshots`.
5. Số đếm vòng, `stop_report`, `resume_task` theo đúng contract 05.

## AC
- **AC1.** Mọi cặp chuyển trạng thái không có trong bảng đều ném `Conflict`. Test sinh đủ mọi cặp. → `test_transition_matrix`
- **AC2.** Mỗi lần đổi trạng thái có đúng một event, trong cùng transaction. Rollback thì event cũng mất. → `test_status_and_event_are_atomic`
- **AC3.** 20 lần `create_run` song song cho 20 mã khác nhau. → `test_run_ids_unique_under_concurrency`
- **AC4.** Trần 5 USD, 10 luồng cùng giữ chỗ 1 USD: đúng 5 lần thành công. → `test_reserve_never_exceeds_cap`
- **AC5.** `settle` gọi hai lần chỉ tính một lần. `cost_usd=None` thì tính bằng số giữ chỗ. → `test_settle_once`
- **AC6.** `stop_run` hủy mọi task chưa xong, xóa `file_locks`, rời `merge_queue`, lưu `resume_task`. → `test_stop_cleans_up`
- **AC7.** `resume_run` tăng `revision`, đưa bộ đếm vòng về 0, tạo lại đúng task với ghi chú của owner. → `test_resume_recreates_task`
- **AC8.** Dừng vì hết ngân sách mà chạy tiếp không thêm tiền: `Invalid("budget_still_exhausted")`. → `test_resume_needs_budget`
- **AC9.** `create_run` ghi đủ một dòng `run_repos` cho mỗi repo trong config, đúng `merge_position`. Thiếu một repo thì ném `Invalid`. → `test_run_pins_every_repo`
- **AC10.** `merge_progress` đúng ở ba lúc: chưa merge, merge một phần, merge đủ. → `test_merge_progress`

## Kiểm tra
`uv run pytest tests/board -q`

## Không làm
Không viết `claim_next` hay lease (T08).
