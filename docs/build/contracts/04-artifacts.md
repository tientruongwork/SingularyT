# Contract 04: File bàn giao giữa các agent

Mọi schema nằm trong `src/pdlc/models.py`, dùng Pydantic v2, `extra="forbid"`. YAML đọc bằng `yaml.safe_load`. Mỗi file tối đa 1 MB.

Định dạng mã:

| Tên | Regex | Ví dụ |
|---|---|---|
| `RuleRef` | `^WI-[A-Z]+-\d{3}#\d+(\.\d+)*@[1-9]\d*$` | `WI-PAY-012#3.2@2` |
| `AcId` | `^AC-\d{2,3}$` | `AC-03` |
| `CaseId` | `^TC-\d{2,3}$` | `TC-07` |
| `FlagId` | `^F-\d{2}$` | `F-01` |
| `DesignTaskId` | `^D-\d{2}$` | `D-01` |
| `RepoName` | Một `name` trong `product.repos` | `invoice-app` |
| `RepoPath` | `<RepoName>/<đường dẫn POSIX trong repo>` | `invoice-app/src/invoice_app/main.py` |
| `CaseRef` | `<run_id>/<CaseId>` | `run-20261223-001/TC-07` |

## `result.json` (`AgentOutcome`), mọi agent

```json
{"status": "done", "summary": "...", "blocked_on": null, "reason": null}
```
`blocked_on` thuộc `code`, `ui_script`, `design`, `acceptance`, `infra`. Khi `blocked` thì `blocked_on` và `reason` bắt buộc. Khi `done` thì cả hai phải là `null`.

## `feedback.json` (`Feedback`), do orchestrator ghi

```json
{
  "source": "owner",
  "items": [{"target": "AC-03", "problem": "...", "expected": "..."}],
  "flag_answers": [{"rule_refs": ["..."], "question": "...", "answer": "..."}],
  "owner_note": null,
  "previous_errors": []
}
```
`source` thuộc `owner`, `triage`, `validation`, `rule_change`, `merge_conflict`. `previous_errors` là lỗi kiểm tra của lần chạy trước, chỉ dùng với `validation`.

## `flags.json` (`FlagReport`), của `rule-auditor`

```json
{
  "flags": [{
    "type": "conflict",
    "rule_refs": ["WI-ACC-004#2.1@1", "WI-PAY-012#3.2@1"],
    "quotes": [{"rule_ref": "WI-ACC-004#2.1@1", "quote": "không quá 1.000 đồng"},
               {"rule_ref": "WI-PAY-012#3.2@1", "quote": "không quá 500 đồng"}],
    "explanation": "...", "affected_case": "Hóa đơn lệch 700 đồng"
  }],
  "clean_rules": ["WI-TAX-001#2@1"]
}
```
Kiểm tra thêm:
- Mọi `rule_ref` tồn tại trong snapshot. Mỗi `quote` là chuỗi con của `text` sau khi chuẩn hóa khoảng trắng.
- `conflict` có ít nhất 2 `rule_refs` và `affected_case` không rỗng.
- Mọi rule trong `changed_rules.json` có mặt trong `clean_rules` hoặc trong ít nhất một cờ.

## `spec.yaml` (`Spec`), của `process-analyst`

```yaml
title: Tự động đối soát hóa đơn với PO
current_process:
  - {step: 1, text: "Kế toán tìm PO theo số PO trên hóa đơn", rule_refs: ["WI-PAY-012#3.1@1"], flag_ids: []}
exceptions:
  - {text: "Hóa đơn ngoại tệ không tự khớp", rule_refs: ["WI-ACC-009#2.1@1"], handled_by: [AC-04], out_of_scope_reason: null}
acceptance_criteria:
  - id: AC-03
    title: Lệch tiền trong ngưỡng thì tự khớp
    given: Hóa đơn VND lệch PO không quá 500 đồng
    when: Người dùng chạy đối soát
    then: Hóa đơn có trạng thái "Đã khớp"
    rule_refs: ["WI-PAY-012#3.2@1"]
    flag_ids: [F-01]
flags:
  - id: F-01
    type: conflict
    rule_refs: ["WI-ACC-004#2.1@1", "WI-PAY-012#3.2@1"]
    question: Ngưỡng chênh lệch được tự khớp là bao nhiêu?
    options:
      - {id: a, label: "500 đồng", rule_ref: "WI-PAY-012#3.2@1"}
      - {id: b, label: "1.000 đồng", rule_ref: "WI-ACC-004#2.1@1"}
    recommended: a
documents_checked:
  - {wi_id: WI-PAY-012, used: true, reason: "Quy trình đối soát chính"}
replaced_test_cases: []        # [{case_ref, reason}]
out_of_scope: ["Gửi email cho nhà cung cấp"]
```

