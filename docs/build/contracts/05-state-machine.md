# Contract 05: Trạng thái và điều phối

Orchestrator là code tất định. Không gọi LLM để chọn bước tiếp theo.

## Trạng thái task

| Từ | Sang | Khi nào |
|---|---|---|
| `blocked` | `ready` | Mọi task trong `task_deps` đã `succeeded` |
| `ready` | `running` | Một tiến trình nhận task |
| `running` | `succeeded` | Đầu ra hợp lệ và mọi tác động đã ghi xong |
| `running` | `ready` | Hết lease, lỗi hạ tầng, hoặc đầu ra sai schema, còn lượt |
| `running` | `failed` | Hết lượt, hoặc bước cho kết quả không đạt |
| `blocked`, `ready`, `running` | `cancelled` | Run bị dừng, bị hủy, hoặc branch được dựng lại |

`blocked` ở đây là trạng thái chờ phụ thuộc. Đừng nhầm với `result.json` có `status: blocked`.

## Nhận task: `claim_next(worker_id) -> Task | None`

Trong một transaction:
1. Lấy các task `ready` theo `task_id`, `FOR UPDATE SKIP LOCKED`, tối đa 100. Lọc ngay trong câu SQL: bỏ task của run `stopped` hoặc `cancelled`, và task `merge` của run không đứng đầu `merge_queue`. Lọc sau khi lấy sẽ làm các task không chạy được chiếm chỗ của task chạy được.
2. Với từng task có `run_id`: `pg_try_advisory_xact_lock(hashtext(run_id))`. Không lấy được thì thử task kế.
3. Task `build`: bỏ qua nếu run đã có `builders_per_run` task `build` đang `running`.
4. Trong `SAVEPOINT`, chèn `owned_files` vào `file_locks` kèm `repo` của task, theo thứ tự (`repo`, đường dẫn): `ON CONFLICT (run_id, repo, path) DO UPDATE SET task_id = EXCLUDED.task_id WHERE file_locks.task_id = EXCLUDED.task_id`. Số dòng ghi được ít hơn số file thì `ROLLBACK TO SAVEPOINT`, thử task kế.
5. Cập nhật `running`, `attempt_no + 1`, `worker_id`, `lease_until = now() + lease_seconds`. Ghi event `task_claimed`.

## Giữ và thu hồi

- `heartbeat(task_id, attempt_no) -> bool`: gia hạn lease nếu `running` và đúng `attempt_no`. Trả `False` thì tiến trình phải dừng container và bỏ kết quả.
- `reap_expired() -> int`: task `running` có `lease_until < now()` được xử lý như `crash`. Chạy ở đầu mỗi vòng lặp.
- `crash(task_id, attempt_no, error)`: `crash_count + 1`. Từ `max_crashes` trở lên thì `failed` và dừng run với `infra`, còn lại về `ready`.
- `finish(task_id, attempt_no, ...)`: điều kiện `status = 'running' AND attempt_no = ?`. Không có dòng nào đổi thì `StaleAttempt`, và mọi thay đổi trong transaction đó bị hủy.
- `release(task_id, attempt_no)`: trả task về `ready` khi tiến trình dừng êm, không tăng `crash_count`.
- **Thứ tự khóa:** mọi thao tác đổi trạng thái của task có run (`finish`, `crash`, `stop_run`, `cancel_run`, review) khóa dòng `runs` bằng `FOR UPDATE` trước, rồi mới tới dòng `tasks`. Với `audit_rules` thì khóa dòng `snapshots`. Thiếu bước này, hai builder xong cùng lúc sẽ cùng thấy bên kia còn chạy, không ai tạo `check_code`, và run treo mãi.
- `file_locks` của task được xóa khi task rời `running` để sang `succeeded`, `failed` hoặc `cancelled`. Khi về `ready` thì giữ nguyên.

## Luồng của run (`flow.py`)

`on_task_finished(conn, task)` chạy trong cùng transaction với `finish`. Nó tạo task kế tiếp, nên không có lúc nào task đã xong mà bước sau chưa được ghi.

