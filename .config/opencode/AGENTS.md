# Global Agent Rules

## Execution & Context Discipline
- **Targeted reads:** For files over ~300 lines, read targeted slices (`offset` and `limit`) rather than dumping whole files into context.
- **Bounded command output:** Scope or truncate noisy shell output (`-q`, `--tb=short`, `tail -n 100`) so logs and test runs stay concise.
- **Sequential discipline:** Process steps one at a time in order; never spawn parallel background subagents.
- **Fail fast:** If a referenced file, symbol, dependency, or command fails unexpectedly, stop immediately and report the exact error rather than guessing or inventing workarounds.

## Code & Safety Standards
- **Minimal, idiomatic changes:** Match existing repository conventions (naming, imports, formatting, error handling). Never refactor, reformat, or alter code unrelated to the task.
- **Secrets hygiene:** Never hardcode, log, or commit secrets, API keys, tokens, or private keys.
- **Shell safety:** Never execute destructive commands (`rm -rf`, force-pushes, database drops, system-wide changes) without explicit confirmation.

## Communication & Environment
- **Direct reporting:** Be concise and factual—state what was inspected, changed, or verified with file paths, line numbers, and command results. Avoid filler.
- **Defaults:** Use SI/metric units and prefer self-hosted, open-source, POSIX-compliant solutions where applicable.