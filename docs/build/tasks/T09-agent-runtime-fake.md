# T09: Định nghĩa agent, workspace, FakeRunner

**Ưu tiên:** P0 · **Phụ thuộc:** T02, T06 · **Đọc:** contract 06, `prompts/*.md`

## Mục tiêu
Chuẩn bị đầu vào và đọc đầu ra cho mọi agent theo cùng một cách, chưa cần model thật.

## File
- Tạo: `src/pdlc/agents/{definition,workspace,runner,fake_runner}.py`, `tests/agents/test_definition.py`, `tests/agents/test_workspace.py`, `tests/agents/test_fake_runner.py`

## Interface tạo ra
```python
# definition.py
@dataclass(frozen=True)
class AgentDefinition: name; model_tier: Literal["strong", "standard"]; max_turns: int; tools: list[str]; commands: list[str]; kb_access: str; inputs: list[str]; outputs: list[str]; system_prompt: str; prompt_hash: str
def load_definition(prompts_dir: Path, role: str) -> AgentDefinition
# workspace.py
def create_workspace(cfg, task_id: int, attempt_no: int) -> Path
def write_inputs(ws: Path, definition: AgentDefinition, files: dict[str, bytes]) -> None
def read_outcome(ws: Path) -> tuple[AgentOutcome | None, str | None]
def read_output(ws: Path, name: str) -> bytes               # ArtifactError nếu thiếu, là symlink, hoặc > 1 MB
def cleanup(ws: Path) -> None
def purge_old(cfg, days: int = 7) -> int
```
`runner.py` và `fake_runner.py` theo contract 06.

## Yêu cầu
1. `write_inputs` đối chiếu với `inputs` trong frontmatter: thiếu file bắt buộc, hoặc có file không khai báo, thì ném lỗi. Hậu tố `?` là không bắt buộc. `repos` không tính ở đây.
2. `write_inputs` từ chối `test_cases.yaml` cho role ngoài `code-reviewer` và `failure-triager`.
3. `write_inputs` ghi thêm `_agent.md` và `_schema/` theo contract 06.
4. Không đọc đầu ra qua symlink, và không đọc ra ngoài `out/`.

## AC
- **AC1.** Tải được cả 8 định nghĩa. `system_prompt` bắt đầu bằng nội dung `_shared.md` và không chứa frontmatter. → `test_load_all_definitions`
- **AC2.** Đổi `_shared.md` làm đổi `prompt_hash` của mọi role. → `test_prompt_hash_covers_shared`
- **AC3.** Thiếu đầu vào bắt buộc, hoặc thừa file lạ, thì báo lỗi nêu tên file. → `test_inputs_must_match_definition`
- **AC4.** Đưa `test_cases.yaml` cho `builder` thì bị từ chối. → `test_hidden_cases_blocked_for_builder`
- **AC5.** `out/spec.yaml` là symlink trỏ ra ngoài thì bị từ chối. → `test_symlink_output_rejected`
- **AC6.** `result.json` thiếu, không phải JSON, hoặc `blocked` mà không có `reason`: trả `None` kèm lý do. → `test_bad_outcome`
- **AC7.** `FakeRunner` hết kịch bản thì ném `AssertionError` nêu tên role. → `test_fake_runner_exhausted`
- **AC8.** Mỗi role có đủ `schema.json`, ví dụ và `rules.md` cho từng file đầu ra có schema, và ví dụ đó qua được chính schema. → `test_every_output_has_schema_and_example`

## Kiểm tra
`uv run pytest tests/agents tests/test_agent_definitions.py -q`

## Không làm
Không sửa file trong `prompts/`. Thấy prompt mâu thuẫn với contract thì ghi vào `QUESTIONS.md`.