| Task xong | Điều kiện | Trạng thái run | Tạo task |
|---|---|---|---|
| `analyze` | | `analyzing` | `design_tests` |
| `design_tests` | Cần owner | `awaiting_review` | Không |
| `design_tests` | Tự duyệt được, `payload.resume = "merge"` | `merging` | `merge`, và thêm lại vào `merge_queue` |
| `design_tests` | Tự duyệt được, còn lại | `designing` | `design` |
| owner `approved` | | `designing` | `design` |
| owner `changes_requested` | | `analyzing` | `analyze` kèm feedback |
| `design` | | `building` | `build` cho mỗi design task, và `write_ui_tests` |
| `build`, `write_ui_tests` | Không còn task `build` hay `write_ui_tests` chưa xong | `verifying` | `check_code` |
| `check_code` | Đạt | `verifying` | `check_ui` |
| `check_ui` | Đạt, `after_verify = review` | `reviewing` | `review_code` |
| `check_ui` | Đạt, `after_verify = merge` | `merging` | `merge` |
| `review_code` | `approve` | `merging` | `merge`, và thêm vào `merge_queue` |
| `merge` | `outcome = merged` | `merged` | Không |
| `merge` | `outcome = reverify` (`main` của một repo bất kỳ đổi, gộp sạch) | `verifying` | `check_code` |
| `merge` | `outcome = conflict` | `building` | Một `build` với `D-99` cho mỗi repo bị xung đột |
| `merge` | `outcome = awaiting_pr_approval` (T30) | `merging` | Không |
| `triage` | | Theo bảng dưới | Theo bảng dưới |

**Tự duyệt được** khi cả ba đúng: run đã từng được duyệt, `ac_hash` và `cases_hash` bằng bản đã duyệt, mọi `flag_key` trong spec đã được trả lời trước đó. Ghi `reviews.decision = 'auto_approved'`.

`payload.resume` được chép từ `analyze` sang `design_tests`.

**Khi vào `designing`** (mọi trường hợp): trong transaction, hủy các task chưa xong của run, xóa `file_locks` và dòng `merge_queue`, đặt `verified_head_sha = NULL` ở mọi repo, `after_verify = 'review'`. Khi bắt đầu chạy, bước `design` lấy `main` mới nhất của **mọi repo** làm `base_sha` và đặt `head_sha = base_sha`. Branch của run ở mọi repo được dựng lại từ đầu. Tốn hơn việc vá code cũ, nhưng không để sót code của thiết kế cũ.

## Khi một bước không đạt

| Tình huống | Xử lý |
|---|---|
| Đầu ra sai schema hoặc sai kiểm tra thêm | `invalid_count + 1`, chạy lại cùng task với `feedback.source = validation`. Quá `invalid_output_retries` thì dừng run, `invalid_output` |
| Lỗi hạ tầng, timeout, crash, triage kết luận `infra` | `crash_count + 1` cho task gây lỗi, chạy lại. Hết lượt thì dừng, `infra` |
| `analyze` báo `blocked` | Dừng run, `blocked`. Báo cáo nêu từ khóa đã thử |
| `design_tests` báo `blocked` | Ghi `failures` với `origin = acceptance`, không cần triage. Tạo `analyze` kèm lý do |
| `triage` báo `blocked` | Coi như lỗi hạ tầng của task gốc |
| Task khác báo `blocked`, hoặc `check_code`, `check_ui`, `review_code` không đạt | Ghi `failures`, hủy các task chưa xong của run, tạo `triage` |
| Hash khác bản đã duyệt | Dừng run, `hash_mismatch` |
| Rule được trích đã đổi lúc merge | Ghi `failures` với `origin = rule_changed`. Rời `merge_queue`, ghim snapshot mới, tạo `analyze` với `payload.resume = "merge"` |

Triage kết luận `infra`: tạo lại task gốc (`failures.task_id`) với `crash_count` cộng thêm 1. Không tính vào số vòng.

### Đường đi sau triage

| `origin` | Run | Tạo task |
|---|---|---|
| `code` | `building` | `build` cho `task_id` đó, kèm feedback. Xong thì `check_code` |
| `ui_script` | `building` | `write_ui_tests` kèm feedback. Xong thì `check_code` |
| `design` | `designing` | `design` kèm feedback, branch dựng lại |
| `acceptance` | `analyzing` | `analyze` kèm feedback, rồi owner review |

Sau `code` hoặc `ui_script`, `after_verify` trở về `review`, và run rời `merge_queue` nếu đang ở đó.

### Số vòng

- Đếm số dòng `failures` có `revision = runs.revision` và `origin` khác `NULL`.
- Khi ghi `origin` làm một origin vượt `rounds_per_origin` (lần thứ 4), hoặc tổng vượt `rounds_total` (lần thứ 7): dừng run, `max_rounds`, không tạo task sửa.
- `revision` tăng 1 khi owner gửi review hoặc bấm chạy tiếp. Bộ đếm vì vậy về 0. Tự duyệt không tăng.

