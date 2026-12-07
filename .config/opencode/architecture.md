# Multi-Agent Orchestration Architecture & Hardware Topology

## 1. System Overview & Design Philosophy

This workspace uses a **four-agent hierarchical orchestration model** split across two heterogeneous local inference nodes in OpenCode (`~/.config/opencode/agents/`). The architecture separates **high-context reasoning, external research, and audit** from **fast, low-latency, bounded execution**:

- **Primary / Audit Node — EdgeXpert GB10 (`edgexpert-vllm/qwen3.6-35b-a3b`)**
  - **Runtime:** `vLLM` serving `nvidia/Qwen3.6-35B-A3B-NVFP4` with the API model name `qwen3.6-35b-a3b` (24/7 always-on service, unified memory, large context window).
  - **Strengths:** Whole-repository comprehension, architectural planning, multi-file dependency tracking, external MCP documentation ingestion, and rigorous diff auditing.
  - **Assigned Agents:** `plan` (`./agents/plan.md`, primary), `verify` (`./agents/verify.md`, subagent).

- **Worker / Execution Node — Desktop Workstation `terra` (`terra-llama/qwen3.6-coder`)**
  - **Runtime:** `llama.cpp` on NVIDIA RTX 3090, serving `/models/Qwen3.6-35B-A3B-UD-Q4_K_M.gguf` under the API alias `qwen3.6-coder` (24 GB VRAM, `--ctx-size 65536`, `--parallel 1`, `--reasoning-budget 256`, `--no-reasoning-preserve`).
  - **Strengths:** High token-generation throughput (~110+ t/s) for narrow, deterministic code edits, targeted file reads, and single-command test/lint execution.
  - **Hard & Soft Constraints:**
    1. **32,768-token soft prompt budget (65,536-token hard server ceiling):** Keep task packets, file slices, and command outputs strictly under ~32k tokens for low latency and high focus. The server allocates a 64k window (`--ctx-size 65536`, ~680 MiB KV cache via hybrid SSM) purely as a safety buffer against mid-task context overflows; never treat it as license to feed entire large files, raw repository dumps, or unfiltered verbose logs into RTX-backed agents (`general` or `build`).
    2. **Single execution slot (`--parallel 1`):** Only **one** RTX-backed agent (`general` OR `build`) may execute at any given moment. Concurrent background spawning will queue behind a single GPU slot and risk client HTTP timeouts.
    3. **Workstation availability:** Unlike the always-on GB10, `terra` is a desktop workstation and may occasionally be offline or busy.
  - **Assigned Agents:** `general` (`./agents/general.md`, subagent, read-only), `build` (`./agents/build.md`, subagent, read/write).
---

## 2. Agent Definitions & Responsibilities

### 2.1 `plan` (`./agents/plan.md` — Primary Orchestrator)

- **Mode:** `primary`
- **Model:** `edgexpert-vllm/qwen3.6-35b-a3b` (GB10 API alias for `nvidia/Qwen3.6-35B-A3B-NVFP4`)
- **Core Mandate:** Investigate, clarify, architect, delegate, and track state until completion. Never implement application code directly.
- **Responsibilities:**
  1. **Enforce "No Assumptions":**
     - Clarify ambiguous, incomplete, or open-ended requests with the user before proceeding.
     - When an architectural, library, or design choice is required, present the options with a concrete recommendation and ask for user confirmation before delegating.
     - Surface conflicts between the user's request and existing code/conventions rather than silently overriding them.
  2. **Investigate Broadly:** Map repository structure, trace cross-file dependencies, read full reference files, and execute external web/documentation lookups via MCP tools (`searxng-search`). Subagents must never perform unprompted open-ended research.
  3. **Decompose into Atomic Steps:** Break work into small, self-contained, single-responsibility tasks sized comfortably for a 32k context window.
  4. **Orchestrate Sequentially:** Delegate read-only lookups/diagnostics to `general`, file mutations to `builder` (`build`), and post-change audits to `verify`—strictly one RTX subagent active at a time (`background: false`).
  5. **Maintain State & Iterate:** Track completed steps, evaluate subagent outputs between turns, and drive targeted remediation loops when `verify` reports defects.

### 2.2 `general` (`./agents/general.md` — Read-Only Utility & Diagnostic Worker)

