# Switch Console (Windows build)

Switch Console is a local-first desktop app (Electron) for managing local AI
coding-agent sessions — Claude Code, Codex, OpenCode, Antigravity, Cursor,
DeepSeek Harness, Pi, Kiro CLI and Junie — including a bundled local Switch
server (PostgreSQL + Python switch-core) that runs entirely on your machine.

This repository/package contains a ready-to-run **Windows x64 installer** built
from the Switch Console source.

## Download & install (end users)

1. Download **`SwitchConsole-Setup.zip`** from the
   [latest release](../../releases/latest).
2. Unzip it and run **`switch-console-x64.exe`** (NSIS installer).
   `switch-console-x64.msi` is also included in the release as an alternative.
3. Because this build is unsigned, Windows SmartScreen may show a warning —
   click **More info → Run anyway**.
4. Launch **Switch Console** from the Start menu and click **Get started**.

> The installer is per-user (no admin rights needed) and installs to
> `%LOCALAPPDATA%\Programs\Switch Console`.

### Requirements

- Windows 10/11 (64-bit)
- ~1 GB free disk space (the app includes its local server: PostgreSQL,
  Python 3.12 and switch-core)

## Build from source

### Prerequisites

- **Node.js 24.14.0** (see `.nvmrc` in `console/`)
- **pnpm 10.28.2** (`corepack enable` or `npm i -g pnpm@10.28.2`)
- Windows 10/11 x64

### Steps

```powershell
# 1. Install dependencies (workspace root is console/)
cd console
pnpm install

# 2. Build everything: workspace packages, Electron app, sidecar,
#    and the local-server bundle (uv, PostgreSQL, Python, switch-core, gateway UI)
#    -> produces console/apps/switch-console-desktop/dist-local-server/
pnpm run build

# 3. Package the Windows installers (NSIS .exe + MSI) into
#    console/apps/switch-console-desktop/release/
pnpm --filter @switch-console/desktop run package:win
```

`package:win` re-runs the full build. If `dist-local-server/` and `out/` are
already built, you can package directly:

```powershell
cd apps/switch-console-desktop
pnpm exec electron-builder --win --publish never --config electron-builder.config.ts
```

### Build notes (Windows-specific gotchas found while producing this build)

- **Hoisted node_modules:** this workspace uses `node-linker=hoisted`, so
  production dependencies live in `console/node_modules`, not the app's.
  electron-builder only packs the app dir, which used to produce an app that
  crashed on launch with `Cannot find package 'drizzle-orm'`. Before
  packaging, junction each desktop dependency from the workspace root into
  `apps/switch-console-desktop/node_modules` (e.g.
  `New-Item -ItemType Junction -Path ...\node_modules\drizzle-orm -Target ...\console\node_modules\drizzle-orm`).
- **`@parcel/watcher` native binary:** electron-builder does not collect the
  optional `@parcel/watcher-win32-x64` platform package. Copy its
  `watcher.node` to `node_modules/@parcel/watcher/build/Release/watcher.node`
  (the watcher's local-build fallback path) before packaging.
- **better-sqlite3** must contain the Electron ABI (146) Windows x64 binary.
- **Slow/flaky networks:** the local-server bundle downloads are covered by
  retries in `scripts/build-local-server-bundle.mjs`, and
  `UV_HTTP_TIMEOUT=300` is recommended for Python package downloads.
- Set `SWITCHDASH_SKIP_ELECTRON_REBUILD=1` when using the prebuilt
  better-sqlite3 binary.

## Repository layout

- `console/` — the Electron desktop app (pnpm workspace)
  - `console/apps/switch-console-desktop/` — the app; packaging config in
    `electron-builder.config.ts`
  - `console/packages/` — shared workspace packages
- Built installers are attached to **GitHub Releases** (the `.zip` contains
  the direct `.exe` installer).

## License

See `console/NOTICE` for upstream attribution (Switch Console is a fork).
Application code is Apache-2.0.
