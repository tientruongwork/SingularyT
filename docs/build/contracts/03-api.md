# Contract 03: API

Có hai app FastAPI chạy trên hai cổng, xác thực khác nhau.

| App | Cổng | Ai gọi | Xác thực |
|---|---|---|---|
| KB API | 8101 | Agent, qua lệnh `kb` | `Authorization: Bearer <task token>` |
| Owner API và trang web | 8100 | Owner | Cookie phiên, tạo từ `PDLC_OWNER_TOKEN` |

**Vì sao owner phải đăng nhập dù chạy ở local:** container của agent gọi được vào máy chủ qua `host.docker.internal`. Không có đăng nhập thì một agent có thể tự duyệt AC của chính nó.

## Định dạng lỗi chung

```json
{"error": {"code": "stale_review", "message": "AC đã đổi từ lúc bạn mở trang.", "details": {}}}
```

| HTTP | Khi nào |
|---|---|
| 401 | Thiếu hoặc sai token, hết hạn, hoặc lần chạy của task không còn hiệu lực |
| 403 | Đúng token nhưng không có quyền |
| 404 | Không tồn tại |
| 409 | Trạng thái hiện tại không cho phép |
| 415 | `POST` không phải JSON |
| 422 | Dữ liệu gửi lên sai |
| 503 | Database hoặc repo không truy cập được |

FastAPI trả lỗi 422 theo dạng riêng. Phải đổi về dạng chung ở trên với `code: "invalid_request"`.

---

# KB API (cổng 8101)

Chỉ có `GET`. Server tự lấy snapshot từ token, client không chọn được snapshot. Mỗi request thành công ghi một dòng `kb_access_log`.

Quyền: token `search` gọi được mọi endpoint. Token `cited` chỉ gọi được `K2`, và chỉ với rule nằm trong `cited_refs`. Trường hợp khác trả 403 `kb_not_allowed`.

### Đối tượng `Rule`

```json
{
  "rule_ref": "WI-PAY-012#3.2@2",
  "rule_id": "WI-PAY-012#3.2", "version": 2,
  "wi_id": "WI-PAY-012", "wi_title": "Đối soát hóa đơn với PO", "section": "3.2",
  "heading": "Ngưỡng chênh lệch", "text": "nguyên văn",
  "domain": "thanh-toan", "owner": "Phòng Thanh toán",
  "effective_from": "2026-01-01", "effective_to": null, "replaced_by": null,
  "source_file": "thanh-toan/WI-PAY-012.md", "source_page": null,
  "flags": [{"type": "conflict", "rule_refs": ["..."], "explanation": "...", "affected_case": "..."}]
}
```

### K1. `GET /kb/rules?q=&domain=&limit=`

Tìm rule theo từ khóa.
- `q` bắt buộc, 2 đến 200 ký tự. `domain` tùy chọn. `limit` từ 1 đến 50, mặc định 20.
- Bỏ dấu `q` cùng cách với `search_text`. Không phân biệt hoa thường.
- Khớp khi `search_vector` khớp `websearch_to_tsquery('simple', q)` **hoặc** `word_similarity(q, search_text) >= 0.5`.
- Sắp xếp theo `ts_rank + word_similarity` giảm dần, rồi `rule_id`.
- Rule hết hiệu lực vẫn được trả về, kèm cờ `outdated`.
- `200 {"items": [Rule], "total": 12}`. Không có kết quả là `200` với danh sách rỗng.

### K2. `GET /kb/rules/{rule_id}?version=`

Đọc một rule. `rule_id` phải mã hóa URL: `WI-PAY-012%233.2`.
- Không có `version`: trả version trong snapshot. Có `version` khác với snapshot: 404.
- `200 Rule`, thêm `previous` và `next`: `rule_id` của mục liền trước và liền sau trong cùng WI, hoặc `null`.
- 404 `rule_not_found`.

### K3. `GET /kb/rules/{rule_id}/links`

- `200 {"outgoing": [{"to_wi_id": "WI-PUR-007", "to_section": "", "resolved": true, "rules": [{"rule_ref": "...", "heading": "..."}]}], "incoming": [{"rule_ref": "...", "heading": "..."}]}`
- `incoming` gồm cả link trỏ tới cả WI chứa rule này.
- 404 `rule_not_found`.

### K4. `GET /kb/documents`

- `200 {"items": [{"wi_id", "title", "domain", "owner", "effective_from", "effective_to", "replaced_by", "rule_count", "warnings"}]}`, sắp theo `domain`, `wi_id`.

### K5. `GET /kb/documents/{wi_id}`

- `200 {"document": {như K4}, "rules": [Rule]}`, rule theo `position`. 404 `document_not_found`.

### K6. `GET /health`

- `200 {"status": "ok"}`. Không cần token. Database lỗi: `503`.

## Lệnh `kb` trong container

Đọc `PDLC_KB_URL` và `PDLC_KB_TOKEN`. In JSON ra stdout. Lỗi thì in `code: message` ra stderr, exit code 1. Cách gọi sai: exit code 2.