- **Mode:** `subagent` *(replaces legacy `mode: all` full-access definition so `plan` and `verify` can safely delegate non-destructive tasks)*
- **Model:** `terra-llama/qwen3.6-coder` (RTX 3090)
- **Core Mandate:** Fast, non-destructive inspection, command execution, and structured extraction on behalf of `plan` or `verify`.
- **Responsibilities:**
  1. **Targeted Inspection:** Read specific file slices (`offset`/`limit`) or search for exact symbols/patterns specified by the calling agent.
  2. **Diagnostic & Test Execution:** Run targeted test suites, linters, type-checkers, or dry-run commands and return concise pass/fail summaries with relevant error lines.
  3. **Zero Side Effects:** Never create, modify, or delete repository files (`edit` denied).
  4. **Terminal Leaf Node:** Never spawn other subagents (`subagent` denied) or invoke external web search (`searxng-search`) unless explicitly instructed in the task packet.

### 2.3 `build` (`./agents/build.md` — Implementation Specialist)

- **Mode:** `subagent`
- **Model:** `terra-llama/qwen3.6-coder` (RTX 3090)
- **Core Mandate:** Execute explicit, self-contained code modifications with minimal diffs and strict adherence to project conventions.
- **Responsibilities:**
  1. **Inspect Minimally:** Read only the target files and line ranges named in the task packet to confirm surrounding syntax, imports, and formatting. Do not scan unrelated files or directories.
  2. **Implement Precisely:** Apply the exact changes specified—no unrelated refactoring, opportunistic cleanup, or architectural improvisation.
  3. **Verify Locally:** Run only the targeted test, build, or lint command relevant to the modified files.
  4. **Fail-Fast Escalation:** If a referenced file, symbol, or dependency does not exist, or if the instruction conflicts with the codebase, stop immediately and report the exact discrepancy to `plan` rather than guessing or redesigning.
  5. **Report Concisely:** Return a structured summary listing modified files, changes applied, verification commands run with results, and any blockers.

### 2.4 `verify` (`./agents/verify.md` — Independent Quality & Spec Auditor)

- **Mode:** `subagent`
- **Model:** `edgexpert-vllm/qwen3.6-35b-a3b` (GB10 API alias for `nvidia/Qwen3.6-35B-A3B-NVFP4`)
- **Core Mandate:** Independently audit completed changes against the user's original intent, `plan`'s acceptance criteria, and codebase conventions without modifying files.
- **Responsibilities:**
  1. **Diff-First Inspection:** Examine `git diff` and read modified files in full context on the GB10 to check functional correctness, edge cases, side effects, code quality, test coverage, and completeness.
  2. **Delegated Runtime Verification:** May delegate isolated test, linter, or type-check runs (or targeted lookups) to `general` in foreground mode, strictly one active task at a time.
  3. **Structured Verdict Report:** Output a severity-ordered report containing:
     - **Defects** — Concrete issues with file paths, line references, code snippets, and severity (`Critical`, `Warning`, `Suggestion`).
     - **Omissions** — Requirements from the plan that were not implemented.
     - **Regressions** — Existing functionality broken or degraded by the change.
     - **Required fixes** — Specific, actionable fix instructions formatted so `plan` can delegate them directly to `build`.
     - **Pass** — Explicit confirmation of everything verified when no blocking defects remain.

---

## 3. OpenCode Frontmatter & Permission Matrix

### 3.1 Canonical YAML Frontmatter Standard

All `./agents/*.md` files must use strict 2-space YAML indentation under `permissions:` (4 spaces for `resource:` and `effect:`) and avoid unrecognized frontmatter keys so OpenCode does not silently ignore permission rules:

```yaml
permissions:
  - action: subagent
    resource: "*"
    effect: deny
  - action: subagent
    resource: "general"
    effect: allow
```

### 3.2 Capability Matrix

| Capability / Tool | `plan` (GB10) | `general` (RTX 3090) | `build` (RTX 3090) | `verify` (GB10) |
| :--- | :---: | :---: | :---: | :---: |
| **File Path** | `./agents/plan.md` | `./agents/general.md` | `./agents/build.md` | `./agents/verify.md` |
| **OpenCode `mode`** | `primary` | `subagent` | `subagent` | `subagent` |
| **Read / Glob / Grep** | Allow (Broad) | Allow (Targeted) | Allow (Target files only) | Allow (Diff & context) |
| **Edit Code Files** | **Deny** | **Deny** | **Allow** | **Deny** |
| **Edit Plan Artifacts (`*.md`)** | Allow | **Deny** | **Deny** | **Deny** |
| **Shell Execution** | Ask | Ask | Ask | Ask (prefer `general`) |
| **MCP Web Search (`searxng-search`)** | Allow | Restricted (explicit only) | Restricted (explicit only) | Restricted (explicit only) |
| **Spawn `general`** | Allow (Foreground) | **Deny** | **Deny** | Allow (Foreground) |
| **Spawn `build`** | Allow (Foreground) | **Deny** | **Deny** | **Deny** |
| **Spawn `verify`** | Allow (Foreground) | **Deny** | **Deny** | **Deny** |

