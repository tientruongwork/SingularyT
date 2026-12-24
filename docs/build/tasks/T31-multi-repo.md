# T31: Một need chạm nhiều repo

**Ưu tiên:** P1 · **Phụ thuộc:** T26, T28 · **Đọc:** contract 01 (mục "Sản phẩm gồm nhiều repo"), 05 (mục "Merge dở giữa chừng"), 07

## Mục tiêu
Chứng minh một run sửa được nhiều repo, test chúng cùng nhau, merge đúng thứ tự, và tự đi tiếp khi merge dở. Làm với 2 repo trước, sau đó 5 repo.

## File
- Tạo: `tests/e2e/fixtures/make_repos.py`, `tests/e2e/test_multi_repo.py`, `docs/build/reports/multi-repo.md`
- Sửa: `src/pdlc/verify/ui.py`, `src/pdlc/orchestrator/steps/check_ui.py` (chạy thử trạng thái merge dở)

## Repo dùng để thử
`make_repos.py` tạo repo Git tạm trong thư mục test, không đụng `invoice-app` thật:

| Bộ | Gồm |
|---|---|
| 2 repo | Bản sao `invoice-app`, và `supplier-api` có database riêng với `GET /suppliers/{tax_code}` trả `{"tax_code", "name"}`. `invoice-app` có `depends_on: [supplier-api]` |
| 5 repo | Năm service rất nhỏ: `a`; `b` và `c` gọi `a`; `d` gọi `b` và `c`; `e` không liên quan |

Kịch bản 2 repo, đầu ra agent viết sẵn cho `FakeRunner`: `supplier-api` trả thêm trường `status` (`Hoạt động`, `Ngừng giao dịch`). `invoice-app` hiện trạng thái đó ở trang hóa đơn.

## Yêu cầu
1. Dùng thật Postgres, Git, container và Playwright. Chỉ agent và GitHub là giả (`LocalForge`).
2. Cài phần "Chạy thử trạng thái merge dở" của contract 07.
3. Chèn lỗi đúng chỗ bằng một `Forge` bọc ngoài `LocalForge`, không sửa code của bước `merge` để phục vụ test.

## AC
- **AC1.** Need chạm 2 repo đi tới `merged`: 2 PR link nhau, `supplier-api` merge trước, owner chỉ gọi O5 và O9. → `test_two_repo_need_to_merged`
- **AC2.** Test case đi từ màn hình của `invoice-app` tới dữ liệu của `supplier-api`, và kiểm tra được dữ liệu ở cả hai database. → `test_case_spans_two_repos`
- **AC3.** Giết tiến trình ngay sau khi PR đầu merge: run đi tiếp và merge PR còn lại, không merge lại PR đầu. → `test_crash_between_merges`
- **AC4.** PR thứ hai lỗi hạ tầng 3 lần: run `stopped`, `merge_progress` nêu đúng repo nào xong, repo nào chưa. Chạy tiếp thì tới `merged`. → `test_stop_and_resume_partial_merge`
- **AC5.** Sau PR đầu, `main` của `invoice-app` đổi: chạy lại kiểm tra với `supplier-api` mới, rồi mới merge tiếp. → `test_main_moves_between_merges`
- **AC6.** Kiểm tra lại không đạt, và cần sửa `supplier-api` đã merge: repo này có PR thứ hai, cuối cùng cả hai `merged`. → `test_fix_already_merged_repo`
- **AC7.** `supplier-api` đổi tên trường `name` mà `invoice-app` ở `main` đang dùng: ca hồi quy ở `stage = "after:supplier-api"` không đạt, chưa PR nào được merge. → `test_breaking_api_change_blocked`
- **AC8.** Run dừng giữa chừng không chặn run khác: run khác vẫn merge được. → `test_partial_run_releases_queue`
- **AC9.** Bộ 5 repo, need sửa `a`, `b`, `d`: đúng 3 PR, thứ tự `a`, `b`, `d`. `c` và `e` chạy cùng khi test nhưng không có PR. → `test_five_repos`
- **AC10 (live).** Chạy một need thật trên 2 repo GitHub private của owner bằng agent thật. Ghi chi phí, thời gian, số vòng. → `multi-repo.md`, cần owner đồng ý chi phí và tạo repo

## Kiểm tra
`uv run pytest tests/e2e/test_multi_repo.py -q`

## Không làm
Không tự revert PR đã merge. Không thêm chốt duyệt cho từng repo. Không làm thư viện dùng chung hay ngôn ngữ khác ngoài Python.