Kiểm tra thêm:
- Mọi `id` không trùng. Có ít nhất 1 AC và 1 bước trong `current_process`.
- Mọi `RuleRef` có trong snapshot của run, đúng version. Mọi `flag_ids` và `handled_by` tồn tại.
- Mỗi AC và mỗi bước có ít nhất một `rule_refs` hoặc một `flag_ids` trỏ tới cờ `missing`.
- Mỗi ngoại lệ có `handled_by` không rỗng, hoặc có `out_of_scope_reason`.
- Mỗi cờ có từ 2 lựa chọn, `id` khác `other` và không trùng nhau. `recommended` là một trong số đó.
- Cờ của kho (`flags` trong database) thuộc loại `conflict` hoặc `missing` mà có rule được AC trích thì phải xuất hiện trong `spec.flags` với cùng `type` và `rule_refs` chứa các rule đó. Đây là lớp chặn việc agent bỏ qua mâu thuẫn.
- Mọi WI có rule được trích phải có trong `documents_checked` với `used: true`.
- `replaced_test_cases` chỉ chứa `case_ref` còn hiệu lực trong `regression_cases`.

`flag_key` = `sha256(type + "|" + "|".join(sorted(rule_refs)))`, tính bằng code. `rule_refs` rỗng thì nối thêm `question` đã chuẩn hóa như ở mục Hash. Khóa có chứa version, nên rule đang có cờ mà đổi version thì owner phải trả lời lại.

## `test_cases.yaml` (`TestCases`), của `test-designer`

```yaml
test_cases:
  - id: TC-07
    ac_id: AC-03
    title: Lệch 400 đồng thì tự khớp
    input:
      setup:                       # chèn vào database trước khi mở app, theo đúng thứ tự
        - {entity: PO, fields: {"số PO": "PO-1001", "tổng tiền": 10800000}}
        - {entity: hóa đơn, fields: {"số hóa đơn": "HD-1", "số PO": "PO-1001", "tổng tiền": 10800400}}
      action: {"số hóa đơn": "HD-1"}   # truyền vào script UI, có thể rỗng
    expected_data:
      - {entity: hóa đơn, match: {"số hóa đơn": "HD-1"}, values: {"trạng thái": "Đã khớp"}, exists: true}
    expected_screen: {"trạng thái": "Đã khớp"}
    visibility: visible
    rationale: "Lệch 400 không quá 500 theo WI-PAY-012#3.2@1"
```

Kiểm tra thêm:
- Giá trị là chuỗi, số nguyên, `true`/`false` hoặc `null`. Không dùng số thực. Tiền là số nguyên theo đơn vị nhỏ nhất.
- Mỗi AC của spec có ít nhất 2 ca, trong đó ít nhất 1 ca `visible`. `ac_id` phải tồn tại.
- `expected_data` và `expected_screen` không rỗng. `exists: false` thì `values` phải rỗng.
- Tỷ lệ ca `hidden` ngoài khoảng 15% đến 45% chỉ tạo cảnh báo trên trang review.

## `case_fields.json` (`CaseFields`), do orchestrator tạo

```json
{"entities": {"PO": ["số PO", "tổng tiền"], "hóa đơn": ["số hóa đơn", "số PO", "tổng tiền", "trạng thái"]},
 "action": ["số hóa đơn"], "screen": ["trạng thái"]}
```
Gồm tên lấy từ **mọi** ca của run (cả ca ẩn), không kèm giá trị, không kèm số lượng ca. Danh sách sắp theo bảng chữ cái.

## `design.yaml` (`Design`), của `solution-architect`

```yaml
summary: ...
data_contract:
  tables:
    - {repo: invoice-app, name: invoices, columns: [{name: invoice_no, type: TEXT, nullable: false}], change: modified}   # new | modified | existing
api_contract:
  - {repo: invoice-app, method: POST, path: /reconcile, change: new, consumers: [], purpose: "...", request: {}, response: {}, errors: ["..."]}
    # repo: bên cung cấp. consumers: repo khác gọi endpoint này. change: new | extended | existing
ui_contract:
  - repo: invoice-app
    path: /reconcile
    purpose: ...
    elements: [{testid: reconcile-run, kind: button, meaning: "Chạy đối soát"}]
field_map:
  entities:
    hóa đơn: {repo: invoice-app, table: invoices, fields: {"số hóa đơn": invoice_no}, defaults: {currency: VND}}
  action: {"số hóa đơn": invoice-row}      # tên trường -> testid
  screen: {"trạng thái": invoice-status}   # tên trường -> testid
tasks:
  - {id: D-01, repo: invoice-app, goal: "...", depends_on: [], owned_files: ["src/invoice_app/matching.py"], ac_ids: [AC-03]}
satisfied_acs: []              # [{ac_id, reason}], chỉ dùng khi run đã merge một phần
```

