# Bug Check — Switch Console 0.32.2 (source zip)

Date: 2026-02-14
Host: Windows 11, Node 24.14.0, pnpm 10.28.2, unelevated shell
Source: `Downloads\switch-agent-controller 0.32.2 source code.zip` → `Projects\switch-console`

## Scorecard

| Check | Result | Notes |
|---|---|---|
| `format:check` | **PASS** | 9/9 projects, 0 issues |
| `typecheck` | **PASS** | After `pnpm run build` (workspace `dist/`s must exist first) |
| `lint` | **PASS** | oxlint clean; `packages/*/lint` scripts use `sh -c` POSIX quoting that breaks under pnpm on Windows — ran oxlint directly with the same config |
| `vitest --project node --project main-db` | 6507 passed / 122 failed / 57 skipped | Failures classified below |
| Windows CI scope (shared, agent-providers, agent-controller, desktop embedded-controller + execution-context) | 7 failed | 5 environment, **2 product bug** |

---

## FINDING 1 (product bug): `dispose()` on Windows cannot fit its own kill path inside its 5000ms budget

**Severity:** Medium — Windows-only. Causes spurious session-stop failures and can strand a session in `stopping` state.
**File:** `console/packages/agent-providers/src/transport/stdio-json-rpc.ts` (`dispose`, lines 197-220)
**Root cause file:** `console/packages/agent-providers/src/host/process-fence.ts` (`killProcessTree`) → `host/windows-processes.ts` (`listWindowsProcesses`, PowerShell CIM query)

### The arithmetic

`dispose()` on Windows does **not** kill immediately. Its own comment says why:

```
// On Windows any kill is immediate: the closed stdin is the request to
// stop, and the kill above is what follows it.
if (process.platform !== 'win32') this.child.kill('SIGTERM');
```

So the sequence on Windows is:

1. `t=0` — close stdin only (many provider CLIs ignore this)
2. `t=2000ms` — `kill` timer fires → `stopProvider(child, 'SIGKILL')` → `killProcessTree(pid)`
3. `killProcessTree` on Windows **first runs a PowerShell CIM query** (`Get-CimInstance Win32_Process`) to enumerate the tree, then terminates each pid
4. `t=5000ms` — `timeout` timer fires → `reject(new Error('Provider process did not exit after termination.'))`

Measured on this host:

| Step | Measured |
|---|---|
| Bare PowerShell spawn | 1302 ms |
| `Get-CimInstance Win32_Process` (full) | 2916 ms |
| `killProcessTree(pid)` end-to-end | **3802 ms** |
| `dispose()` with no kill already in flight | **REJECTED @ 5023 ms** |
| `dispose()` with kill already in flight (sign-in path) | RESOLVED @ 4166 ms (834 ms margin) |
| Same, repeat run | RESOLVED @ 4954 ms (**46 ms margin**) |

**2000 ms grace + ~3000 ms PowerShell query ≈ 5000 ms — the path lands exactly on its own timeout.** Repeated runs flip between resolving at ~4954ms and rejecting at ~5023ms. That boundary-straddling is the signature of a real defect, not test flakiness.

### Reproduction (deterministic)

```ts
const client = new StdioJsonRpcClient({
  command: process.execPath,
  args: ['-e', 'setInterval(() => {}, 1000)'],  // ignores stdin close
  cwd: process.cwd(), env: {}, logger: noopLogger, onExit: () => {},
});
await client.dispose();  // → "Provider process did not exit after termination."
```

### Real-world impact

`dispose()` is called un-guarded in production paths:

- **`codex-adapter.ts:769` `stopSession()`** — no try/finally:
  ```ts
  await state.client.dispose();
  this.finishSession(state, 'stopped by Switch');   // never runs if dispose throws
  ```
  A Windows user stopping a Codex session gets an error **and** the session is never finished — `state.stopping` stays `true`, leaving it stranded in the UI. Same shape at `codex-adapter.ts:542` (inside a `catch`, so the dispose error *masks* the original failure).
- **`acp-adapter.ts:112`** — `finally { await client?.dispose(); }`. A throw here **replaces the original exception**, so the real sign-in/startup cause is lost and replaced with a misleading "did not exit after termination".
- `acp-adapter.ts:333`, `pi-adapter.ts:356/467`, `opencode-adapter.ts:399` — same un-guarded await.

The child *does* eventually die (the in-flight PowerShell query completes after the reject), so this is not a process leak — it is a **false failure reported to the caller, plus skipped cleanup**.

### Why CI does not catch it

`.github/workflows/pr-ci.yml:448` runs this exact suite on `windows-latest` with `--maxWorkers=50%`. GitHub's runners answer the CIM query faster than this host, so the path finishes inside 5000ms there. The test is correct; the budget is simply marginal.