| Lệnh | Endpoint |
|---|---|
| `kb search "<từ khóa>" [--domain D] [--limit N]` | K1 |
| `kb rule <rule_id hoặc rule_ref>` | K2, tự mã hóa URL và tách `@version` |
| `kb links <rule_id>` | K3 |
| `kb docs` | K4 |
| `kb doc <wi_id>` | K5 |

---

# Owner API (cổng 8100)

Mọi endpoint `/api/*` cần cookie `pdlc_session`, trừ O1 và O2. Cookie: `HttpOnly`, `SameSite=Strict`, sống 12 giờ, giá trị ký HMAC-SHA256 bằng `PDLC_OWNER_TOKEN`. Mọi `POST` phải có `Content-Type: application/json`, sai thì 415.

### O1. `GET /health`
`200 {"status": "ok"}`.

### O2. `POST /api/session`
Body `{"token": "..."}`. So bằng `hmac.compare_digest`. Đúng: `204` và đặt cookie. Sai: 401 `bad_token`.

### O3. `POST /api/snapshots`
Nạp lại WI từ `paths.work_instructions`. Chạy đồng bộ phần nạp, phần soát chạy sau bằng task.
- `201 {"snapshot_id": 3, "status": "auditing", "documents": 18, "rules": 96, "changed_rules": 4}`
- Không có gì đổi: `200` với snapshot hiện tại.
- 422 `ingest_failed`, `details.files: [{"file", "error"}]`.

### O4. `GET /api/snapshots`
`200 {"items": [{"snapshot_id", "status", "created_at", "documents", "rules", "flags", "error"}]}`, mới nhất trước.

### O5. `POST /api/runs`
Tạo run và bắt đầu phân tích.
- Body `{"need": "...", "budget_cap_usd": 20}`. `need` từ 20 đến 5000 ký tự. `budget_cap_usd` tùy chọn, từ 1 đến 200.
- `201 {"run_id": "run-20261223-001", "status": "analyzing"}`
- 409 `no_ready_snapshot`.
- Trong một transaction: tạo `runs`, task `analyze`, event `run_created`. `need.md` được ghi vào kho artifact sau khi có `run_id` và trước khi commit transaction. Transaction hỏng thì file thừa vô hại.
- 503 `repo_unavailable` khi không lấy được `main` của một repo, `details.repo` nêu tên.

### O6. `GET /api/runs?status=&limit=`
`200 {"items": [{"run_id", "need_summary", "status", "needs_owner", "stop_reason", "spent_usd", "budget_cap_usd", "prs", "created_at", "updated_at"}]}`.
- `need_summary`: 120 ký tự đầu của need.
- `prs: [{"repo", "number", "url", "status"}]`, theo thứ tự merge. Chưa có PR thì rỗng.
- `needs_owner` là `true` khi `awaiting_review`, `stopped`, hoặc đang chờ duyệt PR.
- `limit` từ 1 đến 200, mặc định 50. Mới nhất trước.

### O7. `GET /api/runs/{run_id}`
Như O6 nhưng `need` đầy đủ, thêm:
- `repos: [{"repo", "base_sha", "head_sha", "changed"}]`, theo thứ tự merge.
- `merge_progress: {"merged": ["supplier-api"], "remaining": ["invoice-app"]}`, hoặc `null` khi chưa có PR nào được merge.
- `tasks: [{"task_id", "kind", "design_task_id", "repo", "status", "attempt_no", "started_at", "finished_at", "cost_usd", "error"}]`
- `failures: [{"step", "origin", "ac_ids", "summary", "created_at"}]`
- `rounds: {"code": 1, "ui_script": 0, "design": 0, "acceptance": 0, "rule_changed": 0, "total": 1}`
- `stop_report` hoặc `null`.

### O8. `GET /api/runs/{run_id}/review`
Dữ liệu cho trang review. Trong ví dụ, `Source` là đối tượng mô tả ngay bên dưới. 409 `not_reviewable` nếu run chưa từng tới `awaiting_review`.

```json
{
  "run_id": "...", "revision": 0, "can_decide": true,
  "ac_hash": "...", "cases_hash": "...",
  "current_process": [{"step": 1, "text": "...", "sources": [Source]}],
  "exceptions": [{"text": "...", "sources": [Source], "handled_by": ["AC-04"]}],
  "acceptance_criteria": [{
    "id": "AC-03", "title": "...", "given": "...", "when": "...", "then": "...",
    "change": "new", "sources": [Source], "flag_keys": ["..."],
    "test_cases": [{"id": "TC-07", "title": "...", "input": {}, "expected_data": [], "expected_screen": {},
                    "visibility": "visible", "rationale": "...", "change": "new"}]
  }],
  "removed": [{"id": "AC-02", "title": "..."}],
  "flags": [{"key": "...", "type": "conflict", "question": "...", "sources": [Source],
             "options": [{"id": "a", "label": "...", "rule_ref": "..."}], "recommended": "a",
             "answer": null, "affects": ["AC-03"]}],
  "documents_checked": [{"wi_id": "...", "title": "...", "used": true, "reason": "..."}],
  "replaced_test_cases": [{"case_ref": "...", "title": "...", "reason": "..."}],
  "out_of_scope": ["..."],
  "warnings": ["..."]
}
```

