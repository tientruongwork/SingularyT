"""Mọi định nghĩa agent phải cùng cấu trúc và không giẫm chân nhau.

Chạy: python -m unittest discover -s pdlc/tests
"""
import re
import unittest
from pathlib import Path

PROMPTS = Path(__file__).resolve().parents[1] / "prompts"
ROLES = {
    "rule-auditor", "process-analyst", "test-designer", "solution-architect",
    "builder", "ui-test-author", "code-reviewer", "failure-triager",
}
KEYS = ["name", "model_tier", "max_turns", "tools", "commands", "kb_access", "inputs", "outputs"]
SECTIONS = [
    "Role & Responsibility", "Scope & Boundaries", "Inputs & Context", "Tools & Permissions",
    "Workflow", "Output Contract & Definition of Done", "Guardrails & Escalation",
]


def load(path):
    _, head, body = path.read_text(encoding="utf-8").split("---\n", 2)
    meta = dict(line.split(": ", 1) for line in head.strip().splitlines())
    for key, value in meta.items():
        if value.startswith("["):
            meta[key] = [v.strip() for v in value[1:-1].split(",") if v.strip()]
    # Bỏ khối code để dấu # bên trong không bị đọc thành tiêu đề.
    return meta, re.sub(r"```.*?```", "", body, flags=re.S)


AGENTS = {p.stem: load(p) for p in PROMPTS.glob("*.md") if not p.name.startswith("_")}


class AgentDefinitions(unittest.TestCase):
    def test_roster(self):
        self.assertEqual(set(AGENTS), ROLES)

    def test_same_structure(self):
        for name, (meta, body) in AGENTS.items():
            with self.subTest(agent=name):
                self.assertEqual(list(meta), KEYS)
                self.assertEqual(meta["name"], name)
                self.assertEqual(re.findall(r"^# (.+)$", body, re.M), SECTIONS)
                for marker in ("**In scope**", "**Out of scope**", "Xong khi:", "NEVER", "`blocked_on: "):
                    self.assertIn(marker, body)

    def test_provider_neutral(self):
        tools = {"read", "search", "write", "edit", "shell"}
        for name, (meta, _) in AGENTS.items():
            with self.subTest(agent=name):
                self.assertIn(meta["model_tier"], ("strong", "standard"))
                self.assertLessEqual(set(meta["tools"]), tools)
                text = (PROMPTS / f"{name}.md").read_text(encoding="utf-8")
                self.assertNotRegex(text.lower(), r"claude|codex|cursor|gpt|gemini")

    def test_length(self):
        for name, (_, _) in AGENTS.items():
            with self.subTest(agent=name):
                lines = (PROMPTS / f"{name}.md").read_text(encoding="utf-8").splitlines()
                self.assertTrue(50 <= len(lines) <= 150, len(lines))

    def test_one_owner_per_output(self):
        outputs = [o for meta, _ in AGENTS.values() for o in meta["outputs"]]
        self.assertEqual(len(outputs), len(set(outputs)))

    def test_kb_command_matches_access(self):
        for name, (meta, _) in AGENTS.items():
            with self.subTest(agent=name):
                self.assertIn(meta["kb_access"], ("search", "cited", "none"))
                self.assertEqual("kb" in meta["commands"], meta["kb_access"] != "none")
                self.assertEqual("shell" in meta["tools"], bool(meta["commands"]))

    def test_hidden_cases_stay_hidden(self):
        allowed = {"code-reviewer", "failure-triager"}
        for name, (meta, _) in AGENTS.items():
            with self.subTest(agent=name):
                if name not in allowed:
                    self.assertNotIn("test_cases.yaml", meta["inputs"])

    def test_no_reference_to_unknown_role(self):
        pattern = r"việc của `([a-z-]+)`"
        for name, (_, body) in AGENTS.items():
            with self.subTest(agent=name):
                self.assertLessEqual(set(re.findall(pattern, body)), ROLES)


if __name__ == "__main__":
    unittest.main()
