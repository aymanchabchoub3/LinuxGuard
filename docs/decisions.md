# Decisions log

## D-001: Target distribution is Ubuntu 26.04 LTS
- Context: the audit relies on `ss`, `ufw`, systemd and the `/etc/ssh` layout, which differ between distributions.
- Decision: support only Ubuntu 26.04 LTS in the MVP (the version installed on the test VMs).
- Consequence: the README states the limit. Other distributions may give UNVERIFIABLE or wrong results.

## D-002: The auditor is read-only
- Context: the project forbids automatic fixes and file changes.
- Decision: every command is inspection only. No chmod, sed -i, ufw enable or systemctl restart.
- Consequence: a final test compares file hashes before and after an audit.

## D-003: Three statuses plus a separate risk level
- Decision: status (OK, WARN, UNVERIFIABLE) says what was found. Risk (HIGH, MEDIUM, LOW, INFO) says how serious a WARN would be.
- Consequence: an UNVERIFIABLE result still carries a risk, since it may hide a problem.

## D-004: JSON first, Markdown second
- Decision: the auditor writes a JSON report and the Markdown report is generated from it.
- Consequence: one source of truth for the dashboard and the documents.

## D-005: Agentless SSH instead of an installed agent (changed from the first plan)
- Context: the first plan only imported JSON reports. The chosen UI connects to machines over SSH.
- Decision: the backend will connect over SSH with a dedicated low-privilege user and a key, and run a fixed allowlist of read-only commands.
- Safeguards: key login only, no sudo for that user, only the key path is stored (never the key), input validation on host and username, no free-form command from the browser.

## D-006: Tests use fixture folders
- Decision: the auditor takes a `--root` option so tests can point to a fake directory tree.
- Consequence: tests are repeatable on any machine.

## D-007: Dashboard first, with simulated data
- Context: the screens were designed before the auditor modules.
- Decision: results are simulated by `frontend/src/app/core/fake-audit.ts`, shaped like the planned JSON.
- Consequence: replacing the simulation by real results should not change the screens.

## D-008: Security score per audit
- Context: a list of controls is hard to compare at a glance.
- Decision: score = 100 minus penalties for WARN (HIGH 12, MEDIUM 6, LOW 2, INFO 0). An UNVERIFIABLE control costs half. Grades: Good 90+, Fair 70+, Poor 50+, Critical below.
- Consequence: the score is only a summary. The controls, evidence and recommendations remain the source of truth. The formula lives in `frontend/src/app/core/scoring.ts` and is covered by tests.

## D-009: Dates are stored as ISO 8601
- Decision: audit dates are ISO strings, formatted by the UI (absolute and relative).
- Consequence: the saved data key changed to `linuxguard.v3`, so audits saved by older versions are ignored.

## D-010: Real API (v0.3.0)
- Python standard library and SQLite, loopback only. The dashboard reads /api/state.
- Local scans execute Bash at backend user privilege. Remote scans ship only trusted project scripts in a temporary archive; OpenSSH verifies known host keys.
- Privileged CLI reports can be imported; the web server refuses root.
- Prior frontend simulated records are not migrated.
- Default CLI reports get unique private directories, independently of SQLite.
- Angular build is bundled in the release ZIP. Node is needed only for rebuilding.

## D-011: Privileged audit (v0.4.0)

An administrator explicitly installs a fixed helper and root-owned auditor on each authorized target. The Python process stays unprivileged, invokes only the installed helper through noninteractive sudo, and never uploads scripts for privileged execution. The helper takes no arguments and uses a clean environment and private output. A failed privileged audit does not fall back to a standard report.

## D-012: Audit chronology and verification coverage

Generation time still determines the newest report. The last complete report (zero UNVERIFIABLE controls) is displayed independently. The API stores a separate storage timestamp and deduplicates new imports by machine, generation time, stable metadata and control content. Existing history is preserved.