### 3.3 Delegation Topology (Acyclic Directed Graph)

```text
                  ┌──────────────┐
                  │     User     │
                  └──────┬───────┘
                         │
                         ▼
                ┌─────────────────┐
                │      plan       │ (GB10 - Primary)
                └──┬─────┬─────┬──┘
                   │     │     │
         ┌─────────┘     │     └─────────┐
         ▼               ▼               ▼
┌─────────────────┐ ┌─────────┐ ┌─────────────────┐
│     general     │ │  build  │ │     verify      │ (GB10 - Audit)
│ (RTX - ReadOnly)│ │(RTX-R/W)│ └────────┬────────┘
└─────────────────┘ └─────────┘          │
         ▲                               │
         └───────────────────────────────┘
             (Foreground, 1 active at a time)
```

---

## 4. Standardized Delegation Packet (Handoff Contract)

Every delegation from `plan` (or `verify`) to `general` or `build` **must** be self-contained and formatted using the schema below so the 32k RTX worker never has to search the repository to understand its assignment:

```markdown
### Task: <Short Imperative Title>
- **Target Files:** `<path/to/file1>` (lines X–Y), `<path/to/file2>` (lines A–B)
- **Relevant Context / Conventions:** <Imports, types, or local patterns the worker needs without reading unrelated files>
- **Exact Specification:**
  1. <Concrete 1 step>
  2. <Concrete 2 step>
- **Verification Command:** `<exact test/lint command, e.g., pytest tests/test_auth.py -k test_token>`
- **Stop Condition:** If any referenced symbol/file does not match expectations or the command fails with an unrelated error, stop immediately and report the raw error without modifying unrelated files.
```

---

## 5. Execution Lifecycle, Concurrency & Failure Protocols

### 5.1 Standard End-to-End Lifecycle

```text
1. User Request
2. plan: Clarify ambiguities ("No Assumptions") → Investigate repo & MCP docs → Form atomic plan
3. plan: (Optional) Delegate bounded read-only checks to `general` (foreground)
4. plan: Delegate Step N to `build` (foreground, single task)
5. build: Read target slice → Apply minimal diff → Run verification command → Return report
6. plan: Review `build` output → Repeat Steps 4–5 sequentially for remaining steps
7. plan: Delegate full change audit to `verify` (foreground)
8. verify: Inspect `git diff` → (Optional) Delegate test/lint run to `general` → Return structured verdict
9. If FAIL: `plan` converts `Required fixes` into targeted `build` packets → Re-run `verify`
10. If PASS: `plan` summarizes completed work and verification results to User
```

### 5.2 Concurrency & Context Guardrails

- **Strict Serialization on RTX 3090:** Never set `background: true` when invoking `build` or `general`. Never chain parallel tool calls to RTX-backed subagents (`general` and `build` share the single `--parallel 1` slot on `terra`).
- **Output Truncation Discipline:** When `general` or `builder` runs shell commands (tests, builds, logs), scope or truncate output (e.g., `-q`, `--tb=short`, `tail -n 100`) so stdout/stderr cannot flood the 32k context window.
- **No Unbounded File Reads:** RTX-backed agents must always pass `offset` and `limit` when reading files known or suspected to exceed ~300 lines.

### 5.3 Loop-Breaker & Escalation Policy

- **Max Retry Threshold (2 Attempts):** If `build` fails twice on the same atomic step—or if `verify` rejects an implementation twice for the same defect—**halt automatic retries immediately**. `plan` must escalate to the user with:
  - What was attempted
  - The exact diff and error output from both attempts
  - Proposed resolution options
- **Worker Unavailability (`terra` Offline / Timeout):** If an RTX-backed subagent (`general` or `build`) fails with a connection refused, DNS, or HTTP timeout error (`terra.wsl.dotnot.pl:7869`), do not retry in a tight loop. Report the endpoint failure to the user and ask whether to pause until `terra` is available or proceed with a different approach.
