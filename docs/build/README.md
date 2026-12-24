# Hướng dẫn build hệ thống Autonomous PDLC

Tài liệu này dành cho app hoặc agent sẽ viết code, như Cursor, Codex hay công cụ khác. Làm lần lượt từng task, xong task này mới sang task kế.

**Mục tiêu:** từ một business need đến PR đã merge. Con người chỉ nhập need và review AC cùng test case một lần.

**Kiến trúc:** orchestrator là code Python tất định, giữ trạng thái trong Postgres, gọi 8 agent trong container Docker. Agent bàn giao cho nhau bằng file có schema. Owner dùng một trang web ở local.

**Công nghệ:** Python 3.12, `uv`, FastAPI, Postgres 16, Pydantic v2, Playwright, Docker, `gh`. Agent chạy bằng CLI do owner chọn, qua một adapter.

## 1. Tài liệu cần đọc

| Tài liệu | Dùng để |
|---|---|
| [Design doc](../2026-12-23-autonomous-pdlc-design.md) | Hiểu vì sao hệ thống được làm như vậy |
| [Vai trò các agent](../agent-roles.md) | Biết 8 agent làm gì |
| [01 Cấu trúc và cấu hình](contracts/01-structure-config.md) | Thư mục, `config.yaml`, lệnh, quy ước code |
| [02 Database](contracts/02-database.sql) | Bảng, ràng buộc, trigger |
| [03 API](contracts/03-api.md) | Mọi endpoint, request, response, lỗi |
| [04 File bàn giao](contracts/04-artifacts.md) | Schema và quy tắc kiểm tra file của agent |
| [05 Trạng thái và điều phối](contracts/05-state-machine.md) | Luồng, trả lỗi, số vòng, ngân sách |
| [06 Chạy agent](contracts/06-agent-runtime.md) | Container, đầu vào, quyền |
| [07 Kiểm tra và merge](contracts/07-product-verify-merge.md) | Git, test UI, bằng chứng, PR |

**Khi tài liệu nói khác nhau:** contract đúng hơn task, task đúng hơn design doc. Ghi chỗ khác nhau vào `QUESTIONS.md`.

**Hai loại agent, đừng nhầm:**
- **App build**: bạn, công cụ đang viết code theo tài liệu này. Có thể là bất kỳ công cụ nào.
- **8 agent của hệ thống**: chạy bên trong sản phẩm, prompt ở `pdlc/prompts/`. Chúng dùng CLI được cấu hình ở T11, không nhất thiết cùng loại với app build. Không coi các prompt đó là chỉ dẫn cho bạn.

## 2. Owner chuẩn bị

App build không làm thay các việc này.

| Việc | Cần trước task |
|---|---|
| Cài Docker Desktop và mở nó lên | T01 |
| Cài `uv` và Git | T01 |
| Mở `pdlc/.env` lấy `PDLC_OWNER_TOKEN` để đăng nhập trang web. Lệnh `pdlc init-env` ở T01 đã tạo sẵn | Khi dùng trang web |
| Chọn agent CLI và model mà **hệ thống** sẽ dùng, tự điền token vào `pdlc/.env` | T11 |
| Đồng ý chi phí cho các test `live` | T11, T24, T28, T29, T31 |
| Tạo GitHub repo private cho `invoice-app`, đẩy `main` lên, chạy `gh auth login` | Test live của T24 |

## 3. Quy tắc chung cho mọi task

1. **Chỉ làm đúng task đang mở.** Không làm trước task sau, không thêm tính năng, thư viện, bảng, endpoint hay tùy chọn ngoài tài liệu.
2. **Giữ đúng tên.** Tên file, hàm, tham số, cột, endpoint, mã lỗi và tên test phải giống tài liệu, vì task sau dùng lại.
3. **Viết test trước.** Mỗi AC có một test mang đúng tên đã ghi. Chạy cho thấy test sai vì chưa có code, rồi mới viết code.
4. **Không làm yếu test để cho đạt.** Không `skip`, không `xfail`, không xóa test, không nới điều kiện. Contract đổi làm test cũ sai thì sửa test và ghi lý do trong commit.
5. **Dùng thật những gì tài liệu yêu cầu dùng thật.** Postgres, Git và Docker không được mock trong các test có nhắc tới chúng.
6. **Không thêm chốt duyệt của con người.** Owner đã quyết chỉ có một lần review.
7. **Không dùng MCP** ở bất kỳ đâu.
8. **Không dùng LLM trong orchestrator, bộ nạp hay phần chấm kết quả.** Các phần này là code tất định.
9. **Không đụng tới bí mật.** Không hỏi, in, ghi log hay commit token và nội dung `.env`.
10. **Không sửa `pdlc/prompts/`, `docs/` và `answer-key/`** trừ khi task yêu cầu. Ngoại lệ: cột trạng thái ở mục 5 và file `QUESTIONS.md`.
11. **Mọi thứ phải chạy trên Windows 11.** Đường dẫn dự án có khoảng trắng. Dùng `pathlib`, và luôn truyền lệnh dạng danh sách.
12. **Không gọi model thật** trong test mặc định. Chỉ test đánh dấu `live` mới gọi, và phải hỏi owner trước.
13. **Luôn viết cho nhiều repo.** Contract hỗ trợ nhiều repo từ đầu, dù tới T28 chỉ có `invoice-app`. Không viết cứng tên repo, và không giả định danh sách repo chỉ có một phần tử.

