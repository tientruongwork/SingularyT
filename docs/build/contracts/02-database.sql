-- Contract 02: schema database. Chép nguyên file này thành pdlc/migrations/001_init.sql.
-- Postgres là nơi duy nhất giữ trạng thái. Không thêm trạng thái ở file hay bộ nhớ.

CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- ===== Kho rule =====

CREATE TABLE snapshots (
    snapshot_id BIGSERIAL PRIMARY KEY,
    status      TEXT NOT NULL CHECK (status IN ('ingesting', 'auditing', 'ready', 'failed')),
    source_dir  TEXT NOT NULL,
    error       TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    ready_at    TIMESTAMPTZ
);

CREATE TABLE documents (
    snapshot_id    BIGINT NOT NULL REFERENCES snapshots,
    wi_id          TEXT NOT NULL,
    title          TEXT NOT NULL,
    domain         TEXT NOT NULL,
    owner          TEXT NOT NULL,
    effective_from DATE NOT NULL,
    effective_to   DATE,
    replaced_by    TEXT,
    source_file    TEXT NOT NULL,
    warnings       JSONB NOT NULL DEFAULT '[]',
    PRIMARY KEY (snapshot_id, wi_id),
    UNIQUE (snapshot_id, source_file)
);

-- Một dòng là một version bất biến của một rule.
CREATE TABLE rules (
    rule_id        TEXT NOT NULL,               -- WI-PAY-012#3.2
    version        INT  NOT NULL CHECK (version > 0),
    wi_id          TEXT NOT NULL,
    section        TEXT NOT NULL,               -- 3.2, hoặc 0 cho phần trước mục đầu tiên
    position       INT  NOT NULL,               -- thứ tự trong WI
    heading        TEXT NOT NULL DEFAULT '',
    text           TEXT NOT NULL,               -- nguyên văn
    content_hash   TEXT NOT NULL,
    domain         TEXT NOT NULL,
    owner          TEXT NOT NULL,
    effective_from DATE NOT NULL,
    effective_to   DATE,
    replaced_by    TEXT,
    source_file    TEXT NOT NULL,
    source_page    INT,
    search_text    TEXT NOT NULL,               -- chữ thường, bỏ dấu, tính bằng Python
    search_vector  TSVECTOR GENERATED ALWAYS AS (to_tsvector('simple', search_text)) STORED,
    PRIMARY KEY (rule_id, version)
);
CREATE INDEX rules_search_idx ON rules USING gin (search_vector);
CREATE INDEX rules_trgm_idx ON rules USING gin (search_text gin_trgm_ops);

CREATE TABLE snapshot_rules (
    snapshot_id BIGINT NOT NULL REFERENCES snapshots,
    rule_id     TEXT NOT NULL,
    version     INT NOT NULL,
    PRIMARY KEY (snapshot_id, rule_id),
    FOREIGN KEY (rule_id, version) REFERENCES rules
);

CREATE TABLE rule_links (
    snapshot_id  BIGINT NOT NULL REFERENCES snapshots,
    from_rule_id TEXT NOT NULL,
    to_wi_id     TEXT NOT NULL,
    to_section   TEXT NOT NULL DEFAULT '',      -- '' nghĩa là dẫn tới cả WI
    resolved     BOOLEAN NOT NULL,
    PRIMARY KEY (snapshot_id, from_rule_id, to_wi_id, to_section)
);

CREATE TABLE flags (
    flag_id       BIGSERIAL PRIMARY KEY,
    snapshot_id   BIGINT NOT NULL REFERENCES snapshots,
    type          TEXT NOT NULL CHECK (type IN ('conflict', 'missing', 'ambiguous', 'outdated')),
    rule_refs     TEXT[] NOT NULL,              -- rule_id@version, đã sắp xếp
    quotes        JSONB NOT NULL,               -- [{"rule_ref": "...", "quote": "..."}]
    explanation   TEXT NOT NULL,
    affected_case TEXT NOT NULL DEFAULT '',
    source        TEXT NOT NULL CHECK (source IN ('code', 'agent')),
    UNIQUE (snapshot_id, type, rule_refs)
);

