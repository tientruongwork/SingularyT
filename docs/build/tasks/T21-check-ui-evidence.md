# T21: Test UI, kiểm tra dữ liệu, chụp ảnh

**Ưu tiên:** P0 · **Phụ thuộc:** T15, T20 · **Đọc:** contract 07 (mục "check_ui"), contract 03 (O13, O14)

## Mục tiêu
Mọi test case chạy trên UI thật ở local, có ảnh, và được chấm bằng code nằm ngoài tầm với của agent.

## File
- Tạo: `docker/uicheck.py`, `src/pdlc/verify/{ui,compare}.py`, `src/pdlc/evidence.py`, `src/pdlc/orchestrator/steps/check_ui.py`
- Tạo: `tests/verify/test_compare.py`, `tests/verify/test_check_ui.py`
- Sửa: `src/pdlc/api/run_routes.py` (O13, O14), `templates/run.html` (phần ảnh)

## Interface tạo ra
```python
# compare.py
def compare_case(case: TestCase, field_map: FieldMap, observed: ObservedCase) -> CaseVerdict    # data_ok, screen_ok, mismatches
# evidence.py
def save_evidence(conn, cfg, *, task: Task, commits: dict[str, str], stage: str, verdicts: list[CaseVerdict], out_dir: Path) -> None
def load_check_results(conn, run_id: str, commit_set: str) -> dict                              # dạng check_results.json
```
`mismatches`: `[{"layer": "data" | "screen", "field", "expected", "actual"}]`.

## Yêu cầu
1. `cases.json` không chứa `expected_data`, `expected_screen` hay `visibility`.
2. Hàm lấy danh sách ca hồi quy đã có ở task này. Lúc đầu bảng `regression_cases` rỗng, T26 thêm dữ liệu.
3. Ảnh được kiểm tra: đúng là PNG, kích thước trên 0, có sha256 trong database.
4. `uicheck.py` khởi động mọi repo của sản phẩm theo contract 07, dù ở đây chỉ có một.
5. Trang run hiện ảnh theo từng AC, cạnh kết quả đúng và kết quả thật.

## AC
- **AC1.** Với một script UI viết tay cho màn hình đặt trạng thái bằng tay của `invoice-app`: ca đúng thì đạt, có đủ ảnh `before` và `after`. → `test_ui_check_passes`
- **AC2.** Màn hình hiện đúng nhưng dữ liệu lưu sai: `screen_ok=True`, `data_ok=False`, bước không đạt. → `test_right_screen_wrong_data_fails`
- **AC3.** Script trả về giá trị bịa đúng với mong đợi nhưng dữ liệu sai: vẫn không đạt. → `test_script_cannot_fake_pass`
- **AC4.** `match` tìm được hai dòng: không đạt, `mismatches` nêu số dòng. → `test_ambiguous_match_fails`
- **AC5.** Chữ NFD so với NFC, và khoảng trắng thừa: coi là bằng. Khác hoa thường: khác. → `test_text_normalisation`
- **AC6.** Hai ca chạy liền nhau không thấy dữ liệu của nhau. → `test_cases_are_isolated`
- **AC7.** App không khởi động được: mọi ca có `error`, kèm log của app, không treo. → `test_app_start_failure`
- **AC8.** `results.json` thiếu một ca: lỗi hạ tầng, không phải đạt. → `test_missing_case_is_not_success`
- **AC9.** O14 với `index` ngoài phạm vi trả 404. Không có cách nào truyền đường dẫn file. → `test_shot_endpoint`
- **AC10.** Chạy hai lần cùng commit cho cùng kết quả đạt hay không đạt. → `test_repeatable`

## Kiểm tra
`uv run pytest tests/verify tests/api -q`, rồi mở vài ảnh trong `var/evidence/` xem bằng mắt.

## Không làm
Không tự chạy lại ca thất bại để cho đạt. Không so ảnh từng pixel.
