# Bộ máy agent: ai làm gì, ai quyết gì

Định nghĩa đầy đủ của từng agent nằm trong `pdlc/prompts/`. File này chỉ cho thấy toàn cảnh. Khi hai nơi khác nhau, file trong `pdlc/prompts/` là đúng.

## Nguyên tắc tổ chức

1. **Mỗi role một trách nhiệm, một đầu ra.** Không có hai role cùng ghi một file.
2. **Người làm không tự chấm bài mình.** Viết code, viết test và review là ba role khác nhau.
3. **Việc nào code làm chắc chắn được thì không thuê agent.** Điều phối, gộp code, chấm test và merge là code.
4. **Mỗi lỗi có đúng một nơi nhận.**
5. **Owner chỉ quyết nghiệp vụ.** AC, test case và rule mâu thuẫn.

## Sơ đồ

```
                         OWNER (bạn)
             đưa need, review AC và test case
                             |
                  ORCHESTRATOR (code, không phải agent)
        giao task, kiểm tra đầu ra, đếm vòng, gộp code, merge
                             |
     +-----------------+-----+-----------+------------------+
     |                 |                 |                  |
 HIỂU NGHIỆP VỤ     THIẾT KẾ         THỰC HIỆN          KIỂM SOÁT
 rule-auditor       solution-        builder x2         code-reviewer
 process-analyst    architect        ui-test-author     failure-triager
 test-designer
```

## 8 role

| Role | Trách nhiệm duy nhất | Đầu ra | Không được làm |
|---|---|---|---|
| `rule-auditor` | Tìm rule mâu thuẫn, thiếu, mơ hồ, hết hiệu lực | `flags.json` | Chọn rule nào đúng |
| `process-analyst` | Chuyển need thành spec và AC có rule gốc | `spec.yaml` | Tạo quy tắc mới, chọn công nghệ |
| `test-designer` | Viết test case và kết quả đúng | `test_cases.yaml` | Xem code, sửa AC |
| `solution-architect` | Thiết kế và chia task song song | `design.yaml` | Sửa AC, viết code |
| `builder` (2 bản) | Hoàn thành một task bằng code, trong đúng một repo | File trong `owned_files` | Sửa file hay repo khác, sửa contract, merge |
| `ui-test-author` | Viết script thao tác UI và chụp ảnh | `ui/` | Tự kết luận đạt, xem code của builder |
| `code-reviewer` | Quyết định thay đổi có được merge không | `review.json` | Sửa code, tìm nguyên nhân gốc |
| `failure-triager` | Tìm một nơi gây lỗi và giao đúng role | `triage.json` | Sửa bất cứ thứ gì |

8 role, 9 agent trong một run khi tính cả 2 builder. `rule-auditor` chạy theo lần nạp WI, không theo run.

## Ai có quyền quyết định

| Quyết định | Người quyết | Khi không quyết được |
|---|---|---|
| Rule nào đúng khi mâu thuẫn | Owner | Nút Duyệt không bật |
| AC và kết quả đúng | Owner | Run chờ |
| Công nghệ, contract, chia task | `solution-architect` | `blocked`, chuyển `failure-triager` |
| Cách viết code trong một task | `builder` | `blocked`, chuyển `failure-triager` |
| Test đạt hay không | Runner (code) | Không áp dụng |
| Code đủ tốt để merge | `code-reviewer` | `blocked`, chạy lại bước kiểm tra |
| Lỗi thuộc về ai | `failure-triager` | `blocked`, chạy lại để lấy thêm bằng chứng |
| Merge | Orchestrator (code), khi mọi điều kiện đạt | Quay lại bước kiểm tra |
| Dừng run | Orchestrator (code), khi quá số vòng hoặc hết ngân sách | Báo cáo cho owner |

## Ai thấy gì

| | Kho rule | Mã nguồn | Test case hiện | Test case ẩn |
|---|---|---|---|---|
| `rule-auditor` | Toàn bộ | Không | Không | Không |
| `process-analyst` | Toàn bộ | Không | Run cũ | Run cũ |
| `test-designer` | Rule được trích | Không | Tự viết | Tự viết |
| `solution-architect` | Rule được trích | Đọc | Có | Không |
| `builder` | Không | Ghi `owned_files` | Có | Không |
| `ui-test-author` | Không | Không | Có | Không |
| `code-reviewer` | Không | Đọc | Có | Có |
| `failure-triager` | Rule được trích | Đọc | Có | Có |

`code-reviewer` và `failure-triager` thấy ca ẩn, nên cả hai bị cấm nhắc đầu vào hoặc kết quả đúng của ca ẩn trong phản hồi.

## Đo từng role

Số liệu lấy từ `events`, `failures` và `answer-key/`. Chưa đặt chỉ tiêu, vì chưa có run nào để so.

| Role | Đo bằng |
|---|---|
| `rule-auditor` | Số cờ cài sẵn tìm được, số cờ sai |
| `process-analyst` | Số rule cần thiết tìm được, số AC owner yêu cầu sửa |
| `test-designer` | Số test case owner sửa, số lần `failure-triager` kết luận test case sai |
| `solution-architect` | Số lần lỗi quay về thiết kế, số lần builder báo contract thiếu |
| `builder` | Tỷ lệ task đạt ngay lần đầu, số ca ẩn không đạt |
| `ui-test-author` | Số lần lỗi quay về script UI |
| `code-reviewer` | Số lỗi cài sẵn bắt được, số `blocker` sai |
| `failure-triager` | Tỷ lệ giao đúng nơi ngay lần đầu |

## Role cố ý không lập

| Role | Vì sao |
|---|---|
| CEO hoặc điều phối bằng LLM | Orchestrator bằng code làm việc này chính xác hơn, rẻ hơn và chạy lại được |
| Product Manager | Owner đưa need, việc còn lại thuộc `process-analyst` |
| Tech Lead | Bạn đã bỏ bước duyệt thiết kế. Thiết kế được code kiểm tra, rồi được `code-reviewer` xét ở cuối |
| Người gộp code | Git làm. Có xung đột thì `builder` sửa |
| DevOps, SRE, Security | Ngoài phạm vi bản này |

## Cấu trúc chung của một file agent

Theo 8 phần trong PDF tham khảo, luôn đúng thứ tự:

1. Frontmatter: `name`, `model_tier`, `max_turns`, `tools`, `commands`, `kb_access`, `inputs`, `outputs`
2. Role & Responsibility
3. Scope & Boundaries
4. Inputs & Context
5. Tools & Permissions
6. Workflow
7. Output Contract & Definition of Done
8. Guardrails & Escalation

Quy ước: dấu `?` sau tên đầu vào nghĩa là không bắt buộc. Luật áp dụng cho mọi agent nằm ở `_shared.md`, không chép lại vào từng file.

`max_turns` hiện là số ước lượng, sẽ chỉnh sau run đầu.

Kiểm tra cấu trúc:

```powershell
python -m unittest discover -s pdlc/tests
```
