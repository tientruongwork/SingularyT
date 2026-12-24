# Autonomous PDLC: thiết kế từ business need đến PR merged

- **Trạng thái:** đã duyệt 2026-12-23. Tên role và đầu vào được đồng bộ với [agent-roles.md](agent-roles.md) sau khi duyệt.
- **Ngày:** 2026-12-23
- **Thay đổi sau khi duyệt:** 2026-12-24, một run chạm được nhiều repo. Xem mục 12.1. Cùng ngày, phần chạy agent không còn gắn với Claude Code, xem mục 9. Chi tiết nằm ở [contract](build/README.md).
- **Sơ đồ:** [canvas](https://claude.ai/artifact/QaU5JNTUXWDDmqRWmbsvhm)
- Mục có dấu **[ĐX]** là đề xuất của Claude, bạn chưa quyết. Danh sách đầy đủ ở mục 16.

## 1. Mục đích

Bạn đưa một business need bằng lời thường. Hệ thống agent tự phân tích, thiết kế, viết code, test, sửa lỗi và merge PR. Bạn chỉ review một lần: AC (acceptance criteria) và test case.

Sản phẩm chủ yếu là chuyển việc làm tay thành tự động. Vì vậy hiểu đúng cách làm hiện tại quan trọng hơn nghĩ ra tính năng mới. Kiến thức đó nằm rải rác trong rất nhiều work instruction (WI).

### Mục tiêu

1. Một need đi hết đường đến PR merged, bạn chỉ thao tác ở bước nhập need và bước review.
2. Mỗi AC truy ngược được về đoạn WI gốc, và truy xuôi được đến test, ảnh màn hình và PR.
3. Rule mâu thuẫn hoặc thiếu được đưa ra cho bạn thấy. Agent không tự chọn rồi im lặng.
4. Nhiều run chạy cùng lúc mà không làm hỏng việc của nhau.

### Không làm trong bản này

CI/CD, security, deployment, tìm kiếm theo nghĩa (vector), Temporal, phân quyền người dùng.

### Coi là thất bại, dù phần mềm vẫn chạy

- PR merged nhưng sai nghiệp vụ mà không có dấu hiệu nào cho bạn thấy.
- Agent sửa AC hoặc test case đã duyệt để test đạt.
- Ảnh màn hình đẹp nhưng dữ liệu lưu sai.
- Hệ thống gọi bạn liên tục.

## 2. Ràng buộc

- Không dùng MCP.
- Agent không chat với nhau. Chúng bàn giao bằng file có schema.
- KB gồm nhiều file rải rác, không gộp thành một file.
- Postgres là nơi duy nhất giữ trạng thái. Git giữ nội dung.
- 2 Builder chạy song song trong mỗi run.
- Test UI chạy ở local và có ảnh màn hình.

## 3. Các phương án đã xem xét

| Phương án | Được | Mất | Kết quả |
|---|---|---|---|
| **A. Orchestrator Python + Postgres** | Ít service, trạng thái ở một chỗ, dễ đọc và gỡ lỗi | Tự viết phần nhận task, heartbeat, chạy lại | **Bạn chọn** |
| B. Temporal + Postgres | Chờ nhiều ngày và chạy lại sau crash có sẵn | Thêm service, trạng thái dễ nằm ở hai nơi | Xem lại khi có nhiều run chờ dài ngày |
| C. Một agent chính điều khiển subagent | Dựng nhanh nhất | Trạng thái nằm trong context, khó chạy lại, khó truy vết | Loại, không hợp quy mô enterprise |

## 4. Tổng quan

```
WI (.docx .pdf .md) -> Bộ nạp -> Kho rule (Postgres) <-> Agent soát rule
                                      |
                                      | REST API
                                      v
Bạn: need -> Analyst -> test-designer -> BẠN REVIEW -> Architect
                                                             |
             +-----------------------------------------------+
             v
   2 Builder + ui-test-author -> Gộp code -> Kiểm tra code
             -> Test UI + ảnh -> Reviewer mở PR -> Tự merge -> PR merged

Lỗi ở bất kỳ bước nào sau review -> Agent phân loại lỗi -> trả về đúng nơi
```

| Thành phần | Công nghệ | Nhiệm vụ |
|---|---|---|
| `api` | FastAPI | REST API cho rule, trang nhập need, trang review, trang task board |
| `orchestrator` | Code Python, không phải AI agent, chạy nhiều tiến trình | Nhận task, gọi agent, kiểm tra đầu ra, chuyển trạng thái |
| `db` | Postgres trong Docker | Trạng thái, rule, khóa file, nhật ký |
| `agent runner` | Agent CLI do owner chọn, trong Docker | Chạy một agent với context sạch |
| `ui runner` | Playwright | Chạy app ở local, kiểm tra dữ liệu, chụp ảnh |
| `forge` | `git` và `gh` | Branch, PR, merge |

### Các repo tách nhau

| Repo | Nội dung | Vì sao tách |
|---|---|---|
| `pdlc` | Mã nguồn của hệ thống agent | Agent không được sửa chính hệ thống |
| `pdlc-artifacts` | Spec, AC, test case, thiết kế, kết quả của từng run | Chứa test case ẩn, Builder không được thấy |
| `invoice-app` | App mẫu, nơi PR được merge | Đây là sản phẩm |

Cả ba nằm trong `AutonomousAILearning/`. Chỉ `invoice-app` cần đưa lên GitHub. Sản phẩm thật gồm một hoặc nhiều repo, nằm ngoài thư mục này và được khai báo trong `config.yaml`.

```
AutonomousAILearning/
  docs/                      tài liệu này
  pdlc/
    src/pdlc/                api, orchestrator, kb, agents, gates, forge, evidence
    prompts/                 một file cho mỗi agent
    migrations/              SQL
    tests/
    config.yaml
    docker-compose.yml
  pdlc-artifacts/runs/<run_id>/
  work-instructions/         18 file mẫu, theo thư mục từng phòng ban
  invoice-app/
  answer-key/                đáp án để chấm hệ thống, không agent nào đọc được
```

## 5. Knowledge base

### 5.1 Nạp tài liệu

Bộ nạp là code, không dùng LLM, để không làm sai lời gốc.

1. Đọc `.docx`, `.pdf` (có lớp chữ), `.md`.
2. Tách theo tiêu đề và số mục. Mỗi mục là một rule, giữ **nguyên văn**.
3. Ghi lại vị trí gốc: file, mục, trang nếu có.
4. Tìm tham chiếu sang WI khác (ví dụ `WI-PAY-012`) và lưu thành link.
5. **Kiểm tra không mất chữ:** ghép các mục lại phải bằng văn bản đã trích. Khác nhau thì báo lỗi nạp cho file đó. Kiểm tra này chưa bắt được chữ mà thư viện đọc PDF hoặc Word bỏ sót, nên bộ nạp còn báo file có trang trống hoặc có ảnh.

Mỗi rule có: `rule_id` (ví dụ `WI-PAY-012#3.2`), `version`, `content_hash`, `text`, `domain`, `owner`, `effective_from`, `effective_to`, `source_file`, `source_section`.

Nội dung đổi thì `version` tăng, `rule_id` giữ nguyên. Version cũ không bị xóa.

**Snapshot:** mỗi lần nạp tạo một `snapshot_id`. Mỗi run ghim một snapshot, nên mọi agent trong run đọc cùng một bộ rule. Việc nạp chạy bằng lệnh, và tự chạy ngay trước mỗi lần merge. Nếu rule được trích đã đổi, run chuyển sang ghim snapshot mới khi quay về Analyst.

### 5.2 Agent soát rule

Chạy sau mỗi lần nạp, chỉ trên rule mới hoặc đã đổi cùng các rule liên quan (cùng từ khóa hoặc có link). Agent gắn cờ, không sửa rule:

| Cờ | Nghĩa |
|---|---|
| `conflict` | Hai rule nói khác nhau về cùng một việc |
| `missing` | Rule dẫn tới WI hoặc trường hợp không tồn tại trong kho |
| `ambiguous` | Có thể hiểu hai cách |
| `outdated` | Hết hiệu lực, hoặc bị WI mới hơn thay |

Mỗi cờ phải trích nguyên văn các đoạn liên quan. Code kiểm tra đoạn trích có thật.

### 5.3 REST API cho agent

Chỉ đọc. Mỗi lần gọi mang token của task, server tự lấy snapshot theo run.

| Endpoint | Trả về |
|---|---|
| `GET /kb/rules?q=&domain=&limit=` | Rule khớp từ khóa, kèm cờ |
| `GET /kb/rules/{rule_id}` | Nguyên văn và nguồn |
| `GET /kb/rules/{rule_id}/links` | Rule mà nó dẫn tới, và rule dẫn tới nó |
| `GET /kb/documents` | Danh mục WI: mã, tên, domain, chủ sở hữu |
| `GET /kb/documents/{wi_id}` | Toàn bộ mục của một WI |

Tìm kiếm dùng full-text và `pg_trgm` của Postgres, có bỏ dấu tiếng Việt. Agent gọi qua lệnh nhỏ `kb` có sẵn trong container. Mọi lần gọi được ghi log.

Token giới hạn theo task, nhưng không khóa vào một quy trình. Rule dùng chung giữa các phòng ban vẫn đọc được.

## 6. Các bước của một run

| # | Bước | Ai | Đầu vào | Đầu ra |
|---|---|---|---|---|
| 1 | Nhập need | Bạn | Lời thường | `need.md` |
| 2 | Phân tích | `process-analyst` | need, REST API | `spec.yaml` |
| 3 | Viết test case | `test-designer` | spec, rule được trích | `test_cases.yaml` |
| 4 | **Review** | **Bạn** | Trang review | Duyệt hoặc yêu cầu sửa |
| 5 | Thiết kế | `solution-architect` | spec đã duyệt, test case hiện, tên trường của mọi test case, rule được trích, repo ở `base_sha` | `design.yaml` |
| 6a | Viết code | 2 `builder` | design, AC, test case hiện, repo | Code trong `owned_files`, orchestrator commit |
| 6b | Viết script UI | `ui-test-author` | AC, test case hiện, tên trường, phần UI trong design | Script Playwright |
| 7 | Gộp code | Code | Branch của các task | Branch `run/<run_id>` |
| 8 | Kiểm tra code | Code | Branch của run | Kết quả lint và unit test |
| 9 | Test UI | Code | App chạy ở local, mọi test case hiện, ẩn và hồi quy | Kết quả dữ liệu và ảnh |
| 10 | Review code | `code-reviewer` | Diff, AC, design, kết quả, ảnh | Duyệt thì orchestrator mở PR, không thì danh sách lỗi |
| 11 | Tự merge | Code | PR | **PR merged** |

Bước 6b không có trên canvas. Script UI chỉ viết được khi đã có thiết kế màn hình, nên việc này thuộc một role riêng, `ui-test-author`, chạy sau `solution-architect`. Tách khỏi `test-designer` để mỗi role chỉ có một trách nhiệm, và để người viết script không thấy test case ẩn.

### 6.1 Nội dung file bàn giao

Mỗi file có JSON Schema. Code kiểm tra trước khi bước sau chạy. Sai schema thì chính agent đó sửa, tối đa 2 lần. Sau đó run dừng và báo bạn.

**`spec.yaml`**
- `current_process`: từng bước làm tay hiện tại, mỗi bước có `rule_refs`.
- `exceptions`: các ngoại lệ, có `rule_refs`.
- `acceptance_criteria`: `id`, `given`, `when`, `then`, `rule_refs` dạng `rule_id@version`.
- `flags`: rule mâu thuẫn hoặc thiếu có ảnh hưởng, kèm các lựa chọn và đề xuất.
- `documents_checked`: WI đã xem, được dùng hay bị loại, và lý do. Bạn dùng mục này để thấy WI bị sót.
- `replaced_test_cases`: test case của run trước bị need này thay thế, kèm lý do.
- `out_of_scope`.

**`test_cases.yaml`**
- `id`, `ac_id`, `input`, `expected_data`, `expected_screen`, `visibility` (`visible` hoặc `hidden`).
- Mỗi AC có ít nhất một ca đúng và một ca biên hoặc ca lỗi.
- **[ĐX]** Khoảng 30% là ca ẩn.

**`design.yaml`**
- `tasks`: `id`, `repo`, `depends_on`, `owned_files`, `ac_ids`. Mỗi task thuộc đúng một repo.
- `api_contract`, `data_contract`.
- `ui_contract`: màn hình, đường dẫn, `data-testid` của từng phần tử cần test.
- `field_map`: nối tên trường nghiệp vụ trong test case với cột dữ liệu và phần tử màn hình.
- Code kiểm tra: không có vòng phụ thuộc, mọi AC có task, hai task chạy song song không cùng sở hữu một file.

### 6.2 AC và test case bị khóa sau khi duyệt

Khi bạn duyệt, hệ thống lưu hash của phần `given`, `when`, `then` trong mọi AC và của toàn bộ test case. Bước 8, 9 và 11 so lại hash. Khác hash thì run không đi tiếp được. Muốn đổi thì phải quay lại bước 4.

`rule_refs` không nằm trong hash. Nhờ vậy, khi một rule có version mới mà AC và test case không đổi, Analyst chỉ cập nhật tham chiếu và bạn không phải review lại.

## 7. Trang review

Trang web ở local. Trên một màn hình, với mỗi AC:

```
AC-03  Lệch tiền trong ngưỡng thì tự khớp              [Đạt] [Cần sửa]
-----------------------------------------------------------------------
AC                              | Đoạn gốc
Given hóa đơn lệch PO 400 VND   | WI-PAY-012, mục 3.2, bản 2
When chạy đối soát              | "Chênh lệch không quá 500 đồng được
Then trạng thái là "Đã khớp"    |  chấp nhận, trừ hóa đơn ngoại tệ."
-----------------------------------------------------------------------
Test case        Đầu vào              Kết quả đúng      Loại
TC-07            lệch 400 VND         Đã khớp           hiện
TC-08            lệch 501 VND         Chờ xử lý tay     ẩn
-----------------------------------------------------------------------
! Mâu thuẫn: WI-ACC-004 mục 2.1 ghi ngưỡng 1.000 đồng
  ( ) 500 theo WI-PAY-012   ( ) 1.000 theo WI-ACC-004   ( ) Khác: ____
```

- Nút **Duyệt** chỉ bật khi mọi cờ đã có câu trả lời.
- **Cần sửa** kèm ghi chú, trả về Analyst. Analyst và `test-designer` chạy lại, bạn chỉ xem phần đổi.
- AC được viết theo phương án mà Analyst đề xuất. Bạn chọn phương án khác thì AC và test case liên quan được viết lại, và bạn xem phần đổi trước khi duyệt.
- Câu trả lời cho cờ được lưu và áp dụng cho run đó. Nó không tự sửa WI. Trang có danh sách để bạn báo chủ WI sửa bản gốc.
- Đầu trang có cách làm hiện tại và danh sách WI đã xem.

## 8. Task board và điều phối

### 8.1 Bảng chính

| Bảng | Giữ gì |
|---|---|
| `runs` | Trạng thái, `snapshot_id`, hash đã duyệt, ngân sách |
| `run_repos`, `run_prs` | Commit và PR của từng repo trong run |
| `tasks` | Vai trò, trạng thái, số lần chạy, `worker_id`, `lease_until`, `attempt_no` |
| `task_deps` | Task nào chờ task nào |
| `file_locks` | `(run_id, repo, path)` là khóa duy nhất, kèm `task_id` |
| `reviews` | Quyết định của bạn, ghi chú, câu trả lời cho cờ |
| `failures` | Lỗi, bằng chứng, nơi gây lỗi, số vòng |
| `evidence` | AC, test case, đường dẫn ảnh, kết quả dữ liệu, commit |
| `events` | Nhật ký mọi lần đổi trạng thái, chỉ thêm, không sửa |
| `documents`, `rules`, `rule_links`, `flags`, `snapshots` | Kho rule |

**Trạng thái run:** `analyzing` → `awaiting_review` → `designing` → `building` → `verifying` → `reviewing` → `merging` → `merged`. Ngoài ra có `stopped` và `cancelled`.

**Trạng thái task:** `blocked` → `ready` → `running` → `succeeded` hoặc `failed`. Ngoài ra có `cancelled`.

### 8.2 Nhận task an toàn

- Mỗi tiến trình orchestrator nhận task bằng `FOR UPDATE SKIP LOCKED`. Trong cùng transaction, nó ghi các file vào `file_locks`. Trùng file thì transaction bị hủy và tiến trình đó thử task khác.
- Lease 2 phút, heartbeat mỗi 30 giây.
- Mỗi lần nhận task tăng `attempt_no`. Kết quả chỉ được ghi khi `attempt_no` còn khớp. Tiến trình cũ sống lại không thể ghi đè.
- Tiến trình chết: lease hết hạn, task về `ready`. Lần crash cũng được đếm. Quá 3 lần thì run dừng.
- Code của mỗi task được gộp vào branch của run ngay khi task đạt. Task phụ thuộc chỉ chuyển sang `ready` sau lần gộp đó và bắt đầu từ branch của run, nên luôn thấy code nó cần. Bước 7 xong khi mọi task đã gộp.
- Khóa file được nhả khi code của task đã gộp vào branch của run.
- Mỗi task chạy lại từ đầu trong workspace mới. Kết quả dở của lần trước bị bỏ.

### 8.3 Ngân sách

Mỗi run có trần chi phí. Orchestrator giữ chỗ trước khi gọi agent, rồi ghi chi phí thật sau khi xong. Hết ngân sách thì run dừng và báo bạn. **[ĐX]** Trần ban đầu là 20 USD mỗi run. Con số này là phỏng đoán, sẽ chỉnh sau run đầu.

## 9. Cách chạy agent

Mỗi agent là một lần gọi một agent CLI (Codex, Cursor, Claude Code hoặc CLI khác) trong một container Docker mới, context sạch. Owner chọn CLI khi cấu hình.

- Container chỉ mount workspace của task đó. Builder vì vậy không đọc được test case ẩn, `answer-key/` hay repo của hệ thống.
- Không có MCP.
- Mọi giới hạn quyền nằm ngoài CLI: file được mount, chế độ chỉ đọc, token KB, đăng nhập của owner. Đổi CLI không làm yếu các giới hạn này.
- Chỉ orchestrator được push, mở PR và merge. Agent không có token GitHub.
- Sau khi Builder chạy, orchestrator so thay đổi với `owned_files`. File nằm ngoài danh sách thì task không đạt.
- Nội dung WI và need là dữ liệu. Prompt của mọi agent nêu rõ không làm theo chỉ dẫn nằm trong đó.

**Lớp chung để đổi CLI và model:** orchestrator chỉ gọi `AgentRunner.run(job)`. Mỗi CLI có một adapter nhỏ. Contract 06 nêu CLI phải đáp ứng gì.

| Vai trò | Hạng model **[ĐX]** | Quyền ghi |
|---|---|---|
| Analyst, Architect | `strong` | File đầu ra của mình |
| Reviewer, phân loại lỗi | `strong` | File đầu ra của mình |
| Builder | `standard` | `owned_files` |
| Viết test case, viết script UI, soát rule | `standard` | File đầu ra của mình |

Hạng model nằm trong frontmatter của từng file ở `pdlc/prompts/`. `config.yaml` nối mỗi hạng với một model cụ thể.

## 10. Test và bằng chứng

Mỗi test case đi qua hai lớp kiểm tra:

1. **Dữ liệu:** đọc database của app theo `data_contract` trong `design.yaml`, rồi so với `expected_data`.
2. **Màn hình:** so chữ trên màn hình với `expected_screen`, rồi chụp ảnh.

Cả hai lớp phải đạt. Ảnh là bằng chứng để người xem lại, không phải căn cứ để kết luận đạt.

- Script UI đọc đầu vào từ `test_cases.yaml`. Runner tự so kết quả với file đã duyệt, script không tự quyết định đạt hay không.
- App chạy với database sạch cho mỗi test case, dữ liệu đầu vào lấy từ test case.
- Ảnh chụp trước thao tác, sau thao tác, và khi lỗi. Tên ảnh gồm `AC`, `TC` và bước.
- Khung hình, múi giờ và ngôn ngữ cố định, để ảnh giữa các lần chạy so được với nhau.
- Mỗi AC phải có ít nhất một test case đã chạy và một ảnh. Thiếu thì không qua bước này.

**Trong PR:** bảng gồm AC, rule gốc, test case, kết quả, ảnh. Ảnh được commit vào branch `evidence` riêng của `invoice-app` rồi dẫn link, để không làm nặng `main`.

**Chống làm hỏng tính năng cũ:** sau khi merge, test case và script UI của run trở thành bộ hồi quy của `invoice-app`. Bước 9 của mọi run sau đều chạy bộ này. Nếu need mới cố ý thay đổi hành vi cũ, Analyst phải nêu test case cũ nào bị thay, và bạn thấy điều đó ở trang review.

Builder tự viết unit test cho code của mình. Unit test không thay thế test case đã duyệt.

## 11. Khi có lỗi

Agent phân loại lỗi đọc bằng chứng và chọn một nơi gây lỗi:

| Nơi gây lỗi | Trả về | Chạy lại từ | Cần bạn |
|---|---|---|---|
| Code | Builder giữ file liên quan | Bước 6 | Không |
| Script UI | `ui-test-author` | Bước 6b | Không |
| Thiết kế | Architect | Bước 5 | Không |
| AC hoặc test case | Analyst | Bước 2, rồi bước 4 | Có, phần đổi |
| Rule đã đổi | Analyst | Bước 2 | Chỉ khi AC hoặc test case đổi |
| Hạ tầng (Docker, mạng, GitHub) | Chạy lại chính bước đó | Bước đó | Không |

- Tối đa **3 vòng cho mỗi nơi gây lỗi**. **[ĐX]** Tổng tối đa 6 vòng cho mỗi run. Bộ đếm về 0 khi bạn review lại.
- Lỗi hạ tầng không tính vào số vòng. Nó dùng giới hạn 3 lần của mục 8.2.
- Quá giới hạn thì run `stopped`. Bạn nhận báo cáo: AC nào chưa đạt, đã thử gì, bằng chứng, và đề xuất tiếp theo. Bạn chọn chạy tiếp kèm ghi chú, hoặc hủy run.
- Lỗi ở test case ẩn: Builder chỉ được biết AC nào sai và mô tả hành vi sai, không thấy đầu vào hay kết quả đúng.

## 12. Merge

Mỗi sản phẩm chỉ có một run merge tại một thời điểm, giữ bằng hàng đợi trong Postgres.

1. Lấy `main` mới nhất, gộp vào branch của run. Xung đột thì tạo task sửa cho Builder.
2. So version các rule được trích với snapshot mới nhất. Rule đã đổi thì trả về Analyst.
3. So hash AC và test case đã duyệt.
4. Nếu `main` đã đổi so với lần test trước, chạy lại toàn bộ bước 8 và 9. Nếu phải sửa xung đột, chạy lại cả bước 10.
5. Merge đúng commit vừa test. Commit khác thì không merge.

Khóa file chỉ có tác dụng trong một run. Giữa các run, bước 1 và 4 là lớp bảo vệ.

`require_human_pr_approval` trong `config.yaml` mặc định là `false`. Bật lên thì hệ thống chờ một người duyệt PR trước bước 1. Nhiều ngân hàng yêu cầu người thứ hai duyệt code.

### 12.1 Một need chạm nhiều repo

Thêm ngày 2026-12-24, sau khi bản đầu được duyệt.

- `config.yaml` khai báo các repo của sản phẩm và repo nào gọi API của repo nào. Mỗi run ghim commit của mọi repo.
- Bạn vẫn chỉ review AC và test case một lần, dù run chạm bao nhiêu repo.
- Architect chốt API giữa các repo. Mỗi builder ghi một repo, và chỉ đọc các repo liền kề.
- Bước 9 chạy mọi repo cùng nhau, đúng commit của run.
- Mỗi repo bị sửa có một PR, các PR link tới nhau. Mọi PR phải merge được thì mới bắt đầu merge, repo được phụ thuộc đi trước.

**Merge nhiều repo không nguyên tử.** Run có thể merge xong repo thứ nhất rồi gặp lỗi ở repo thứ hai. Vì vậy thay đổi API phải tương thích ngược: chỉ thêm mới, phần cũ bỏ ở run sau. Hệ thống không tự revert. Nó chạy tiếp phần còn lại, hoặc dừng và báo repo nào xong, repo nào chưa.

Lần chạy thật đầu tiên vẫn chỉ dùng `invoice-app`. Sau đó thử 2 repo, rồi 5 repo.

## 13. Dữ liệu cho lần chạy thử

**App mẫu `invoice-app`:** FastAPI, HTML render từ server, SQLite. Bản gốc có danh sách hóa đơn, danh sách PO và màn hình đối soát **bằng tay**.

**Need đầu tiên:** "Nhân viên kế toán đang so từng hóa đơn với PO bằng tay. Hãy tự động hóa việc này, ca nào không chắc thì để người xử lý."

**18 work instruction giả lập**, tiếng Việt, chia cho các phòng thanh toán, kế toán, mua hàng, thuế. Có cả `.docx`, `.pdf` và `.md`. Cài sẵn các bẫy:

| Bẫy | Kiểm tra điều gì |
|---|---|
| Hai WI ghi ngưỡng lệch khác nhau | Phát hiện mâu thuẫn |
| Ngoại lệ nằm ở WI của phòng khác, chỉ đến được qua link | Đi theo link |
| WI dẫn tới một WI không tồn tại | Phát hiện thiếu |
| Một WI cũ đã có bản thay thế | Bỏ rule hết hiệu lực |
| Câu "trừ trường hợp…" nằm giữa đoạn dài | Không mất ngoại lệ |
| 7 WI không liên quan | Không trích bừa |

`answer-key/` ghi các rule và cờ đúng để chấm kết quả.

Dữ liệu là giả lập. Lần chạy này chứng minh hệ thống hoạt động, **chưa** chứng minh nó hiểu đúng nghiệp vụ thật của bạn.

## 14. Thế nào là xong

| # | Tiêu chí | Cách đo |
|---|---|---|
| 1 | Need đầu tiên đi đến PR merged, bạn chỉ thao tác ở bước 1 và 4 | `events` |
| 2 | Tìm được mọi rule cần thiết và mọi cờ đã cài | So với `answer-key/`. Báo số thật, kể cả khi sót |
| 3 | Mọi AC có rule gốc, test đạt, ảnh, và có mặt trong PR | Kiểm tra tự động |
| 4 | Tắt tiến trình orchestrator giữa lúc Builder chạy, run vẫn đi tiếp, không có kết quả trùng | Thử thật |
| 5 | Hai run cùng sửa một vùng code, cả hai merge đúng | Thử thật với need thứ hai |
| 6 | Đổi một WI giữa run, hệ thống phát hiện trước merge | Thử thật |
| 7 | Sửa test case sau khi duyệt thì bị chặn | Thử thật |
| 8 | Cài một lỗi cố ý vào code, hệ thống phát hiện, tự sửa, và ảnh thể hiện cả hai lần | Thử thật |
| 9 | Một need chạm nhiều repo được test cùng nhau và merge đúng thứ tự, tự đi tiếp khi merge dở | Test tự động với 2 và 5 repo, thử thật với 2 repo |

Phần lõi (nhận task, khóa file, hết lease, snapshot, hash, đếm vòng) có test tự động, dùng agent giả nên không tốn chi phí model.

## 15. Thêm sau mà không phải viết lại

| Phần | Chỗ đã chừa sẵn |
|---|---|
| Quyền theo phòng ban | Rule đã có `domain` và `owner`, API đã dùng token theo task |
| Audit | `events` chỉ thêm, có log truy vấn KB |
| Người duyệt PR | `require_human_pr_approval` |
| CI/CD | Bước 8 và 9 là lệnh độc lập, CI gọi lại được |
| Tìm theo nghĩa | Nằm sau `GET /kb/rules`, agent không phải đổi |
| Temporal | Mỗi bước là một hàm chạy lại được từ đầu |

Container trong bản này để cô lập công việc. Nó chưa được rà soát như một lớp bảo mật.

## 16. Đề xuất của Claude để bạn kiểm tra

Bạn chưa quyết các điểm này. Nếu không đổi, tôi làm theo.

1. App mẫu đối soát hóa đơn, 18 WI giả lập.
2. `invoice-app` nằm ở GitHub repo private. Tôi hỏi bạn trước khi tạo.
3. Ba repo tách nhau.
4. Agent chạy bằng một agent CLI trong Docker, chia hạng model như mục 9.
5. Tách việc viết script UI thành role riêng.
6. Khoảng 30% test case là ca ẩn. Bạn vẫn thấy tất cả khi review.
7. Trần 20 USD mỗi run, tối đa 6 vòng sửa mỗi run.
8. Câu trả lời của bạn cho rule mâu thuẫn chỉ áp dụng cho run đó.
9. Ảnh nằm ở branch `evidence`.

## 17. Rủi ro còn lại

- **Review của bạn là chốt nghiệp vụ duy nhất.** AC hoặc kết quả đúng bị sai mà lọt qua thì code sai vẫn tự merge.
- **WI bị sót khó thấy.** `documents_checked` giúp bạn phát hiện, không bảo đảm.
- **WI có thể khác thực tế.** Bước hỏi người đang làm việc đã bỏ, nên khác biệt chỉ lộ ra nếu bạn biết.
- **Nhiều repo có giới hạn.** Chỉ hỗ trợ repo Python chạy bằng `uv`, database SQLite riêng từng repo, nối nhau bằng HTTP API.
- **Phá tương thích API có thể lọt.** Lớp test tự động chỉ mạnh bằng số ca hồi quy đang có.
- **PDF scan không đọc được.** Bản này không có OCR.
- **Agent phân loại lỗi có thể sai.** Giới hạn số vòng chặn việc lặp vô ích, không làm nó đúng hơn.

## 18. Cần từ bạn khi build

- Cài Docker Desktop nếu máy chưa có.
- Chọn agent CLI và model, rồi tự đặt token hoặc API key vào `.env`. App build không nhập hay lưu key.
- Đồng ý trước khi tôi tạo GitHub repo.
