# LinuxGuard — Auditor

The `auditor/` directory contains the Bash security auditing engine of LinuxGuard (v0.4.0). It inspects Linux configurations, identifies potential security risks and generates a structured JSON report with findings, risk levels, evidence and recommendations.

The auditor is **read-only**: it does not apply security fixes or change audited system files, services, permissions or firewall rules. It creates or replaces its own report and may adjust ownership of its output directory and report when launched through `sudo`.

## 1. Directory structure

```text
auditor/
├── README.md
├── linuxguard.sh
├── lib/
│   ├── common.sh
│   ├── users.sh
│   ├── ssh.sh
│   ├── network.sh
│   └── firewall.sh
├── report/
│   └── .gitkeep
└── tests/
    ├── run_tests.sh
    └── fixtures/
        └── .gitkeep
```

| Component | Responsibility |
|---|---|
| `linuxguard.sh` | Entry point: parses arguments, identifies the system, loads modules, runs checks and generates the report. |
| `lib/common.sh` | Shared control metadata, permission comparison, result collection, summary and JSON serialization. |
| `lib/users.sh` | Checks UID 0 accounts, sensitive file permissions and unexpected SUID executables. |
| `lib/ssh.sh` | Inspects SSH configuration parameters. |
| `lib/network.sh` | Identifies unexpected listening ports and inventories listening services. |
| `lib/firewall.sh` | Inspects the first supported firewall tool found. |
| `report/` | Reserved directory; not the default report destination. |
| `tests/run_tests.sh` | Automated tests using simulated systems. |
| `tests/fixtures/` | Reserved fixture directory; test data is generated dynamically. |

## 2. Prerequisites

The initial repository targets Ubuntu; the project also runs on Kali Linux. Validate each control on the target distribution.

- Bash 4 or later.
- Standard Linux utilities, including `awk`, `grep`, `sort`, `tr`, `wc`, `stat`, `find`, `sed`, `paste`, `id`, `hostname` and `date`.
- `ss` (provided by `iproute2`) for network checks.
- A supported firewall tool: `ufw`, `firewall-cmd`, `nft` or `iptables`.
- `dpkg` for identifying package-owned SUID files on Ubuntu.
- Root privileges for full firewall and listening-process checks.
- `python3` (required for regression tests); `sha256sum` for test snapshots.

The auditor does not install dependencies automatically.

## 3. Usage

Run the following commands from the repository root:

```bash
bash auditor/linuxguard.sh
```

For checks requiring administrator privileges:

```bash
sudo bash auditor/linuxguard.sh
```

To choose a report destination or display help:

```bash
bash auditor/linuxguard.sh --output ./results
bash auditor/linuxguard.sh --help
```

| Option | Description |
|---|---|
| `--root DIR` | Treat an existing directory as the filesystem root for file-based checks. Defaults to `/`, or the value of `LINUXGUARD_ROOT` if set. |
| `--output DIR` | Set an explicit report directory (default: unique directory under `./output/`). |
| `-h`, `--help` | Display usage information. |

The `--root` option is intended for trusted test fixtures. It does not isolate live network or firewall commands from the host. The automated tests use mocked commands where needed. Use a dedicated output directory outside sensitive system locations.

## 4. Security controls

The auditor implements 12 controls across four modules.

| ID | Control | Warning condition / purpose | Risk |
|---|---|---|---|
| USR-001 | UID 0 accounts | An account other than root has UID 0. | HIGH |
| USR-002 | `/etc/shadow` | Permissions exceed `640`. | HIGH |
| USR-003 | `/etc/passwd` | Permissions exceed `644`. | MEDIUM |
| USR-004 | `/etc/sudoers` | Permissions exceed `440`. | HIGH |
| USR-005 | SUID binaries | Unexpected SUID files not recognized as standard or package-owned. | MEDIUM |
| SSH-001 | Root login | `PermitRootLogin yes`. | HIGH |
| SSH-002 | Password authentication | `PasswordAuthentication yes`. | MEDIUM |
| SSH-003 | Empty passwords | `PermitEmptyPasswords yes`. | HIGH |
| SSH-004 | X11 forwarding | `X11Forwarding yes`. | LOW |
| NET-001 | Exposed ports | Unexpected ports listening on all interfaces (only port 22 is expected by default). | MEDIUM |
| NET-002 | Listening services | Informational inventory of listening services and processes. | INFO |
| FW-001 | Firewall | No supported tool found or the selected firewall check fails. | HIGH |