-- ===== Run và task =====

CREATE TABLE runs (
    run_id              TEXT PRIMARY KEY,       -- run-20261223-001
    need                TEXT NOT NULL,
    status              TEXT NOT NULL CHECK (status IN (
        'analyzing', 'awaiting_review', 'designing', 'building', 'verifying',
        'reviewing', 'merging', 'merged', 'stopped', 'cancelled')),
    snapshot_id         BIGINT NOT NULL REFERENCES snapshots,
    after_verify        TEXT NOT NULL DEFAULT 'review' CHECK (after_verify IN ('review', 'merge')),
    revision            INT NOT NULL DEFAULT 0, -- tăng mỗi lần owner ra quyết định
    approved_ac_hash    TEXT,
    approved_cases_hash TEXT,
    budget_cap_usd      NUMERIC(10,4) NOT NULL CHECK (budget_cap_usd > 0),
    reserved_usd        NUMERIC(10,4) NOT NULL DEFAULT 0 CHECK (reserved_usd >= 0),
    spent_usd           NUMERIC(10,4) NOT NULL DEFAULT 0 CHECK (spent_usd >= 0),
    stop_reason         TEXT CHECK (stop_reason IN (
        'max_rounds', 'budget', 'invalid_output', 'infra', 'blocked', 'hash_mismatch')),
    stop_report         JSONB,
    resume_task         JSONB,                  -- task sẽ tạo lại khi owner chọn chạy tiếp
    pr_approved_set     TEXT,                   -- commit_set mà người duyệt PR đã duyệt (T30)
    pr_approved_at      TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK ((status = 'stopped') = (stop_reason IS NOT NULL))
);

-- Mỗi run có đủ một dòng cho mọi repo của sản phẩm, kể cả repo không bị sửa.
-- Repo "có thay đổi" khi head_sha <> base_sha.
CREATE TABLE run_repos (
    run_id            TEXT NOT NULL REFERENCES runs,
    repo              TEXT NOT NULL,            -- product.repos[].name
    merge_position    INT  NOT NULL,            -- theo merge_order(cfg) lúc tạo run
    base_sha          TEXT NOT NULL,            -- commit của main đang nằm trong head_sha
    head_sha          TEXT NOT NULL,            -- đầu branch run/<run_id>, đây là giá trị chuẩn
    verified_head_sha TEXT,                     -- commit đã qua check_ui, NULL là chưa kiểm tra
    PRIMARY KEY (run_id, repo),
    UNIQUE (run_id, merge_position)
);

-- Một run có thể có nhiều PR, kể cả PR thứ hai ở repo đã merge mà phải sửa tiếp.
CREATE TABLE run_prs (
    run_id     TEXT NOT NULL,
    repo       TEXT NOT NULL,
    pr_number  INT  NOT NULL,
    pr_url     TEXT NOT NULL,
    status     TEXT NOT NULL CHECK (status IN ('open', 'merged', 'closed')),
    merged_sha TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (repo, pr_number),
    FOREIGN KEY (run_id, repo) REFERENCES run_repos,
    CHECK ((status = 'merged') = (merged_sha IS NOT NULL))
);
CREATE UNIQUE INDEX run_prs_one_open_idx ON run_prs (run_id, repo) WHERE status = 'open';