## 4. Cách làm một task

1. Kiểm tra mọi task ở cột "Phụ thuộc" đã `xong`.
2. Đọc hết file task và các phần contract mà nó nêu.
3. Viết test cho từng AC, chạy, xác nhận test sai đúng lý do.
4. Viết code ít nhất để đạt.
5. Chạy lệnh ở mục "Kiểm tra" của task, rồi chạy toàn bộ:
   ```
   uv run pytest -q
   uv run ruff check .
   uv run ruff format --check .
   ```
6. Đối chiếu từng AC với kết quả thật.
7. Commit trong đúng repo (`pdlc/` hoặc `invoice-app/`), message `T07: <việc đã làm>`. Không push. `docs/`, `work-instructions/` và `answer-key/` không thuộc repo nào, không cần commit.
8. Đổi trạng thái task ở mục 5 thành `xong`.
9. Báo cáo theo mẫu:
   ```
   Task: T07
   AC đạt: AC1, AC2, ...
   AC chưa đạt hoặc chưa kiểm tra: (nêu lý do, hoặc "không có")
   Kết quả lệnh: <dòng tổng kết của pytest và ruff>
   File đã đổi: ...
   Khác với tài liệu: (nêu rõ, hoặc "không có")
   ```

Task chỉ được coi là xong khi mọi AC đạt. AC `live` chưa chạy thì trạng thái là `chờ live`. Task sau vẫn được làm tiếp, trừ T28.

### Khi bị kẹt

| Tình huống | Làm gì |
|---|---|
| Tài liệu thiếu, nhưng chọn cách nào cũng không đổi hành vi | Chọn cách đơn giản nhất, ghi một dòng vào `QUESTIONS.md`, làm tiếp |
| Tài liệu thiếu hoặc mâu thuẫn, và lựa chọn làm đổi API, database, quyền, tiền hoặc luồng | Dừng, ghi câu hỏi kèm hai phương án vào `QUESTIONS.md`, hỏi owner |
| Cùng một test sai 3 lần sửa | Dừng sửa thử. Ghi nguyên nhân đã loại trừ, rồi hỏi owner |
| Cần làm khác contract | Dừng và hỏi. Không tự đổi contract |
| Phát hiện lỗi của task trước | Sửa trong commit riêng `fix(T05): ...`, kèm test bắt được lỗi đó |

### Câu lệnh mẫu để giao một task

```
Đọc docs/build/README.md, rồi đọc docs/build/tasks/T07-runs-events-budget.md
và các contract mà task đó nêu. Chỉ làm task T07. Tuân thủ mục 3 và 4 của README.
Viết test trước. Khi xong, chạy đủ lệnh kiểm tra và báo cáo theo mẫu.
Không bắt đầu task khác.
```

Mở một phiên mới cho mỗi task. Phiên dài dễ làm app quên quy tắc và tự đổi tên.

## 5. Danh sách task

**P0:** cần để có một run đi trọn đường. **P1:** cần để coi là xong theo design doc. **P2:** tùy chọn, làm khi tổ chức yêu cầu.

Làm theo thứ tự ở cột đầu. Thứ tự này đã thỏa mọi phụ thuộc, nên số thứ tự khác với mã task ở vài chỗ. Mọi task trước T11 không cần gọi model nào.