Permission limits are evaluated as allowed permission bits, not simply as decimal numbers. More restrictive permissions are accepted.

### Result statuses

- `OK`: the control passes its implemented criteria.
- `WARN`: a potentially risky configuration is detected and should be reviewed.
- `UNVERIFIABLE`: the control cannot be evaluated, for example because required information or privileges are unavailable.

Risk (`HIGH`, `MEDIUM`, `LOW`, `INFO`) is separate from status. A warning is not proof of a vulnerability, and an OK result is not a guarantee of system security.

## 5. Execution flow

```text
linuxguard.sh
    ├── Load common.sh and audit modules
    ├── Detect system and privileges
    ├── run_users_module()
    ├── run_ssh_module()
    ├── run_network_module()
    ├── run_firewall_module()
    ├── print_summary()
    └── write_json_report()
```

Each module calls `record_result()` from `common.sh`. This shared function associates the control with its metadata, stores the result and prints the finding. Once all modules finish, the main script prints the status counts and writes the JSON report.

## 6. Audit report

The default report is `./output/audit_<UTC>_<random>/report.json`, relative to the current working directory.

Default runs preserve previous reports. An explicit `--output DIR` replaces the report at that destination. To preserve separate VM reports, use different output directories:

```bash
# Run on VM-A (hardened)
sudo bash auditor/linuxguard.sh --output ./output/vm-a

# Run on VM-B (risky)
sudo bash auditor/linuxguard.sh --output ./output/vm-b
```

The report contains:

| Field | Description |
|---|---|
| `tool`, `version` | Auditor name and version. |
| `generated_at` | UTC generation timestamp. |
| `host`, `system`, `privileges` | Machine name, distribution and execution privileges. |
| `summary` | Counts of `ok`, `warn` and `unverifiable` controls. |
| `controls` | Array of detailed control results. |

Each control contains `id`, `module`, `title`, `status`, `risk`, `finding`, `recommendation` and `evidence`.

The backend now consumes the JSON report, validates the control catalog, and stores audit history in SQLite. Recommendations are included with their risk levels; the auditor does not explicitly sort them by priority. Review HIGH-risk warnings first, then MEDIUM and LOW, and investigate unverifiable results separately. Reports may contain sensitive host and service information; share them only with authorized people.

## 7. Automated tests

From the repository root:

```bash
chmod +x auditor/linuxguard.sh
bash auditor/tests/run_tests.sh
sudo bash auditor/tests/run_tests.sh
```

The test script creates temporary clean, risky and empty filesystem fixtures. It mocks network and firewall commands for the clean and risky scenarios and checks expected statuses, including privilege-dependent results. It also checks that the risky fixture's file contents and permissions are unchanged, that the report contains 12 controls and (if Python is available) that the report is valid JSON.

The script currently exercises 63 assertions. It prints the number of passed and failed assertions and exits with a nonzero status if an assertion fails. Automated fixture tests complement, but do not replace, testing on the two real Linux VMs.

## 8. Known limitations

- Real systems use native `sshd -T` (global scope). If it fails, the result is UNVERIFIABLE. Test fixtures retain a simplified parser; conditional Match contexts are not evaluated.
- The expected-port list is hardcoded to port 22. Legitimate services may produce warnings. Listening on all interfaces does not prove external reachability.
- The firewall check uses the first installed supported tool. Its criteria vary by tool and do not establish the security of every firewall rule.
- Command failures and incomplete SUID scans are handled explicitly where detected. The limited scan scope, package-name policy and unusual filenames may still limit accuracy.
- The auditor provides configuration checks, not a comprehensive vulnerability scan or penetration test.
- Recommendations are advisory only; no automatic remediation is performed.

## 9. Related documentation

- [Project README](../README.md)
- [Security controls catalog](../docs/controls.md)
- [Design decisions](../docs/decisions.md)
- [Security recommendations](../docs/recommendations.md)

