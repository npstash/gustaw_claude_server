# gustaw_claude_server

The Claude server: the agent for Claude Code behind the [Agent Broker](https://github.com/npstash/gustaw_agent_broker). It runs one Claude Code process for each open session through the Claude Agent SDK. It gives the agent API of the Agent Broker over HTTP, with no TLS and no authentication. It listens on `127.0.0.1`, port 38444 (`listen.host`, `listen.port`). Only the Agent Broker on the same machine calls it.

For the design, see [sdd/DESIGN.md](sdd/DESIGN.md). The open work is in [sdd/TODO.md](sdd/TODO.md).

## Run

- Update on the host: `update.sh`. It pulls the current branch, builds the image from the committed code and runs `docker compose up -d`. `update.sh --dry-run` prints the steps.
- The container has the restart policy `unless-stopped`. The Agent Broker restarts it by its name `claude_code_server`.
- Tests: `run.sh test`. It runs the tests in a venv. The tests use a fake SDK client, a fake session store and fake secrets. They need the clone of the Agent Broker for the message schema. If it is missing, run `setup.sh` of the workspace.
- Tests with the real Claude Code: `run.sh test -m target` (section "Tests").

## Tests

- CI (GitHub Actions of the repository gustaw_claude_server) runs `run.sh test`. It uses a fake SDK client, a fake session store and fake secrets. mypy strict runs as a test.
- A contract test runs the `agent_api` provider of the Agent Broker against the server.
- The repository of the Agent Broker is private. CI cannot check it out. The tests that need the schema or the provider fail in CI.
- A test that needs an element of the target environment has the pytest mark `target`. `run.sh test` and CI do not run these tests.
- Each such test also has a mark `target_<element>` for each element that it needs. A test can need more than one element.

| Mark | Element | Tests |
| --- | --- | --- |
| `target_claude` | The real Claude Code, with the token of the vault | The tests with the real Claude Code |

- `run.sh test -m target` runs the tests with the mark `target`. `-m target_<element>` selects the tests of one element.
- A test covers only this project and its direct dependencies: the Agent Broker, the Claude Agent SDK and Claude Code.

## Dependencies

`dependencies.txt` gives the folders of maya-agent-kit, the vault `vault-claude_server` and the Agent Broker. The image holds only the schema file of the Agent Broker.

## Configuration

The default values are in `config/config.yaml`. Put the values of the machine into `.local_assets/config/local.yaml` ([DESIGN.md](sdd/DESIGN.md), section 8.3). A change by hand applies after a restart of the container.

The workspace of a session is the folder `server.workspace_root` or a folder directly below it. The default is `/workspaces`. The container mounts the host folder `claude-code` there ([compose.yaml](compose.yaml)). This folder is next to the workspace repository (`../../../../claude-code` from the project folder). `update.sh` makes it before the container starts. If the root is not usable at the start, the server writes an ERROR. Then each `POST /sessions` gives `404` `workspace_not_found`.

The server needs these entries of `vault-claude_server`: `Claude Code voice_code 01` and the entry that `claude.git_credentials` names.

## Files

| File | Contents |
| --- | --- |
| `src/claude_code_server/app.py` | The start of the server and the log forwarding. |
| `src/claude_code_server/api.py` | The agent API and the streams. |
| `src/claude_code_server/session.py`, `process.py` | The Claude Code process of each session, the command flow and the watchdog. |
| `src/claude_code_server/catalogue.py`, `workspace.py` | The sessions, their tags in the session store of Claude Code, and the workspace folders. |
| `src/claude_code_server/hub.py` | The events of each session, the agent stream and the last reply. |
| `src/claude_code_server/status.py` | The short status texts and the approval log lines. |
| `src/claude_code_server/language.py` | The language of each reply. |
| `src/claude_code_server/slash.py` | The parser of the slash commands. |
| `src/claude_code_server/settings.py` | The configuration: the validators and the keys that apply at restart. |
| `src/claude_code_server/git_credential.py` | The git credential helper of the workspaces. |
| `src/claude_code_server/config.py`, `logs.py`, `vault.py`, `messages.py`, `sse.py`, `sysinfo.py` | The configuration file, the logs, the secrets, the message schema, the events and the version. |
| `src/claude_code_server/dependencies.py` | The lookup of the shareable submodules: an unchanged copy of the reference code of maya-agent-kit. |
| `Dockerfile`, `compose.yaml`, `update.sh` | The image, the container and the update on the host. |
| `.local_assets/logs/server.log` | The log file. |
| `.local_assets/home/` | The home folder of Claude Code in the container (`HOME`). It holds the session store. |

Decisions: [ADL.md](sdd/ADL.md).