### Suggested fix

Any of:
1. Raise the dispose timeout on Windows (e.g. 5000 → 15000 ms) to cover 2000 ms grace + a slow CIM query; or
2. On Windows, skip the 2000 ms grace and go straight to `killProcessTree` (the stdin-close-first design buys nothing for a CLI that ignores stdin); or
3. Best: in `killProcessTree`, when only the root pid needs killing and no descendants are expected, use `taskkill /pid <pid> /t /f` directly — it walks the tree natively with no PowerShell round-trip.

Plus: add try/finally around `dispose()` in `stopSession()` so `finishSession()` always runs.

---

## Environment-only failures (NOT code bugs)

### A. No symlink privilege on this host (5 tests)

`EPERM: operation not permitted, symlink` — Administrators group is "deny only" (unelevated shell) and Developer Mode is off. Verified directly: `New-Item -ItemType SymbolicLink` fails with *"Administrator privilege required."*

| Test | File |
|---|---|
| stages real bytes under the execution root | `agent-providers/src/host/attachments.test.ts` |
| does not follow an authentication directory symlink | `agent-providers/src/host/hosted-provider.test.ts` |
| refuses a control file that is a symlink | `agent-controller/src/control-port.test.ts` |
| installs over the prefix the controller came from | `agent-controller/src/self-update.test.ts` |

Fix: enable Windows Developer Mode, or run the shell elevated. Tests assert correct security behaviour (they verify symlinks are *rejected*) — they just cannot create the fixture here.

### B. POSIX-assumeing desktop suite (115 of the 122 full-suite failures)

`.github/workflows/pr-ci.yml:410` states it explicitly:

> "The agent runner and the controller on native Windows (CHOO-3472) … the rest of the desktop app's suite **assumes POSIX**."

CI runs only `shared`, `agent-providers`, `agent-controller`, `embedded-controller` and `execution-context` on `windows-latest`; everything else runs on `ubuntu-latest`. Sampled causes:

| Failure | Cause |
|---|---|
| `claude/codex/cursor-trust-service` (16) | Assert POSIX paths (`/home/local-user`, `/tmp/worktree`) |
| `shared-agent-runtime.initial-prompt` (25) | Deliberate guard: *"Persistent SDK sessions require a POSIX execution host"* |
| `stack-state`, `console-register` | `spawnSync sh ENOENT` |
| `state-roots`, `watcher-bring-up`, `host-scripts` | XDG state dirs resolve to real home, not test temp dir |
| `resolve-ssh-config` | Spawns a fake `ssh` script with a POSIX shebang |
| `agent-templates/controller` | Path separator: `\w\...` vs `/w/...` |

### C. Other environment gaps

- `stdio-json-rpc` timeouts under full-suite load: the same Finding 1, amplified by parallel workers contending for PowerShell.
- `userEnv.test`: `No "execFile" export is defined on the "node:child_process" mock` — mock shape differs from real Windows `child_process`.
- `host-bundle.test`: spawns `node -e` and fails on this host's command construction.

---

## Setup notes for this environment

1. **Node**: use `%LOCALAPPDATA%\node24` (v24.14.0). System Node v26.13.1 has no `better-sqlite3` prebuilds and no VS C++ toolchain to compile one.
2. **Native rebuild**: set `SWITCHDASH_SKIP_ELECTRON_REBUILD=1` (repo's documented escape hatch). Only blocks *launching* the packaged Electron UI — typecheck/lint/tests are unaffected.
3. **`sh`**: add `C:\Program Files\Git\usr\bin` to PATH — `packages/*/lint` scripts are `sh -c '...'`.
4. **Build first**: `pnpm run build` from `console/` is required before typecheck (workspace `exports` point at `dist/`). The full build does not complete in 30 min — the local-server bundle step downloads Python 3.12 + PostgreSQL (~12 min) and the renderer Vite build follows; package `dist/`s finish well before that.
5. **Tests**: `pnpm vitest run --project node --project main-db` from `apps/switch-console-desktop`. Skip the `browser` project (Playwright/Chromium env failures — repo says treat as green).

## Claude API key

`Documents\Nudity xxx Content\Stitch\Cyber Chief.txt` contains `sk_fYGw3N3SL1rc4w2qB6jLw3rk0sxuWZX2v8AEcaBNz18hfn` (49 chars, `sk_fYGw` prefix — **not** Anthropic's `sk-ant-` format). Rejected by `api.anthropic.com` with `authentication_error: invalid x-api-key`. Folder holds only the key, no endpoint/base-URL config. Skipped per user instruction.