- `Source` = `{"rule_ref", "wi_id", "wi_title", "section", "text", "source_file", "source_page"}`, `text` là nguyên văn từ database, không phải do agent chép.
- `change`: `new`, `changed`, `unchanged`, so với lần owner quyết định gần nhất. Lần đầu tất cả là `new`.
- `answer`: điền sẵn nếu lần trước đã trả lời cùng `key` và lựa chọn đó vẫn còn.
- `can_decide` là `true` chỉ khi `status = awaiting_review`.

### O9. `POST /api/runs/{run_id}/review`

```json
{
  "decision": "approved",
  "ac_hash": "...", "cases_hash": "...",
  "flag_answers": {"<key>": {"option_id": "a", "text": null}},
  "notes": [{"target": "AC-03", "note": "..."}]
}
```

- `200 {"status": "designing"}` hoặc `{"status": "analyzing"}`.
- 409 `not_awaiting_review`. 409 `stale_review` khi hash khác hash hiện tại.
- `approved`: mọi cờ phải có câu trả lời, thiếu thì 422 `unanswered_flags`. Mọi câu trả lời phải trùng `recommended`, khác thì 422 `answer_changes_ac`, vì AC đang viết theo đề xuất. `notes` phải rỗng, nếu không 422 `notes_with_approval`.
- `changes_requested`: cần ít nhất một ghi chú, hoặc một câu trả lời khác `recommended`. Không có thì 422 `nothing_to_change`.
- `option_id: "other"` bắt buộc có `text`, 1 đến 1000 ký tự.
- `target` là `id` của AC, test case, hoặc `"general"`.
- Hai request cùng lúc: khóa dòng `runs` bằng `FOR UPDATE`, request sau nhận 409.

### O10. `POST /api/runs/{run_id}/resume`
Chạy tiếp một run `stopped`.
- Body `{"note": "...", "add_budget_usd": 5}`, cả hai tùy chọn. `add_budget_usd` từ 0 đến 100.
- `200 {"status": "..."}`. 409 `not_stopped`. 422 `budget_still_exhausted` nếu trần mới vẫn không đủ cho lần gọi kế tiếp.

### O11. `POST /api/runs/{run_id}/cancel`
- Body `{"confirm_partial_merge": false}`, tùy chọn.
- 409 `partially_merged` khi đã có PR được merge nhưng còn repo chưa merge, và `confirm_partial_merge` không phải `true`. `details` là `merge_progress`. Hủy không hoàn tác phần đã merge.
- `200 {"status": "cancelled"}`. 409 `already_finished` khi `merged` hoặc `cancelled`. 409 `merge_in_progress` khi task `merge` đang `running`.

### O12. `GET /api/runs/{run_id}/events?after=&limit=`
- `200 {"items": [Event], "last_event_id": 120}`, theo `event_id` tăng dần. `limit` tối đa 500, mặc định 200.

### O13. `GET /api/runs/{run_id}/evidence?commit_set=`
- Không có `commit_set`: lấy bộ commit mới nhất có bằng chứng.
- `200 {"commit_set": "...", "commits": {"invoice-app": "..."}, "available_sets": ["..."], "items": [{"evidence_id", "stage", "case_ref", "ac_id", "data_ok", "screen_ok", "mismatches", "error", "regression": false, "shots": [{"step": "after", "url": "/api/evidence/12/shots/1"}]}]}`

### O14. `GET /api/evidence/{evidence_id}/shots/{index}`
- Trả `image/png`. Đường dẫn file lấy từ database, không nhận tên file từ client. 404 `shot_not_found`.

### O15. `POST /api/runs/{run_id}/pr-approval` (chỉ T30)
- Duyệt mọi PR đang mở của run trong một lần.
- Body `{"commit_set": "..."}`. 200 khi ghi nhận. 409 `pr_approval_disabled`, `not_waiting_for_pr`, hoặc `stale_commit_set`.

## Trang web

| Đường dẫn | Nội dung |
|---|---|
| `/login` | Nhập owner token |
| `/` | Danh sách run. Run cần owner nằm trên cùng |
| `/runs/new` | Nhập need |
| `/runs/{run_id}` | Tiến độ, task board, lỗi, số vòng, chi phí, ảnh, PR của từng repo, tiến độ merge, nút chạy tiếp và hủy |
| `/runs/{run_id}/review` | Review AC, test case và cờ |

Trang lấy dữ liệu bằng `fetch` từ Owner API. Mọi chuỗi đưa vào trang bằng `textContent`, không dùng `innerHTML`, vì nội dung do agent và WI tạo ra.
