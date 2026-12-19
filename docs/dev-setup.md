# Local development setup

Verified on 2026-12-19 on Windows 11 + WSL2 Ubuntu 26.04 (16 GB RAM host). Everything builds and runs inside
WSL; the Windows checkout (`D:\DRIC\Research\mattermost`) stays the source of truth for editing with Claude Code,
and the WSL clone (`~/src/mattermost`) is used for builds, the server and tests (the Windows drive is 3-10x slower
for `node_modules` and Go builds from WSL).

## 1. Tool versions

| Tool | Version | Source of truth |
|------|---------|-----------------|
| Go | 1.27.5 | `server/go.mod` (`go` line), `server/.go-version` |
| Node | 24.11.1 | `.nvmrc`, `mise.toml` |
| npm | 11.6.2 (ships with Node 24.11.1) | `webapp/package.json` `engines` |
| make, gcc, jq, unzip | distro packages | `build-essential jq curl unzip` |
| Docker Engine + compose v2 | 29.x / 2.40 | `docker.io docker-compose-v2 docker-buildx` (native in WSL) |

## 2. One-time setup (Windows side)

1. `%USERPROFILE%\.wslconfig`: give WSL at least 10 GB (`[wsl2]` `memory=10GB`, `swap=4GB`); then `wsl --shutdown`.
2. `wsl --set-default Ubuntu`. **Keep the distro off a small system drive.** Builds, `node_modules`, the Go cache,
   Docker images and the test database need 20+ GB and the WSL disk only grows. On this machine it filled C:
   and WSL stopped starting. Move it once (admin PowerShell):
   ```powershell
   wsl --shutdown
   wsl --manage Ubuntu --move D:\WSL\Ubuntu
   icacls D:\WSL\Ubuntu /grant "${env:USERNAME}:(OI)(CI)F" /T   # else: MountDisk/HCS/E_ACCESSDENIED
   ```
3. System packages (PowerShell, runs as root in that distro):
   ```powershell
   wsl -d Ubuntu -u root -- bash -c "apt-get update && apt-get install -y build-essential jq curl unzip docker.io docker-compose-v2 docker-buildx && usermod -aG docker $env:USERNAME"
   wsl --terminate Ubuntu
   ```
   Use the Ubuntu user name, if it differs from the Windows one, in `usermod`.
4. **Quit Docker Desktop** while developing. Native Docker in WSL and Docker Desktop both publish ports
   5432/9000/...; with both running, `make start-docker` fails with `address already in use`. (Docker Desktop's
   WSL integration did not take effect for Ubuntu on this machine, so we use native Docker instead.)

## 3. One-time setup (inside WSL, no sudo)

```bash
# Go 1.27.5 in ~/.local/go (verify the SHA256 from https://go.dev/dl/)
curl -fsSLo /tmp/go.tgz https://go.dev/dl/go1.27.5.linux-amd64.tar.gz
sha256sum /tmp/go.tgz   # compare with go.dev
rm -rf ~/.local/go && mkdir -p ~/.local && tar -C ~/.local -xzf /tmp/go.tgz

# Node 24.11.1 via nvm v0.40.3
git clone --branch v0.40.3 --depth 1 https://github.com/nvm-sh/nvm.git ~/.nvm
. ~/.nvm/nvm.sh && nvm install 24.11.1 && nvm alias default 24.11.1

cat >> ~/.bashrc <<'RC'
export PATH="$HOME/.local/go/bin:$HOME/go/bin:$PATH"
export NVM_DIR="$HOME/.nvm"; [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
RC

# Build copy: clone from the Windows checkout (or from GitHub)
git clone /mnt/d/DRIC/Research/mattermost ~/src/mattermost
cd ~/src/mattermost
git remote rename origin windows
git remote add origin https://github.com/Panhara28/mattermost.git
git remote add upstream https://github.com/mattermost/mattermost
git remote set-url --push upstream DISABLED-do-not-push-upstream
```

To bring Windows-side commits into the build copy: `git -C ~/src/mattermost pull --ff-only windows <branch>`.

## 4. Build

```bash
cd ~/src/mattermost/server
make setup-go-work           # creates go.work (server + server/public); never includes enterprise code
go build ./...               # ~2.5 min cold
cd ../webapp
npm ci                       # ~3 min; also builds platform/* packages
npm run build                # ~3.5 min, output in webapp/channels/dist
```

Check that the build carries no source-available code: `BUILD_TAGS` must not contain `sourceavailable`
(`make -pn | grep ^BUILD_TAGS`), see `docs/core-changes.md` CC-001.

## 5. Run

```bash
cd ~/src/mattermost/server
make start-docker            # postgres, minio, inbucket, redis, azurite, prometheus, grafana, loki, otel
make run-server              # or: go run ./cmd/mattermost (with MM_CUSTOM_DEFAULTS_PATH=$PWD/build/dev-custom-defaults.json)
# separate shell, for webapp hot reload:
make run-client
```

- Server: http://localhost:8065 (from Windows too). Health: `curl localhost:8065/api/v4/system/ping`.
- Email (Inbucket): http://localhost:9001.
- Stop: `make stop` (server + client), `make stop-docker` (containers). `make clean-docker` deletes their data.

## 6. Smoke test (what was verified)

On a fresh database the first account created becomes system admin. Verified through the REST API and the
WebSocket (`/api/v4/websocket`) with a throwaway script:

1. Create admin user → login → has `system_admin`.
2. Create team `devteam`, a second user, add them to the team and to `town-square`.
3. Second user opens the WebSocket and authenticates; admin posts a message.
4. Second user receives the `posted` event in real time; the post is readable through the API.
5. `GET /api/v4/license/client` reports `IsLicensed=false` (Team Edition, no license).

To repeat it by hand: open http://localhost:8065 in two browsers (normal + private window), sign up two users,
join the same team and channel, and post from one.

## 7. Tests

See `docs/baseline-tests.md` for the commands, timings and the known failures to compare against.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `make start-docker`: `failed to bind host port 0.0.0.0:5432: address already in use` | Quit Docker Desktop (or stop whatever owns the port), then run it again |
| `make start-docker`: `connection reset by peer` while pulling | Network hiccup during image download: run it again |
| `docker: could not be found in this WSL 2 distro` | You are on Docker Desktop's Windows shim; install native `docker.io` (step 2.3) |
| Webapp build or jest killed (OOM) | Raise WSL memory, or `--maxWorkers=2` |
| WSL won't start: `Wsl/Service/CreateInstance/E_FAIL` | The drive holding the distro's `ext4.vhdx` is full: free space or move the distro (step 2.2) |
| After `wsl --manage --move`: `MountDisk/HCS/E_ACCESSDENIED` | Grant your user Full control on the new folder (`icacls`, step 2.2) |
| Docker Desktop's `docker_data.vhdx` takes 20+ GB on C: | Not needed with native Docker: Docker Desktop → Troubleshoot → Clean / Purge data |
