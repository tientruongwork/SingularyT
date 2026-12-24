# T27: Chạy trọn luồng với agent giả

**Ưu tiên:** P0 · **Phụ thuộc:** T25 · **Đọc:** design doc mục 6 và 11, contract 05

## Mục tiêu
Chứng minh toàn bộ máy móc hoạt động trước khi tốn tiền gọi model thật.

## File
- Tạo: `tests/e2e/test_full_run.py`, `tests/e2e/scenarios/need1/` (đầu ra viết sẵn cho từng role)

## Yêu cầu
1. Dùng thật: Postgres, Git, container kiểm tra, Playwright, Owner API, KB API. Chỉ `AgentRunner` và GitHub là giả (`FakeRunner`, `LocalForge`).
2. Kịch bản có code đối soát thật, viết tay, đủ các hành vi trong `answer-key/need-1.yaml` với ngưỡng 500.
3. Owner thao tác qua API, không ghi thẳng database.
4. Không dùng `sleep` cố định, chờ theo điều kiện, có timeout.

## AC
- **AC1.** Need đến `merged`, owner chỉ gọi O5 và O9. → `test_need_to_merged`
- **AC2.** Sau khi merge, `main` của repo local chạy được và đúng mọi `behaviours` trong đáp án, với một hàm `trigger` viết sẵn trong kịch bản. → `test_merged_product_behaviour`
- **AC3.** Mỗi AC truy được: rule gốc → AC → test case → ảnh → PR. → `test_traceability`
- **AC4.** Kịch bản có một lỗi cố ý ở lần build đầu: tự sửa, kết thúc `merged`, có ảnh của cả hai commit. → `test_seeded_bug_healed`
- **AC5.** Mọi lần đổi trạng thái đều có event, và phát lại `events` cho ra đúng trạng thái cuối. → `test_events_replay`
- **AC6.** Không còn container, khóa file, token còn hạn hay task chưa xong sau khi run kết thúc. → `test_nothing_left_behind`

## Kiểm tra
`uv run pytest tests/e2e -q`. Chạy 3 lần liên tiếp đều đạt.

## Không làm
Không nới điều kiện của orchestrator để kịch bản đạt.