Kiểm tra thêm:
- Mọi tên trong `case_fields.json` có trong `field_map`. Bảng và cột trong `field_map` có trong `data_contract`. `testid` có trong `ui_contract`, và không trùng nhau trong cả `ui_contract`.
- Mọi `repo` là `RepoName` có thật. Mỗi task thuộc đúng một repo.
- `consumers` của một endpoint chỉ gồm repo có khai báo `depends_on` tới repo cung cấp nó.
- Task gọi API của repo khác không cần phụ thuộc vào task làm API đó, vì cả hai làm theo `api_contract`.
- Mọi AC có ít nhất một task, hoặc nằm trong `satisfied_acs`. `satisfied_acs` phải rỗng khi run chưa có PR nào được merge. Không có vòng phụ thuộc.
- Hai task mà không task nào phụ thuộc (kể cả bắc cầu) vào task kia thì không được chung một cặp (`repo`, đường dẫn) trong `owned_files`.
- `owned_files` là đường dẫn trong repo của task, tương đối kiểu POSIX, không có `..`, không phải thư mục, không thuộc `protected_paths`.
- Task sở hữu `pyproject.toml` thì cũng phải sở hữu `uv.lock`.
- Từ 1 đến 12 task. Mã `D-99` dành cho orchestrator, architect không được dùng.

## `ui/<ac_id>.py`, của `ui-test-author`

Mỗi AC đúng một file, tên `AC-03.py`, có hàm `run(page, action: dict, shot, url) -> dict`. `url(repo, path)` trả địa chỉ đầy đủ của màn hình, ví dụ `page.goto(url("invoice-app", "/reconcile"))`.
Kiểm tra thêm bằng `ast`: cú pháp đúng, có đúng một hàm cấp cao nhất tên `run` với 4 tham số, có lời gọi `shot("before")` và `shot("after")`, không import gì ngoài `re` và `playwright.sync_api`.

## `review.json` (`CodeReview`), của `code-reviewer`

```json
{
  "decision": "reject",
  "ac_coverage": [{"ac_id": "AC-03", "locations": [{"file": "...", "line": 42}], "evidence_ok": true}],
  "findings": [{"severity": "blocker", "file": "...", "line": 42, "ac_id": "AC-03", "problem": "...", "failure_example": "..."}],
  "pr_summary": "..."
}
```
Kiểm tra thêm: mọi AC có trong `ac_coverage`. `reject` khi và chỉ khi có `blocker`. `severity` thuộc `blocker`, `minor`. `blocker` có `failure_example` không rỗng. `file` là `RepoPath` và tồn tại ở `head_sha`.

## `triage.json` (`Triage`), của `failure-triager`

```json
{
  "origin": "code", "task_id": "D-02", "ac_ids": ["AC-03"],
  "evidence": [{"kind": "code", "ref": "invoice-app/src/invoice_app/matching.py:42", "note": "..."}],
  "why_not_others": "...",
  "feedback": [{"target": "D-02", "problem": "...", "expected": "..."}]
}
```
Kiểm tra thêm: `origin` thuộc `code`, `ui_script`, `design`, `acceptance`, `infra`. `task_id` bắt buộc khi `code` và phải tồn tại trong design. `evidence` và `feedback` không rỗng.

## Hash phần owner đã duyệt (`hashing.py`)

```
canonical(x) = json.dumps(x, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
               sau khi chuẩn hóa mọi chuỗi về Unicode NFC và strip
ac_hash    = sha256(canonical({"acs": [{id, given, when, then} của mọi AC, sắp theo id],
                               "replaced": [case_ref trong replaced_test_cases, đã sắp xếp]}))
cases_hash = sha256(canonical([toàn bộ trường của mọi test case trừ rationale, sắp theo id]))
```
`replaced_test_cases` nằm trong hash để không ca hồi quy nào bị tắt mà owner không biết. `rule_refs` và `rationale` không nằm trong hash, để một version rule mới không đổi nghĩa thì không cần owner duyệt lại.

## Kho artifact (`artifacts.py`)

`pdlc-artifacts/runs/<run_id>/` chứa `need.md`, `spec.yaml`, `test_cases.yaml`, `design.yaml`, `ui/*.py`, `review.json`, `failures/<failure_id>.json`. Mỗi lần ghi là một commit, message `<run_id>: <tên file> (task <task_id>, lần <attempt_no>)`. Chỉ orchestrator và Owner API ghi vào đây, giữ `pg_advisory_lock(hashtext('artifacts'))` trong lúc ghi.
