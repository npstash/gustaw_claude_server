# gustaw_claude_server

The Claude server: the agent for Claude Code behind the [Agent Broker](https://github.com/npstash/gustaw_agent_broker). It runs one Claude Code process for each open session through the Claude Agent SDK. It gives the agent API of the Agent Broker over HTTP, with no TLS and no authentication. It listens on `127.0.0.1`, port 38444 (`listen.host`, `listen.port`). Only the Agent Broker on the same machine calls it.

For the design, see [sdd/DESIGN.md](sdd/DESIGN.md). The open work is in the [GitHub issues](https://github.com/npstash/gustaw_claude_server/issues).

## Run

- Deploy on a host: `update.sh`. It pulls the current branch, builds the image from the committed code, runs `prepare.sh` and runs `docker compose up -d` in `${HOME}/containers/gustaw_claude_server/`.
  `--dry-run` prints the steps. `--no-up` stops before `docker compose up -d`. `--override FILE` adds the mounts of the host, e.g. the socket of vaultkeeper.
- `prepare.sh` makes the host folders, copies `compose.yaml` into the deploy folder and writes `.env` beside it. Run it as the user that deploys, not as root.
  - Service user: `SERVICE_USER` of `config/service.env` in the folder of the override file. The container then runs as the service user, and the host folders are the XDG folders of the service user. `prepare.sh` makes them with `sudo -u`. The deploy folder stays in the home of the user that deploys.
  - Grants files: `prepare.sh` copies `hostops-grants.yaml` and `vaultkeeper-grants.yaml` of the project, and each `.override.yaml` of the folder of the override file, into the deploy folder. It replaces each `${NAME}` with its value in `.env`. The project has no grants file of its own: the vault entries are host values.
- The container has a read-only rootfs and `no-new-privileges`. `HOME` and `/tmp` are tmpfs.
- The container has the restart policy `unless-stopped`. The Agent Broker restarts it by its name `gustaw_claude_server`.
- Tests: `run.sh test`. It runs the tests in a venv. The tests use a fake SDK client, a fake session store and fake secrets. They need the clone of the Agent Broker for the message schema. If it is missing, run `setup.sh` of the workspace.

## Tests

- CI (GitHub Actions of the repository gustaw_claude_server) runs `run.sh test`. It uses a fake SDK client, a fake session store and fake secrets. mypy strict runs as a test.
- The tests cover only this project. A test of a dependency is an integration test. This project has no SRS, so it has no integration tests. The tests check each message against the schema of the Agent Broker. `tests/test_agent_contract.py` runs the contract suite of the agent API from the client library of the Agent Broker against this server: the suite is part of the API and tests only this server.
- The repository of the Agent Broker is private. CI cannot check it out. The tests that need the schema fail in CI.
- A test that needs an element of the target environment has the pytest mark `target`. This project has no such test now.

## Dependencies

`dependencies.txt` gives the folders of maya-agent-kit, the vault `vault-gustaw_claude_server` and the Agent Broker. The image holds only the schema file of the Agent Broker. The vault is optional.

## Configuration

The default values are in `config/config.yaml`. Put the values of the machine into `local.yaml` of the configuration folder `${XDG_CONFIG_HOME:-$HOME/.config}/gustaw_claude_server/` ([DESIGN.md](sdd/DESIGN.md), sections 8.3 and 9.4). A change by hand applies after a restart of the container.

The workspace of a session is the folder `server.workspace_root` or a folder directly below it. The default is `~/workspaces`. The container mounts a host folder there ([compose.yaml](compose.yaml)). Give the absolute folder as `GUSTAW_CLAUDE_SERVER_WORKSPACES` in `config.env` of `${XDG_CONFIG_HOME:-$HOME/.config}/gustaw_claude_server/`. The default is `${XDG_DATA_HOME:-$HOME/.local/share}/gustaw_claude_server/workspaces/`. `prepare.sh` makes it before the container starts. If the root is not usable at the start, the server writes an ERROR. Then each `POST /sessions` gives `404` `workspace_not_found`.

## Secrets

Without a vault, give the secret in `gustaw_claude_server.env` of the configuration folder, mode 600:

```
GUSTAW_CLAUDE_SERVER_CLAUDE_CODE_TOKEN=<token of claude setup-token>
```

With a vault, set `credentials.vault` in `local.yaml`, e.g. `vault-gustaw_claude_server`. Give the vault entry of the secret in
`local.yaml` too. The project names no vault entry:

```yaml
credentials:
  vault: vault-gustaw_claude_server
  vaultkeeper: /run/gustaw/vaultkeeper.sock
  secrets:
    claude_code_token: {entry: "<vault entry of the Claude token>"}
```

- With `credentials.vaultkeeper`, the server gets each secret from the daemon vaultkeeper
  of the host. Mount `/run/gustaw` read-only with `update.sh --override FILE`. Grant each vault entry in
  `vaultkeeper-grants.override.yaml` beside the override file. The container has no vault and no vault tool.
- Without `credentials.vaultkeeper`, mount the vault and the vault tool with `update.sh --override FILE`.
- Git in a workspace gets no credentials from the server.
- Each Bash command, hook and stdio MCP server of Claude Code starts through `shell_prefix.sh` without `CLAUDE_CODE_OAUTH_TOKEN`. A tool can still read the token in `/proc` of the Claude Code process.

See [DESIGN.md](sdd/DESIGN.md), section 8.4.

## Files

| File | Contents |
| --- | --- |
| `src/gustaw_claude_server/app.py` | The start of the server and the log forwarding. |
| `src/gustaw_claude_server/api.py` | The agent API and the streams. |
| `src/gustaw_claude_server/session.py`, `process.py` | The Claude Code process of each session, the command flow and the watchdog. |
| `src/gustaw_claude_server/catalogue.py`, `workspace.py` | The sessions, their tags in the session store of Claude Code, and the workspace folders. |
| `src/gustaw_claude_server/hub.py` | The events of each session, the agent stream and the last reply. |
| `src/gustaw_claude_server/status.py` | The short status texts and the approval log lines. |
| `src/gustaw_claude_server/slash.py` | The parser of the slash commands. |
| `src/gustaw_claude_server/shell_prefix.sh` | The shell prefix of Claude Code: it runs a tool command without the Claude token. |
| `src/gustaw_claude_server/settings.py` | The configuration: the validators and the keys that apply at restart. |
| `src/gustaw_claude_server/config.py`, `logs.py`, `secrets_proxy.py`, `messages.py`, `sse.py`, `sysinfo.py` | The configuration file, the logs, the secrets, the message schema, the events and the version. |
| `src/gustaw_claude_server/dependencies.py`, `secrets_proxy.py` | The lookup of the shareable submodules and the source of the secrets: unchanged copies of the reference code of maya-agent-kit. |
| `Dockerfile`, `compose.yaml`, `prepare.sh`, `update.sh` | The image, the container, the deploy folder and the update on the host. |
| `${XDG_STATE_HOME:-$HOME/.local/state}/gustaw_claude_server/logs/server.log` | The log file. |
| `${XDG_DATA_HOME:-$HOME/.local/share}/gustaw_claude_server/claude/`, `claude.json` | The session store and the settings of Claude Code. The container mounts them at `~/.claude/` and `~/.claude.json`. |

Decisions: [ADL.md](sdd/ADL.md).
