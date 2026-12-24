# T12: Soát rule

**Ưu tiên:** P0 · **Phụ thuộc:** T10 · **Đọc:** contract 04 (`flags.json`), contract 05, design doc mục 5.2

## Mục tiêu
Rule mới hoặc vừa đổi được `rule-auditor` soát trước khi run nào dùng tới.

## File
- Tạo: `src/pdlc/orchestrator/steps/audit_rules.py`, `tests/orchestrator/test_audit_rules.py`
- Sửa: `src/pdlc/kb/ingest.py`

## Yêu cầu
1. Sau khi nạp: snapshot `auditing`, chia `changed_refs` thành nhóm tối đa 40 rule, giữ rule cùng WI ở cùng nhóm, mỗi nhóm một task `audit_rules`.
2. `changed_refs` rỗng (chỉ có rule bị xóa): `ready` ngay.
3. Cờ agent của snapshot trước được chép sang nếu **mọi** `rule_refs` của nó còn nguyên version trong snapshot mới.
4. Task audit cuối cùng xong thì snapshot `ready`, trong cùng transaction. Một task audit `failed` thì snapshot `failed`.
5. Agent tạo cờ trùng `type` và `rule_refs` với cờ có sẵn: giữ cờ có sẵn.
6. Token KB của `rule-auditor` ghim vào snapshot đang soát, dù snapshot đó chưa `ready`.

## AC
- **AC1.** Nạp lần đầu tạo đủ task cho mọi rule, không WI nào bị tách nhóm (trừ WI có hơn 40 mục). → `test_audit_batches`
- **AC2.** Đổi một mục: đúng một task audit, chỉ chứa rule đó. → `test_only_changed_rules_audited`
- **AC3.** Hai task audit xong cùng lúc: snapshot chuyển `ready` đúng một lần. → `test_ready_once`
- **AC4.** Cờ có `quote` không có thật: đầu ra không hợp lệ, agent chạy lại với lỗi trong `feedback.json`. → `test_fake_quote_rejected`
- **AC5.** Audit thất bại: snapshot `failed`, `current_snapshot` vẫn là bản cũ. → `test_failed_audit_keeps_old_snapshot`
- **AC6.** Cờ cũ được chép khi rule không đổi, và không được chép khi một rule trong đó đã đổi. → `test_flag_carry_over`
- **AC7.** Vượt `audit_cap_usd`: snapshot `failed`, lỗi nêu rõ ngân sách. → `test_audit_budget`

## Kiểm tra
`uv run pytest tests/orchestrator/test_audit_rules.py tests/kb -q`

Lưu ý: test của T05 mong `ready` ngay sau khi nạp. Sửa các test đó để chạy các task audit bằng `FakeRunner`, không bỏ test.

## Không làm
Không để agent sửa hay gộp rule.
