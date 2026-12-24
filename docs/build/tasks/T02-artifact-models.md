# T02: Schema file bàn giao và hash

**Ưu tiên:** P0 · **Phụ thuộc:** T01 · **Đọc:** contract 04

## Mục tiêu
Mọi file agent trao đổi được kiểm tra bằng một nơi duy nhất.

## File
- Tạo: `src/pdlc/models.py`, `src/pdlc/hashing.py`, `tests/test_models.py`, `tests/test_hashing.py`, `src/pdlc/schemas/<tên file>/{example.*, rules.md}`

## Interface tạo ra
```python
# models.py: AgentOutcome, Feedback, FlagReport, Spec, TestCases, CaseFields, Design, CodeReview, Triage
def parse_yaml(model: type[T], raw: bytes) -> T             # ArtifactError(errors: list[str])
def parse_json(model: type[T], raw: bytes) -> T
def validate_spec(spec, *, snapshot_refs: set[str], kb_flags: list[KbFlag], known_wis: set[str], active_case_refs: set[str]) -> list[str]
def validate_test_cases(cases, spec) -> tuple[list[str], list[str]]     # (lỗi, cảnh báo)
def validate_design(design, spec, fields: CaseFields, protected_paths: list[str], repos: dict[str, list[str]], *, partially_merged: bool) -> list[str]   # repos: tên -> depends_on
def validate_code_review(review, spec, repo_files: set[str]) -> list[str]     # repo_files dạng "<repo>/<đường dẫn>"
def validate_triage(triage, design: Design | None) -> list[str]
def validate_flag_report(report, changed_refs: set[str], rule_texts: dict[str, str]) -> list[str]
def validate_ui_script(ac_id: str, source: str) -> list[str]
def build_case_fields(cases: TestCases) -> CaseFields
# hashing.py
def ac_hash(spec: Spec) -> str
def cases_hash(cases: TestCases) -> str
def flag_key(flag_type: str, rule_refs: list[str], question: str) -> str
```
`KbFlag` là dataclass có `type: str`, `rule_refs: list[str]`.

## Yêu cầu
1. Cài đủ mọi mục "Kiểm tra thêm" trong contract 04, trừ các mục cần đọc file ảnh hoặc Git.
2. Hàm `validate_*` trả về **mọi** lỗi, không dừng ở lỗi đầu. Mỗi lỗi nêu đường dẫn tới trường, ví dụ `acceptance_criteria[2].rule_refs[0]: WI-PAY-099#1@1 không có trong snapshot`.
3. Class `TestCases` đặt `__test__ = False` để pytest không tưởng là test.
4. Ví dụ YAML trong contract 04 được chép vào `src/pdlc/schemas/`, dùng làm fixture hợp lệ và gửi cho agent (contract 06). Mục "Kiểm tra thêm" chép vào `rules.md`.

## AC
- **AC1.** Ví dụ hợp lệ của từng schema trong contract 04 được chấp nhận. → `test_contract_examples_are_valid`
- **AC2.** Mỗi quy tắc "Kiểm tra thêm" có ít nhất một test sai, và chỉ đúng một lỗi được báo. → `test_<schema>_rejects_<quy_tắc>`
- **AC3.** Spec trích một rule có cờ `conflict` trong kho mà không đưa vào `spec.flags` thì bị từ chối. → `test_spec_cannot_hide_kb_conflict`
- **AC4.** Hai design task song song chung file bị từ chối. Chung file nhưng phụ thuộc bắc cầu thì được chấp nhận. → `test_shared_file_requires_dependency`
- **AC5.** Đổi `rule_refs` hoặc `rationale` không đổi hash. Đổi `then`, `visibility`, `replaced_test_cases` hoặc một giá trị mong đợi thì đổi hash. → `test_hash_scope`
- **AC6.** Cùng một chữ tiếng Việt ở dạng NFC và NFD cho cùng hash. → `test_hash_is_unicode_stable`
- **AC7.** YAML có tag Python (`!!python/object`), khóa lạ, hoặc lớn hơn 1 MB bị từ chối. → `test_unsafe_yaml_rejected`, `test_unknown_field_rejected`, `test_oversize_rejected`
- **AC8.** `build_case_fields` gồm tên trường chỉ có ở ca ẩn, và không chứa giá trị nào. → `test_case_fields_has_names_only`
- **AC9.** Hai task song song ở hai repo khác nhau có cùng đường dẫn `src/main.py` được chấp nhận. Cùng repo thì bị từ chối. → `test_owned_files_are_per_repo`
- **AC10.** `consumers` có repo không khai báo `depends_on`, `repo` lạ, hoặc `testid` trùng giữa hai repo: bị từ chối. → `test_cross_repo_contract_rules`
- **AC11.** `satisfied_acs` bị từ chối khi run chưa merge phần nào. → `test_satisfied_acs_only_when_partially_merged`
- **AC12.** Hai cờ `missing` không có `rule_refs` nhưng khác câu hỏi có `flag_key` khác nhau. → `test_flag_key_without_refs`

## Kiểm tra
`uv run pytest tests/test_models.py tests/test_hashing.py -q`

## Không làm
Không đọc database hay file trong `models.py`. Dữ liệu cần để đối chiếu được truyền vào.
