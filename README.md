# OvertChat + OpenCode sidecar

One image that runs the OvertChat Host Connector and OpenCode v2 side by side:
the connector dials out to your OvertChat server and drives OpenCode inside
this container, so you can use your agents from any OvertChat client.

- Multi-arch image on GHCR: `ghcr.io/sagi-cha/overtchat-opencode-sidecar` (amd64 + arm64)
- Only two bind mounts, no named volumes: your project folder at `/workspace`
  and your OpenCode config folder at `~/.config/opencode`
- Node 22 and Python 3 pre-installed
- Globally installed packages persist across container recreation and image
  rebuilds (see below)

## Quick start

Copy `compose.sidecar.yml` next to your OvertChat `compose.yml`, adjust the
host paths and `OVERTCHAT_SERVER_URL` (your LAN address), then:

```sh
docker compose -f compose.yml -f compose.sidecar.yml config   # sanity check
docker compose -f compose.yml -f compose.sidecar.yml up -d
```

First start needs a pairing code: in OvertChat, open **Settings -> Agents ->
Pair a connector** and copy the pair code. Set it as `OVERTCHAT_PAIR_CODE` in
your `.env` (or the shell) and recreate the service:

```sh
OVERTCHAT_PAIR_CODE=<code> docker compose -f compose.yml -f compose.sidecar.yml up -d --force-recreate agent
```

The entrypoint pairs once, writes `./opencode-config/overtchat/connector.json`,
and from then on just runs the connector. You can remove `OVERTCHAT_PAIR_CODE`
afterwards. Plain HTTP on a LAN is allowed because the overlay sets
`HOST_CONNECTOR_ALLOW_INSECURE_HTTP=true` on the app service; prefer
`http://<lan-ip>:4718` or your configured `BETTER_AUTH_URL` port.

Then in OvertChat open an agent session, pick this connector and OpenCode 2,
and choose a folder under `/workspace` as the working directory.

## Persistence

Everything durable lives in the two mounts; there are no Docker volumes, so
`docker compose rm` and image rebuilds lose nothing:

| What | Where |
|---|---|
| Projects, `node_modules`, project venvs | `./workspace` |
| Global Python packages | `./workspace/.persist/venv` (first on `PATH`; recreated automatically if the image Python minor version changes) |
| Global npm packages | `./workspace/.persist/npm-global` |
| pip / npm caches | `./workspace/.persist/cache/...` |
| Connector pairing token + state | `./opencode-config/overtchat/` |
| OpenCode config, credentials, sessions DB | `./opencode-config/` (`data/` and `state/` subdirs) |

Notes:

- `apt` installs do **not** persist across recreation. For system tools,
  rebuild the image or add them to the Dockerfile.
- Project-local installs (`npm install`, project venvs) already persist with
  the workspace mount, no setup needed.
- The persistent venv is tied to the image Python minor version; the
  entrypoint recreates it when that changes.
- Provider API keys: pass them as environment variables (see the overlay),
  or store them in OpenCode config/auth on the config mount. Never bake
  secrets into the image.

## Debugging

The entrypoint runs any command you pass instead of the connector:

```sh
docker compose -f compose.yml -f compose.sidecar.yml run --rm agent bash
docker compose -f compose.yml -f compose.sidecar.yml run --rm agent opencode --version
docker compose -f compose.yml -f compose.sidecar.yml run --rm agent overtchat-connector pair --server http://<lan-ip>:4718 --pair-code <code> --allow-insecure-http
```

## Updating

The image pins an OvertChat connector release and an OpenCode v2 release by
version **and checksum** (build args `CONNECTOR_VERSION`, `OPENCODE_VERSION`,
`CONNECTOR_SHA256_*`, `OPENCODE_SHA256_*` in the Dockerfile). To update, bump
them, push, and let GitHub Actions publish a new `latest`. The CI build fails
if either binary does not run or OpenCode is not major version 2.

## Layout

- `Dockerfile` - Node 22 + Python 3 base, connector tarball, OpenCode v2 binary
- `entrypoint.sh` - creates the persistent venv/caches, pairs on first run if
  `OVERTCHAT_SERVER_URL` + `OVERTCHAT_PAIR_CODE` are set, then runs the connector
- `compose.sidecar.yml` - overlay providing the `agent` service
- `.github/workflows/docker.yml` - multi-arch GHCR build on push/tag
