# T08: Nhận task, lease, khóa file

**Ưu tiên:** P0 · **Phụ thuộc:** T07 · **Đọc:** contract 05 (mục "Nhận task", "Giữ và thu hồi")

## Mục tiêu
Nhiều tiến trình cùng nhận task mà không trùng, không kẹt, không ghi đè lên nhau. Đây là phần dễ sai nhất của hệ thống.

## File
- Tạo: `src/pdlc/board/tasks.py`, `tests/board/test_tasks.py`, `tests/board/test_tasks_concurrency.py`

## Interface tạo ra
```python
def claim_next(conn, worker_id: str, cfg: Config) -> Task | None
def heartbeat(conn, task_id: int, attempt_no: int, lease_seconds: int) -> bool
def crash(conn, task_id: int, attempt_no: int, error: str, cfg: Config) -> None
def reap_expired(conn, cfg: Config) -> int
def requeue_invalid(conn, task_id: int, attempt_no: int, errors: list[str], cfg: Config) -> bool   # False khi hết lượt
def release(conn, task_id: int, attempt_no: int) -> None                    # dừng êm, không tính crash
def finish(conn, task_id: int, attempt_no: int, *, status: Literal["succeeded", "failed"], result: dict) -> Task
def release_dependents(conn, task_id: int) -> list[int]
```

## Yêu cầu
1. Làm đúng 5 bước của `claim_next` trong contract 05.
2. `finish` gọi `release_dependents` khi `succeeded`.
3. `requeue_invalid` lưu lỗi vào `payload.validation_errors`. Lần chạy sau dùng nó để ghi `feedback.json`.
4. `finish`, `heartbeat`, `crash`, `requeue_invalid` ném `StaleAttempt` (riêng `heartbeat` trả `False`) khi `attempt_no` không còn khớp.
5. Theo đúng thứ tự khóa trong contract 05.

## AC
- **AC1.** 8 tiến trình, 200 task: mỗi task được nhận đúng một lần. → `test_no_double_claim`
- **AC2.** Hai task cùng run chung một file, nhận đồng thời: chỉ một task chạy. Lặp 100 lần. → `test_file_lock_race`
- **AC3.** Hai task khác run chung tên file, hoặc cùng run nhưng khác repo: cả hai chạy được. → `test_locks_are_per_run_and_repo`
- **AC4.** Run có 5 task `build` sẵn sàng, 8 tiến trình: không lúc nào quá 2 task `build` của run đó cùng `running`. → `test_builder_limit`
- **AC5.** Hết lease: task về `ready`, lần nhận sau có `attempt_no` lớn hơn. Tiến trình cũ gọi `finish` thì nhận `StaleAttempt` và không có gì thay đổi. → `test_stale_worker_cannot_finish`
- **AC6.** Crash lần thứ 3: task `failed`, run `stopped` với `infra`. → `test_crash_limit`
- **AC7.** Đầu ra sai lần thứ 3 (sau 2 lần chạy lại): trả `False`. → `test_invalid_output_limit`
- **AC8.** Task B phụ thuộc A chỉ `ready` sau khi A `succeeded`, không phải `failed`. → `test_dependency_release`
- **AC9.** Khóa file còn nguyên khi task về `ready`, và chính task đó nhận lại được. → `test_reclaim_own_locks`
- **AC10.** Task của run `stopped` hoặc `cancelled` không bao giờ được nhận. → `test_stopped_run_not_claimed`
- **AC11.** Có hơn 100 task `ready` không chạy được (đủ builder, hoặc `merge` chưa tới lượt): task chạy được ở phía sau vẫn được nhận. → `test_no_starvation`

## Kiểm tra
```
uv run pytest tests/board -q
# chạy file dưới đây 5 lần liên tiếp, lần nào cũng phải đạt
uv run pytest tests/board/test_tasks_concurrency.py -q
```
Test đồng thời dùng nhiều kết nối database thật, không giả lập bằng một kết nối.

## Không làm
Không dùng khóa trong bộ nhớ của Python để bảo vệ trạng thái.