CREATE TABLE tasks (
    task_id         BIGSERIAL PRIMARY KEY,
    run_id          TEXT REFERENCES runs,       -- NULL chỉ với audit_rules
    snapshot_id     BIGINT REFERENCES snapshots,-- chỉ dùng cho audit_rules
    kind            TEXT NOT NULL CHECK (kind IN (
        'audit_rules', 'analyze', 'design_tests', 'design', 'build', 'write_ui_tests',
        'check_code', 'check_ui', 'review_code', 'triage', 'merge')),
    design_task_id  TEXT,                       -- chỉ với build
    repo            TEXT,                       -- chỉ với build: repo duy nhất task được sửa
    status          TEXT NOT NULL CHECK (status IN (
        'blocked', 'ready', 'running', 'succeeded', 'failed', 'cancelled')),
    payload         JSONB NOT NULL DEFAULT '{}',
    owned_files     TEXT[] NOT NULL DEFAULT '{}',
    attempt_no      INT NOT NULL DEFAULT 0,
    crash_count     INT NOT NULL DEFAULT 0,
    invalid_count   INT NOT NULL DEFAULT 0,
    worker_id       TEXT,
    lease_until     TIMESTAMPTZ,
    result          JSONB,
    error           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    finished_at     TIMESTAMPTZ,
    CHECK ((kind = 'audit_rules') = (run_id IS NULL)),
    CHECK ((kind = 'audit_rules') = (snapshot_id IS NOT NULL)),
    CHECK ((kind = 'build') = (design_task_id IS NOT NULL)),
    CHECK ((kind = 'build') = (repo IS NOT NULL)),
    FOREIGN KEY (run_id, repo) REFERENCES run_repos,
    CHECK ((status = 'running') = (worker_id IS NOT NULL AND lease_until IS NOT NULL))
);
CREATE INDEX tasks_ready_idx ON tasks (task_id) WHERE status = 'ready';
CREATE INDEX tasks_lease_idx ON tasks (lease_until) WHERE status = 'running';
CREATE INDEX tasks_run_idx ON tasks (run_id);

CREATE TABLE task_deps (
    task_id       BIGINT NOT NULL REFERENCES tasks,
    depends_on_id BIGINT NOT NULL REFERENCES tasks,
    PRIMARY KEY (task_id, depends_on_id),
    CHECK (task_id <> depends_on_id)
);

CREATE TABLE file_locks (
    run_id  TEXT NOT NULL REFERENCES runs,
    repo    TEXT NOT NULL,
    path    TEXT NOT NULL,
    task_id BIGINT NOT NULL REFERENCES tasks,
    PRIMARY KEY (run_id, repo, path)
);

