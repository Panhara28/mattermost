# Baseline test results

The upstream suites as they ran on our fork **before any feature work**, so later failures can be compared
against them. The test-runner subagent marks a failure listed here as KNOWN, not new.

- Commit: `8b7e6f48b4` on `chore/agentic-sdlc-setup` (upstream `ad500d6569` + our SDLC setup and CC-001; no
  product code changed). Run 2026-12-19.
- Machine: WSL2 Ubuntu 26.04, 10 GB RAM, 20 vCPU; Go 1.27.5, Node 24.11.1; services from `make start-docker`.
- Build: no `sourceavailable` tag, no enterprise directory (`go.work` = `server` + `server/public`).

## Summary

| Suite | Command | Result | Time |
|-------|---------|--------|------|
| Webapp `channels` | `npm test -- --ci --silent --maxWorkers=4` (in `webapp/channels`) | 1439 suites passed, 1 skipped; **20,361 tests passed, 0 failed**, 11 skipped/todo | 6.3 min |
| Webapp `platform/client` | `npm test` | 4 suites, **154 passed**, 0 failed | 2 s |
| Webapp `platform/components` | `npm test` | 5 suites, **44 passed**, 0 failed | 3 s |
| Webapp `platform/shared` | `npm test` | 3 suites, **11 passed**, 0 failed | 1 s |
| Webapp `platform/eslint-plugin` | `npm test` (node --test) | **1 passed** | <1 s |
| Server, all packages (200: 101 with tests passed, 97 have no tests, 2 failed) | `gotestsum -- -p 3 -timeout 90m <all packages but enterprise>` | **34,085 tests, 7 failed** (failures below), 30 skipped; `api4` hit the 90 min timeout | 90 min |
| Server `channels/api4`, the 298 top-level tests the timeout cut off | `gotestsum --rerun-fails=3 -- -timeout 3h -run '<those tests>'` | **1,601 tests, all passed except `TestS3TestConnection`** | 30 min |

Webapp total: **20,571 tests, 0 failures.** Server: **all tests pass except the 2 known environment failures**.

## Known failures (KNOWN, environment-dependent)

| Test | Package | Why | Fix in our environment |
|------|---------|-----|------------------------|
| `TestFormatMillis/negative_time` | `server/public/utils/timeutils` | Assumes the machine runs in UTC. This machine is UTC+7, so a 1919 date formats with the historical `+06:42` offset. Passes with `TZ=UTC` (verified). | Run server tests with `TZ=UTC` (as upstream CI does). |
| `TestS3TestConnection` (`/as_system_admin`, `/desanitizes_FakeSetting_using_running_config`) | `server/channels/api4` | Needs a MinIO bucket named `mattermost-test` (`model.MinioBucket`). `make start-docker` starts MinIO but does not create the bucket; upstream CI creates it beforehand. Failed on all 4 attempts. | Create the bucket once after `make start-docker` (e.g. `mc mb local/mattermost-test` with the dev credentials from `server/build/docker-compose.common.yml`). |

No other test failed, and no test was flaky enough to need a re-run in the api4 remainder.

## How to run (and how not to)

```bash
cd ~/src/mattermost/server
make start-docker                           # Postgres must be up, or every DB package fails at setup
TZ=UTC make test-server                     # upstream target: gotestsum, --rerun-fails=3, long timeout
# One package while working:
TZ=UTC go test -race ./channels/app/... -run TestName

cd ~/src/mattermost/webapp
npm run test                                # all workspaces
npm run test --workspace channels -- <path>
```

Lessons from this run:

- **Timeout:** `channels/api4` alone needs ~2 h on this machine. Use upstream's targets (3 h timeout) or a
  timeout of at least 3 h; 90 min is too short.
- **WSL idle shutdown:** when no WSL command is running, WSL can stop the VM and with it Docker; containers then
  show `Exited (255)` and tests fail with `connection refused` on `127.0.0.1:5432`. Run `make start-docker` in the
  same session as the tests.
- **Disk:** the first attempt filled the C: drive (WSL disk image) and corrupted the dev Postgres volume
  (`could not locate a valid checkpoint record`). Keep the distro on a large drive (`docs/dev-setup.md`) and reset
  a corrupted dev database with `make clean-docker && make start-docker`.
- The plain `go test` runs here used no `-race`; CI (`.github/workflows/ci.yml`) runs `-race` on changed packages
  only.

## Not run yet

- **Playwright e2e** (`e2e-tests/playwright`): needs the testcontainers server image and ~1 h. Run before the first
  feature PR that changes a user flow, and record its baseline here.
- **`make check-style`** (golangci-lint, vet): run before the first Go PR, record any upstream findings here.
- **Race detector** over the full server suite (`make test-server-race`, ~3 h+).
