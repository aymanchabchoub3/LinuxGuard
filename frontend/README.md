# LinuxGuard Angular dashboard

UI preserved from the original project with real API integration.

Run the prebuilt application from the repository root with `./start.sh`.
For development, run `python3 backend/server.py` at the repository root,
then `npm ci && npm start` inside this folder. Browse http://127.0.0.1:4200.

```bash
npm ci
npm run build
npm test -- --watch=false
```

Machine inventory and audit history are stored in SQLite by the backend. The UI tests use mocked API responses, not real SSH hosts. The fake-audit module is used only by unit tests and is not used in production audits.