CREATE TABLE agent_tokens (
    token_hash TEXT PRIMARY KEY,                -- sha256 của token, không lưu token
    task_id    BIGINT NOT NULL REFERENCES tasks,
    attempt_no INT NOT NULL,
    kb_access  TEXT NOT NULL CHECK (kb_access IN ('search', 'cited')),
    snapshot_id BIGINT NOT NULL REFERENCES snapshots,
    cited_refs TEXT[] NOT NULL DEFAULT '{}',
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE agent_calls (
    call_id      BIGSERIAL PRIMARY KEY,
    task_id      BIGINT NOT NULL REFERENCES tasks,
    run_id       TEXT REFERENCES runs,
    attempt_no   INT NOT NULL,
    role         TEXT NOT NULL,
    model        TEXT NOT NULL,
    reserved_usd NUMERIC(10,4) NOT NULL,
    cost_usd     NUMERIC(10,4),                 -- NULL khi chưa xong
    turns        INT,
    outcome      TEXT CHECK (outcome IN ('done', 'blocked', 'invalid', 'crashed')),
    prompt_hash  TEXT NOT NULL,                 -- sha256 của _shared.md + file agent
    started_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    finished_at  TIMESTAMPTZ,
    UNIQUE (task_id, attempt_no)
);

-- ===== Review, lỗi, bằng chứng =====

CREATE TABLE reviews (
    review_id    BIGSERIAL PRIMARY KEY,
    run_id       TEXT NOT NULL REFERENCES runs,
    revision     INT NOT NULL,
    decision     TEXT NOT NULL CHECK (decision IN ('approved', 'changes_requested', 'auto_approved')),
    notes        JSONB NOT NULL DEFAULT '[]',   -- [{"target": "AC-03", "note": "..."}]
    flag_answers JSONB NOT NULL DEFAULT '{}',   -- {flag_key: {"option_id": "...", "text": "..."}}
    ac_hash      TEXT NOT NULL,
    cases_hash   TEXT NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE failures (
    failure_id     BIGSERIAL PRIMARY KEY,
    run_id         TEXT NOT NULL REFERENCES runs,
    task_id        BIGINT NOT NULL REFERENCES tasks,
    revision       INT NOT NULL,
    step           TEXT NOT NULL,               -- kind của task bị lỗi
    detail         JSONB NOT NULL,
    origin         TEXT CHECK (origin IN (
        'code', 'ui_script', 'design', 'acceptance', 'rule_changed')),
    design_task_id TEXT,
    feedback       JSONB,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE evidence (
    evidence_id BIGSERIAL PRIMARY KEY,
    run_id      TEXT NOT NULL REFERENCES runs,
    commit_set  TEXT NOT NULL,                  -- xem contract 07
    commits     JSONB NOT NULL,                 -- {"invoice-app": "<sha>"}, commit thật đã chạy
    stage       TEXT NOT NULL DEFAULT 'final',  -- final | after:<repo> (trạng thái merge dở)
    task_id     BIGINT NOT NULL REFERENCES tasks,
    attempt_no  INT NOT NULL,
    case_ref    TEXT NOT NULL,                  -- run_id/TC-01, gồm cả ca hồi quy
    ac_id       TEXT NOT NULL,
    data_ok     BOOLEAN NOT NULL,
    screen_ok   BOOLEAN NOT NULL,
    mismatches  JSONB NOT NULL DEFAULT '[]',
    error       TEXT,
    shots       JSONB NOT NULL DEFAULT '[]',    -- [{"step": "before", "file": "...", "sha256": "..."}]
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (task_id, attempt_no, stage, case_ref)
);

CREATE TABLE regression_cases (
    case_ref        TEXT PRIMARY KEY,           -- run_id/TC-01
    run_id          TEXT NOT NULL REFERENCES runs,
    ac_id           TEXT NOT NULL,
    replaced_by_run TEXT REFERENCES runs,       -- NULL nghĩa là còn hiệu lực
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE merge_queue (
    run_id      TEXT PRIMARY KEY REFERENCES runs,
    position    BIGSERIAL UNIQUE,
    enqueued_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ===== Nhật ký: chỉ thêm =====

CREATE TABLE events (
    event_id    BIGSERIAL PRIMARY KEY,
    run_id      TEXT,
    task_id     BIGINT,
    actor       TEXT NOT NULL,                  -- owner | orchestrator:<worker_id> | agent:<role>
    type        TEXT NOT NULL,
    from_status TEXT,
    to_status   TEXT,
    data        JSONB NOT NULL DEFAULT '{}',
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX events_run_idx ON events (run_id, event_id);

CREATE TABLE kb_access_log (
    access_id  BIGSERIAL PRIMARY KEY,
    task_id    BIGINT NOT NULL,
    attempt_no INT NOT NULL,
    endpoint   TEXT NOT NULL,
    query      TEXT NOT NULL,
    rule_refs  TEXT[] NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE FUNCTION forbid_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION '% chỉ cho phép thêm', TG_TABLE_NAME;
END $$;

CREATE TRIGGER events_append_only BEFORE UPDATE OR DELETE ON events
    FOR EACH ROW EXECUTE FUNCTION forbid_change();
CREATE TRIGGER kb_access_append_only BEFORE UPDATE OR DELETE ON kb_access_log
    FOR EACH ROW EXECUTE FUNCTION forbid_change();
CREATE TRIGGER rules_immutable BEFORE UPDATE OR DELETE ON rules
    FOR EACH ROW EXECUTE FUNCTION forbid_change();
CREATE TRIGGER reviews_append_only BEFORE UPDATE OR DELETE ON reviews
    FOR EACH ROW EXECUTE FUNCTION forbid_change();