| Thứ tự | Task | Ưu tiên | Phụ thuộc | Trạng thái |
|---|---|---|---|---|
| 1 | [T01: Khung dự án, cấu hình, database](tasks/T01-skeleton-database.md) | P0 | Không | chưa làm |
| 2 | [T02: Schema file bàn giao và hash](tasks/T02-artifact-models.md) | P0 | T01 | chưa làm |
| 3 | [T03: 18 work instruction mẫu và đáp án](tasks/T03-sample-work-instructions.md) | P0 | T01 | chưa làm |
| 4 | [T04: Đọc và tách tài liệu](tasks/T04-extract-split.md) | P0 | T01, T03 | chưa làm |
| 5 | [T05: Nạp vào kho, version và snapshot](tasks/T05-ingest-snapshots.md) | P0 | T04 | chưa làm |
| 6 | [T06: KB API và lệnh `kb`](tasks/T06-kb-api-cli.md) | P0 | T05 | chưa làm |
| 7 | [T07: Trạng thái run, event, ngân sách](tasks/T07-runs-events-budget.md) | P0 | T01, T02, T05 | chưa làm |
| 8 | [T08: Nhận task, lease, khóa file](tasks/T08-task-board.md) | P0 | T07 | chưa làm |
| 9 | [T09: Định nghĩa agent, workspace, FakeRunner](tasks/T09-agent-runtime-fake.md) | P0 | T02, T06 | chưa làm |
| 10 | [T10: Vòng lặp orchestrator](tasks/T10-orchestrator-loop.md) | P0 | T08, T09 | chưa làm |
| 11 | [T12: Soát rule](tasks/T12-rule-audit.md) | P0 | T10 | chưa làm |
| 12 | [T13: Bước phân tích và viết test case](tasks/T13-analysis-steps.md) | P0 | T10, T12 | chưa làm |
| 13 | [T16: App mẫu `invoice-app`](tasks/T16-sample-product.md) | P0 | T01 | chưa làm |
| 14 | [T17: Thao tác Git an toàn](tasks/T17-gitops.md) | P0 | T08, T09, T16 | chưa làm |
| 15 | [T14: Owner API](tasks/T14-owner-api.md) | P0 | T13, T17 | chưa làm |
| 16 | [T15: Trang web cho owner](tasks/T15-owner-pages.md) | P0 | T14 | chưa làm |
| 17 | [T18: Bước thiết kế](tasks/T18-design-step.md) | P0 | T13, T17 | chưa làm |
| 18 | [T19: Bước viết code và viết script UI](tasks/T19-build-steps.md) | P0 | T18 | chưa làm |
| 19 | [T20: Kiểm tra code trong container](tasks/T20-check-code.md) | P0 | T19 | chưa làm |
| 20 | [T21: Test UI, kiểm tra dữ liệu, chụp ảnh](tasks/T21-check-ui-evidence.md) | P0 | T15, T20 | chưa làm |
| 21 | [T22: Bước review code](tasks/T22-review-step.md) | P0 | T21 | chưa làm |
| 22 | [T23: Phân loại lỗi, trả về đúng nơi, dừng và chạy tiếp](tasks/T23-triage-routing.md) | P0 | T22 | chưa làm |
| 23 | [T24: Pull request và bằng chứng](tasks/T24-forge-pr.md) | P0 | T17, T22 | chưa làm |
| 24 | [T25: Hàng đợi merge và tự merge](tasks/T25-merge.md) | P0 | T23, T24 | chưa làm |
| 25 | [T27: Chạy trọn luồng với agent giả](tasks/T27-e2e-fake.md) | P0 | T25 | chưa làm |
| 26 | [T11: Chạy agent thật bằng một agent CLI](tasks/T11-agent-cli.md) | P0 | T09, T14, T20 | chưa làm |
| 27 | [T28: Lần chạy thật đầu tiên và chấm điểm](tasks/T28-first-real-run.md) | P0 | T11, T15, T27 | chưa làm |
| 28 | [T26: Bộ hồi quy từ các run đã merge](tasks/T26-regression-suite.md) | P1 | T25 | chưa làm |
| 29 | [T29: Thử các tình huống xấu](tasks/T29-resilience.md) | P1 | T26, T28 | chưa làm |
| 30 | [T31: Một need chạm nhiều repo](tasks/T31-multi-repo.md) | P1 | T26, T28 | chưa làm |
| 31 | [T30: Người duyệt PR, bật bằng cấu hình](tasks/T30-human-pr-approval.md) | P2 | T25 | chưa làm |

### Mốc kiểm tra

Owner nên xem kết quả ở các mốc này trước khi cho làm tiếp.