## Dừng, chạy tiếp, hủy

`stop_run(run_id, reason, report, resume_task)`: hủy mọi task chưa xong, xóa `file_locks`, rời `merge_queue`, ghi `stop_report` và `resume_task` (`kind`, `design_task_id`, `repo`, `payload`, `owned_files`).

`stop_report`:
```json
{"summary": "...", "failing_acs": ["AC-03"],
 "attempts": [{"origin": "code", "problem": "...", "at": "..."}],
 "evidence_commit_set": "...", "merge_progress": null, "suggestion": "..."}
```
Báo cáo tạo bằng code từ `failures` và `evidence`, không gọi LLM.

`resume_run`: `revision + 1`, cộng ngân sách, tạo lại `resume_task` với `crash_count = invalid_count = 0` và `feedback.owner_note` là ghi chú của owner. Trạng thái run suy từ `kind`: `analyze` và `design_tests` → `analyzing`, `design` → `designing`, `build` và `write_ui_tests` → `building`, `check_*` → `verifying`, `review_code` → `reviewing`, `merge` → `merging` (thêm lại vào `merge_queue`), `triage` → `verifying`.

Với `max_rounds`, `resume_task` là task sửa đáng lẽ được tạo. Với `hash_mismatch`, `resume_task` là `analyze` và owner phải review lại.

### Merge dở giữa chừng

Merge nhiều repo không nguyên tử. Run có thể merge xong `supplier-api` rồi mới gặp lỗi ở `invoice-app`.

- **Đang dở** khi run có ít nhất một dòng `run_prs` `merged`, và còn repo có `head_sha <> base_sha`. Đây là trạng thái suy ra, không có cột riêng và không có giá trị `status` mới.
- Hệ thống chỉ đi tới, không tự revert. Trạng thái dở vẫn dùng được vì thay đổi API phải tương thích ngược (contract 07).
- Repo đã merge được coi như repo không thay đổi: `base_sha = head_sha = main`. Vì vậy mọi luồng ở trên dùng lại được:

| Tình huống khi đang dở | Xử lý |
|---|---|
| Crash hoặc lỗi hạ tầng | Chạy lại `merge`. Bước 1 của nó đối chiếu với GitHub rồi merge các repo còn lại |
| Kiểm tra lại không đạt | `triage` như thường. Cần sửa repo đã merge thì `build` tạo thay đổi mới trên `main` của repo đó, và có PR thứ hai |
| Quay về `design` | Mọi repo lấy `main` mới nhất, đã gồm phần đã merge. `feedback.items` có thêm một mục cho mỗi repo đã merge |
| Rule được trích đổi | Như bình thường: `analyze`, rồi tự duyệt hoặc owner review |
| Run dừng | Rời `merge_queue`, run khác vẫn merge được. `stop_report.merge_progress` nêu repo nào xong, repo nào chưa |
| Owner chạy tiếp | Tạo lại `resume_task` như thường |
| Owner hủy | Phải xác nhận (O11). Phần đã merge ở lại `main` |

## Ngân sách

- `reserve(run_id, task_id, attempt_no, role)`: `UPDATE runs SET reserved_usd = reserved_usd + x WHERE spent_usd + reserved_usd + x <= budget_cap_usd`. Không có dòng nào đổi thì dừng run, `budget`. Thêm dòng `agent_calls`.
- `settle(task_id, attempt_no, cost_usd, turns, outcome)`: trừ `reserved_usd`, cộng `spent_usd`. Gọi đúng một lần cho mỗi dòng `agent_calls`, lần hai không làm gì.
- Crash mà không biết chi phí thật: tính bằng đúng số đã giữ chỗ.
- `audit_rules` dùng `audit_cap_usd`, cộng theo `snapshot_id`. Vượt trần thì snapshot `failed`.

## Loại event

`run_created`, `run_status`, `run_stopped`, `run_resumed`, `run_cancelled`, `task_created`, `task_claimed`, `task_finished`, `task_requeued`, `task_reaped`, `task_cancelled`, `review_submitted`, `review_auto_approved`, `failure_recorded`, `failure_routed`, `branch_reset`, `task_integrated`, `pr_opened`, `pr_updated`, `pr_closed`, `pr_approved`, `repo_merged`, `merged`, `merge_tree_mismatch`, `snapshot_status`.

Mỗi lần đổi `status` của run hay task phải có một event trong cùng transaction.
