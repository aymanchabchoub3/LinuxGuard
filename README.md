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
| Angular dashboard (`frontend/`) | done (v0.2), runs on **simulated** audit data |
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

- **Overview**: KPI cards, machine posture with security scores, priority findings,
  status donut, warnings by risk, score trend, recent audits, "Audit all machines"
- **Machines**: search, select all, SSH status pills, per-machine score and last audit
  time, Test SSH, Audit, batch audit, progress bar while auditing
- **Audit history**: filter by machine, scores, link to each report, clear history
- **Audit report**: score ring and grade, warnings by risk, filters, recommendations,
  export to **Markdown** and **JSON**, **print** layout
- **Compare**: score before/after with the delta, improved / regressed controls,
  one click to compare the two latest audits of a machine

## Design

- Small design system in `src/styles.scss` (tokens, buttons, cards, inputs) and shared
  components in `src/app/shared/` (icons, score ring, badges, page header)
- ENET'Com logo in the sidebar, mobile top bar, favicon and printed reports
  (files in `frontend/public/`: `logo-mark.png`, `logo-full.png`, `favicon.png`)
- Light and dark theme, responsive layout with a mobile drawer, keyboard focus styles,
  skip link, reduced-motion support, print stylesheet, per-page titles

## Security score

Each audit gets a score out of 100: 100 minus 12 per HIGH warning, 6 per MEDIUM,
2 per LOW (INFO costs nothing). An UNVERIFIABLE control costs half of a warning.
Grades: Good 90+, Fair 70+, Poor 50+, Critical below 50.
Test VMs: VM-A scores 94 (Good), VM-B scores 38 (Critical).