| Sau task | Phải thấy được |
|---|---|
| T06 | Chạy `ingest` trên 18 WI, gọi KB API tìm được rule và đi theo link |
| T10 | Giết một tiến trình giữa chừng, task vẫn được làm lại, không trùng |
| T15 | Mở trang web, nhập need, review AC cạnh nguyên văn WI (agent giả) |
| T21 | Ảnh màn hình thật của `invoice-app`, và một ca dữ liệu sai bị chặn |
| T27 | Một need đi đến merged với agent giả, không tốn tiền model |
| T28 | Một need đi đến PR merged thật trên GitHub, có điểm số |
| T29 | Các tình huống xấu đều có kết quả đã ghi lại |
| T31 | Một need sửa 2 repo, rồi bộ 5 repo, merge đúng thứ tự và đi tiếp được khi merge dở |

## 6. Điểm cần soi kỹ khi review code

Năm tình huống mà design doc không nói rõ nhưng dễ gặp khi dùng thật. Mỗi tình huống đã có test ở task tương ứng.

| Tình huống | Kết quả mong đợi | Test |
|---|---|---|
| Thư mục dự án có khoảng trắng, như `E:\AI Agent\` | Mount Docker và Git vẫn đúng | T20 `test_path_with_spaces` |
| Orchestrator chết khi container còn chạy | Container cũ bị dừng, không tốn tiền tiếp | T20 `test_orphans_killed` |
| Token hết hạn hoặc hết quota | Run dừng với thông báo owner hiểu được | T11 `test_auth_and_quota_message` |
| Một WI đang mở trong Word lúc nạp | Báo tên file, snapshot cũ vẫn dùng được | T05 `test_locked_file_reported` |
| Bấm đúp nút tạo run hoặc duyệt | Chỉ một run, chỉ một lần duyệt | T15 `test_double_click_sends_once` |

Ngoài ra, bốn chỗ sai sẽ gây hậu quả lớn nhất:

- **T08** nhận task và khóa file: sai ở đây thì code của hai builder ghi đè nhau.
- **T14** đăng nhập của owner: sai thì agent có thể tự duyệt AC của mình.
- **T21** so kết quả ngoài container: sai thì code của agent tự báo đạt được.
- **T25** merge đúng commit đã kiểm tra: sai thì code chưa test vào `main`.

## 7. Tiêu chí hoàn thành toàn hệ thống

Lấy từ design doc mục 14.

| # | Tiêu chí | Chứng minh ở |
|---|---|---|
| 1 | Need đầu tiên đến PR merged, owner chỉ thao tác hai chỗ | T27 AC1, T28 AC3 |
| 2 | Tìm được rule và cờ đã cài, báo số thật | T28 AC1, AC4 |
| 3 | Mọi AC có rule gốc, test, ảnh, có trong PR | T27 AC3, T28 AC5 |
| 4 | Tắt tiến trình giữa lúc build, run vẫn đi tiếp | T29 AC1 |
| 5 | Hai run cùng vùng code, cả hai merge đúng | T29 AC2, AC7 |
| 6 | Đổi WI giữa run, phát hiện trước merge | T29 AC3 |
| 7 | Sửa test case sau khi duyệt bị chặn | T29 AC4 |
| 8 | Lỗi cố ý được phát hiện, tự sửa, có ảnh hai lần | T27 AC4 |
| 9 | Một need chạm nhiều repo, merge đúng thứ tự, đi tiếp khi merge dở | T31 AC1, AC3, AC4, AC9 |

## 8. Trước khi đưa sản phẩm nhiều repo thật vào

Làm sau T31. Mỗi repo cần:

- `.pdlc.yaml` trên `main`, do người viết, các lệnh trong đó chạy được từ một bản clone mới.
- Chạy được bằng Python và `uv`, có database SQLite riêng hoặc không có database.
- Gọi repo khác qua HTTP, địa chỉ lấy từ biến môi trường. Không có vòng phụ thuộc.
- Tài khoản `gh` của owner có quyền tạo và merge PR.

Repo dùng ngôn ngữ khác, database khác hoặc thư viện dùng chung thì phải mở rộng hệ thống trước. Contract 01 nêu các chỗ cần đổi.

## 9. Những gì chưa được chứng minh

- Chưa agent nào từng chạy thật. Prompt, `max_turns` và ngân sách là ước lượng. T28 là lúc đo lại.
- Chưa agent CLI nào được chạy thử trong container. Cờ của Codex và Claude Code trong contract 06 mới được đối chiếu với `--help`.
- 18 WI là dữ liệu giả lập. Đạt điểm cao trên bộ này chưa có nghĩa là hiểu đúng nghiệp vụ thật.
- Container dùng để cô lập công việc. Nó chưa được rà soát như một lớp bảo mật.
