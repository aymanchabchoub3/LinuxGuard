# LinuxGuard

A **read-only** security auditor for Linux systems, with an Angular dashboard.

> LinuxGuard inspects a system and reports findings. It never changes system
> files, permissions, services or firewall rules.

## Target
- Distribution: **Ubuntu 26.04 LTS** (other distributions are not supported in the MVP)

## Status

| Part | State |
|---|---|
| Test VMs (VM-A hardened, VM-B risky) | done (see `vm/test-plan.md`) |
| Controls catalog (12 controls) | done (see `docs/controls.md`) |
| Angular dashboard (`frontend/`) | done, runs on **simulated** audit data |
| Auditor (`auditor/`) | skeleton only: OS and privilege detection |
| Backend (`backend/`) | not started |

The dashboard currently shows simulated results. Test SSH and Audit are
simulations until the auditor modules and the backend are written.

## Repository layout

```
auditor/    Bash auditor (skeleton), report tools, test fixtures
backend/    reserved for the API (not started)
frontend/   Angular dashboard
docs/       controls catalog, decisions log, example reports
vm/         description of the two test VMs
```

## Run the dashboard

Requirements: Node.js LTS and npm.

```bash
cd frontend
npm install
npx ng serve
```

Open http://localhost:4200. Other commands: `npx ng build`, `npx ng test`.

Angular CLI 22 was used. If you use another major version, run
`npx ng version` and expect small differences.

## Run the auditor skeleton

Run it on a Linux machine (or a VM, see `vm/test-plan.md`):

```bash
chmod +x auditor/linuxguard.sh
./auditor/linuxguard.sh
```

## Documentation
- `docs/controls.md`: every control, its source, thresholds and recommendation
- `docs/decisions.md`: design decisions and their reasons
- `vm/test-plan.md`: how the two test VMs are built and what is wrong on VM-B

## Dashboard pages

- **Overview**: counters, status donut, warnings trend, recent audits
- **Machines**: register VMs, Test SSH, Audit, batch audit
- **Audit history** and **audit detail**: controls sorted by priority, filters
- **Compare**: improved / regressed controls between two audits
- Light and dark theme, responsive layout, keyboard focus styles
