# T24: Pull request và bằng chứng

**Ưu tiên:** P0 · **Phụ thuộc:** T17, T22 · **Đọc:** contract 07 (mục "Pull request") · **Cần owner:** tạo GitHub repo private, đăng nhập `gh`

## Mục tiêu
Mở PR có bảng AC, rule gốc, kết quả và ảnh.

## File
- Tạo: `src/pdlc/forge.py`, `src/pdlc/pr_body.py`, `tests/test_forge_local.py`, `tests/test_forge_github.py`, `tests/test_pr_body.py`

## Interface tạo ra
`Forge`, `GitHubForge`, `LocalForge`, `PrState` theo contract 07.
```python
def render_pr(spec: Spec, review: CodeReview, check_results: dict, urls: dict[str, str], run_id: str, repo: str, commits: dict[str, str], related: list[PrLink]) -> tuple[str, str]
```

## Yêu cầu
1. Owner tự tạo repo private và đẩy `main` của `invoice-app` lên. App build **không** tự tạo repo. Tên repo điền vào `product.repos[].github_repo`, và `url` đổi sang địa chỉ GitHub.
2. `LocalForge` lưu PR trong một file JSON cạnh repo bare. Hành vi `merge` (squash, kiểm tra `head_sha`) giống GitHub.
3. Thao tác lặp lại an toàn: gọi `upsert_pr` hai lần cho cùng branch chỉ có một PR. `publish_evidence` hai lần không tạo commit rỗng.
4. Mọi lệnh `gh` có `--repo <owner/name>`, không dựa vào thư mục hiện tại.
5. Lỗi mạng hoặc 5xx: `InfraError`. `pr_state` trả `blocked_reason` khi GitHub không cho merge (xung đột, thiếu review bắt buộc, check bắt buộc). Lỗi quyền: `InfraError` với thông báo owner cần làm gì.

## AC
- **AC1.** PR có mọi AC mà repo đó có task, và gộp mọi PR của run thì đủ mọi AC. Mỗi dòng có rule gốc, kết quả dữ liệu, kết quả màn hình và ảnh. → `test_pr_body_covers_all_acs`
- **AC2.** Nội dung agent có `|`, xuống dòng, `<img>`, `@tên` và `#123` không phá bảng, không gắn thẻ ai, không liên kết issue. → `test_pr_body_escaping`
- **AC3.** Gọi lại sau khi crash không tạo PR thứ hai. → `test_upsert_is_idempotent`
- **AC4.** `push_branch` từ chối mọi tên không bắt đầu bằng `run/`. → `test_push_only_run_branches`
- **AC5.** `merge` với `head_sha` cũ bị từ chối. → `test_merge_requires_exact_head`
- **AC6.** `LocalForge` và `GitHubForge` (chạy với `gh` giả ghi lại tham số) cùng qua một bộ test chung. → `test_forge_contract`
- **AC7 (live).** Trên repo thử của owner: mở PR, ảnh hiện được khi đã đăng nhập GitHub. → `test_live_pr`, đánh dấu `live`
- **AC8.** Run có hai PR: mỗi PR có link tới PR kia và thứ tự merge. Chỉ một PR thì không có mục đó. → `test_related_prs`

## Kiểm tra
`uv run pytest tests/test_forge_local.py tests/test_forge_github.py tests/test_pr_body.py -q`

## Không làm
Không merge ở task này ngoài `LocalForge`. Không đẩy thẳng lên `main`.
