# Design — Claude server

The full view of the architecture of the Claude server. This is the source of truth for the intended architecture. For the reasons, see the ADRs of voice_code and the [ADL](ADL.md). The structure follows the C4 model, levels 1 to 3.

Diagrams are Mermaid `flowchart` with C4 conventions. Values are uppercase names. Their defaults are in [Default values](#12-default-values), or in the design of the project that defines them.

The Claude server is an agent behind the Agent Broker. The [DESIGN of the Agent Broker][broker] defines the agent API and the message schema. The server came from voice_code ([ADR-20261115-service_split][adr], step 3).

[broker]: https://github.com/npstash/gustaw_agent_broker/blob/main/sdd/DESIGN.md
[adr]: https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261115-service_split.md

## 1. Overview

The Claude server runs Claude Code for the clients of the Agent Broker. It holds several sessions. Each session has its own workspace folder and, while it is open, its own Claude Code process. Only the Agent Broker calls the server. A client, e.g. the voice client of voice_code, sees the server only as the agent `claude` of the broker.

## 2. Architectural drivers

- Functional requirements: section 6.1. This project has no SRS.
- Quality attributes. The IDs come from the QAS of voice_code. Code and tests use them.
  - QAS-003 Push of agent events: The Claude server sends the status or the reply on each stream of the session, without a request of the Agent Broker. Measure: Time from the SDK event to the send on the stream ≤ EVENT_PUSH_MAX (0.5 s). Test: **MISSING:** a test that measures the time. `test_voice_command_gives_status_and_reply` checks only the events.
  - QAS-004 Command sent again: The Claude server runs the command one time in the session. It answers the second request with the status `duplicate`. Measure: Number of runs of the command = 1. Test: `test_duplicate_and_busy`
  - QAS-005 Claude Code ends: The server resumes the session after each value of CLAUDE_RESTART_BACKOFF (1, 5, 30 s) in turn. After more than CLAUDE_MAX_RESTARTS (3) failures in CLAUDE_RESTART_WINDOW (10 min), it stops the retries, logs an ERROR and sends a notice. The limit counts the failures of each session separately. Measure: First resume after the first value of CLAUDE_RESTART_BACKOFF (1, 5, 30 s). No retry after the limit.. Test: `test_crash_resumes_session_and_fails_open_command`, `test_repeated_crashes_stop_the_retries`, `test_failed_resume_starts_new_session_and_sends_the_command_again`
  - QAS-006 Silent command: The server sends a notice of kind `command_dropped`, logs an ERROR and ends the process of that session. The other sessions continue. The server resumes the session as REQ-148 says. The dropped command is not sent again. Measure: End of the process at SILENCE_RESTART (3600 s) after the last event. The dropped command runs 0 more times.. Test: `test_silence_check_drops_command_and_restarts`
  - QAS-007 Stream lost: At each new stream, the Claude server sends the state of the session. Then it sends the last reply one time, if it is not older than REPLY_REPLAY (600 s) and no stream got it. The [DESIGN of the Agent Broker](https://github.com/npstash/gustaw_agent_broker/blob/main/sdd/DESIGN.md), section 12, defines REPLY_REPLAY. Measure: A reply not older than REPLY_REPLAY (600 s) goes out 1 time.. Test: `test_last_reply_replay`, `test_reply_too_old_is_not_replayed`
  - QAS-011 Secrets: The system gets the secret only from the vault. It does not write the secret to the repository, to a log or to a stream. Measure: Secret values in the repository, the logs and the streams = 0. Test: `test_git_credential_helper`. **MISSING:** a test that checks the log lines for secret values.
  - QAS-012 New client: The new client uses the Agent Broker with its client library and its message schema. The Claude server does not change. Measure: Changes in the Claude server = 0. Test: Review. The command-line mode of voice_code is a second client that needed no change of the server.
  - QAS-013 Tests without secrets: The tests run against a fake SDK client, a fake session store and fake secrets. Measure: Tests that need Claude Code or secrets in CI = 0. Test: CI workflow `tests.yml`. The tests with the mark `target` do not run in CI (DESIGN.md, section 9.4).
  - QAS-016 Request from another machine: The request does not reach the Claude server. Measure: Requests from another machine that have an effect = 0. Test: **MISSING:** a test of the listen address.
- Constraints:
  - All components are free. The Claude service is the only remote service for the conversation. GitHub is used for git.
  - The target platform is Ubuntu Server 26.04 LTS, in a Docker container (section 9). Python 3.14 in the image; 3.12 or later for the tests.
  - The server listens on `127.0.0.1` only. Only the Agent Broker calls it.
  - Claude Code runs only through the Claude Agent SDK for Python, never by UI automation.
  - pip installs the Python dependencies. The image adds the system packages (section 9.3). The SDK wheel bundles Claude Code.

## 3. System context (C4 level 1)

System boundary: the Claude server and its Claude Code processes are inside the system. The Agent Broker, the vault, the workspaces and Docker are outside.

```mermaid
flowchart TD
    AB["Agent Broker<br/><i>external system, project gustaw_agent_broker</i>"]
    S["Claude server<br/><i>this system</i>"]
    A["Claude service<br/><i>external system, Anthropic</i>"]
    G["GitHub<br/><i>external system</i>"]
    V[("vault-claude_server<br/><i>vault</i>")]
    W[("Workspaces<br/><i>host folder</i>")]
    DK["Docker engine<br/><i>host</i>"]
    C["Clients of the broker<br/><i>e.g. the voice client of voice_code</i>"]

    C -->|commands, events, HTTPS| AB
    AB -->|agent API, HTTP on 127.0.0.1| S
    AB -->|restarts the container, Docker socket| DK
    S -->|prompts, HTTPS| A
    S -->|reads and changes files, runs git| W
    W -->|git push, HTTPS| G
    S -->|reads secrets| V
    DK -->|starts, restarts| S
```

- **Agent Broker:** Gives one API for several agents to its clients. It calls the server through the agent API. It restarts the container of the server.
- **Claude service:** The model behind Claude Code.
- **GitHub:** The remote of the repositories in the workspaces.
- **Vault:** The secrets: the repository `vault-claude_server` (VAULT). See [maya/tools/auth](https://github.com/npstash/maya-agent-kit/blob/main/tools/auth/README.md).
- **Workspaces:** The host folder that holds the workspace folders of the sessions (section 9.5).
- **Docker engine:** Starts and restarts the container with the restart policy of the Compose file.

## 4. Containers (C4 level 2)

```mermaid
flowchart TD
    AB["Agent Broker<br/><i>external system</i>"]
    subgraph S["Claude server"]
        CS["Claude server<br/><i>Python, aiohttp, Claude Agent SDK</i>"]
        CC["Claude Code<br/><i>native binary, one child process for each open session</i>"]
    end
    A["Claude service"]
    W[("Workspaces")]
    DK["Docker engine<br/><i>Compose, restart policy</i>"]

    AB -->|agent API, HTTP on 127.0.0.1| CS
    CS -->|events, SSE| AB
    CS -->|prompts, events, Agent SDK, stdio| CC
    CC -->|HTTPS| A
    CC -->|files, git| W
    DK -->|starts, restarts| CS
```

| Container | Technology | Responsibility |
| --- | --- | --- |
| Claude server | Python, aiohttp, Claude Agent SDK | Implements the agent API. Holds several Claude sessions. Contains nothing about audio or Discord. |
| Claude Code | Native binary, bundled in the SDK wheel | Runs the agent. The SDK starts one process for each open session, as a child process of the server. |

- The container runs on the target machine with the host network.
- Docker Compose defines the container with the restart policy `unless-stopped` (section 9.2).

## 5. Components (C4 level 3)

The project has no components in separate folders. The modules of the package `claude_code_server` are the components.

```mermaid
flowchart TD
    B["Agent Broker"]
    subgraph CS["Claude server"]
        API["api<br/><i>agent API, SSE</i>"]
        SES["session<br/><i>Claude sessions, processes, commands, watchdog</i>"]
        HUB["hub<br/><i>events of each session, last replies, agent stream</i>"]
        ST["status<br/><i>status texts, approval lines</i>"]
        LANG["language<br/><i>reply language</i>"]
        SL["slash<br/><i>slash command parser</i>"]
        SET["settings<br/><i>configuration</i>"]
        CFG["config"]
        VLT["vault"]
        MSG["messages"]
        SSE["sse"]
    end
    GCH["git_credential<br/><i>helper process</i>"]
    CC["Claude Code<br/><i>one process for each open session</i>"]

    B -->|HTTP| API
    API --> SES
    API --> HUB
    API --> MSG
    API --> SSE
    SES --> HUB
    SES --> ST
    SES --> LANG
    SES --> SL
    SES -->|Agent SDK| CC
    CC -->|git starts it| GCH
    GCH --> VLT
    SET --> CFG
```

| Component | Responsibility |
| --- | --- |
| `api` | The agent API (section 6.1) and the streams. No TLS and no authentication. Checks each message against the schema of the Agent Broker. Sends no heartbeat. |
| `session` | The Claude sessions: create, list, read, delete. One Claude Code process for each open session: start, resume, end after SESSION_CLOSE_GRACE (60 s). Commands, interrupt, slash commands, permissions. One command at a time in each session. The watchdog of each process: resume after a crash, silence restart (QAS-005, QAS-006). The session store of Claude Code holds the sessions, their workspaces and their tags (section 8.1). The server keeps no file of its own. |
| `hub` | Sends the events of a session to each stream of that session. Keeps the last reply of each session for REPLY_REPLAY (600 s) ([DESIGN of the Agent Broker][broker], section 12). Sends the notices and the log events on the agent stream. |
| `status` | Makes the short status texts from tool use and text blocks. Makes the approval log lines. |
| `language` | Detects the language of each reply with `lingua-language-detector` (REQ-002 to REQ-004). |
| `slash` | Finds a slash command in a command text (REQ-132). |
| `settings` | The configuration of the server: validators, keys that apply at restart (section 8.3). |
| `git_credential` | The git credential helper of the workspaces. Git starts it as a separate process. |
| `app` | Starts the server: configuration, logs, the check of the schema of the Agent Broker, vault, API. The log handler of `app` gives the log lines at or above the level of each component to `hub`. It gives a maximum of LOG_EVENT_RATE (20 events/s) log events in each second. Ends with the exit code. |
| `config` | Reads the default values and the local values (YAML) and merges them. Writes changes only to the local file and keeps its comments. Checks the types and the validators. |
| `vault` | Gets secrets from the vault through the vault tool. |
| `logs` | Log lines with time, level, component and message. The log file gets all levels. One level for each component selects the lines that go to the agent stream. Log file rotation. |
| `messages` | Checks each message against `messages.schema.json` of the Agent Broker (section 8.2). Keeps no copy of the schema. |
| `sse` | Encodes the events of the streams. |
| `sysinfo` | Uptime, free memory, and the version for the start line and the status. |
| `dependencies` | Finds maya-agent-kit, the vault and the Agent Broker with `dependencies.txt`. It is an unchanged copy of the reference code of maya-agent-kit (rule submodule-dependencies). |

Session rules of the Claude server:

- The tag of a Claude chat is JSON with these fields: `client` (the client ID or `null`), `session` (the session ID of the agent API), `created_at` (UTC, ISO 8601). The optional fields `model` and `effort` are a string or `null`. `null` means the default of the configuration. A tag in another format counts as no tag. A tag without `model` and `effort` is valid. The server writes its tag over a tag in another format.
- A new session is only in memory until its first command gives a Claude session ID. Then the server writes the tag. A restart before the first command loses the session. The clients get `404`.
- A Claude chat with no valid tag has its Claude session ID as its session ID. Its client is `null`. At its first command through the API, the server writes the tag with this ID and `client: null`.
- After `/clear` or a failed resume, the new Claude chat gets the tag. The server clears the tag of the old chat. It does not delete the old chat. The old chat becomes a session of its own with no tag, as in the rule above.
- The SDK reads a tag only in the last 64 KB of a chat file. The catalogue can fail to find a session ID in a get, a stream, a command or a delete. Then the server reads the whole file of each chat with no tag under WORKSPACE_ROOT (`/workspaces`). It looks for a tag line with this ID. If it finds one, the server binds the session again and writes the tag at the end of the file. `GET /sessions` does not search the whole files.
- The `title` of a session is the custom title of the Claude chat. If the chat has none, it is the summary of the SDK. A session that is only in memory has the `title` `null`.
- `created_at` comes from the tag. For a session that is only in memory, it is the creation time. `last_modified` is the time of the current Claude chat.
- The server does not list a Claude chat with a `cwd` outside WORKSPACE_ROOT (`/workspaces`). Its ID gives `404`.
- A workspace is one folder directly under WORKSPACE_ROOT (`/workspaces`). `x`, `/x` and `./x` mean `<root>/x`. `/` and `.` mean the root. A nested path, a symbolic link and a path outside the root give `400`. `force` makes the one missing folder.
- WORKSPACE_ROOT (`/workspaces`) can be invalid at the start. It is invalid if it is missing, inside the clone of the system, or a submodule. Then the server starts and logs an ERROR, which also goes to the agent stream. Each `POST /sessions` gives `404` `workspace_not_found` with the reason. `GET /status` and the configuration routes work.
- Each session keeps its own model and effort in its tag. A process start uses the values of the tag, else the configuration (CLAUDE_MODEL (`opus`), CLAUDE_EFFORT (`medium`)). `/model` and `/effort` in a session change that session and the default of the configuration. No other session changes.
- The reply language of each session stays in memory for the life of the server. A process start and a failed resume do not reset it. A session gets DEFAULT_LANGUAGE (`en`) at its first process after the start of the server. `/clear` resets the language to DEFAULT_LANGUAGE (`en`).
- The server checks the schema of the Agent Broker before it starts. If the schema is missing, the server logs an ERROR that names `setup.sh` and ends with exit code 1.
- A session with no process has the state `idle`. The state `stopped` occurs only after the watchdog gives up (more than CLAUDE_MAX_RESTARTS (3) failures in CLAUDE_RESTART_WINDOW (10 min)). In `stopped`, only a new command starts the process, with a fresh failure count. A stream gets `stopped` and starts nothing.
- A crash of a process that no stream and no command uses causes no restart and no notice. The session becomes `idle` with no process. The next stream or command resumes it.
- The number of open processes has no limit.
- `POST /sessions/{id}/interrupt` with no running command or no process does nothing. It gives `200` `SessionResult` with the current state and starts no process.
- The agent stream carries `log` events and server `lifecycle` notices only. At shutdown, it gets "Claude server stops.".

## 6. Interfaces

### 6.1 Container interfaces

**Agent API.** The Claude server implements the agent API of the Agent Broker ([DESIGN of the Agent Broker][broker], section 6.2). HTTP on `127.0.0.1`, port SERVER_PORT (38444). No TLS and no authentication. The messages are in `messages.schema.json` of the Agent Broker (its section 8.2). What the Claude server does:

| Operation | Claude server |
| --- | --- |
| `GET /status` | `AgentStatus`: uptime, version, number of open sessions. |
| `POST /sessions` | Creates a Claude session in the workspace folder under WORKSPACE_ROOT (`/workspaces`). The server writes the tag of the Claude session at the first command (section 5). With `force`, creates a folder that does not exist (REQ-149, REQ-150). |
| `GET /sessions` | Lists all Claude sessions of all workspaces. A session with no tag has the client `null` (REQ-150). |
| `GET /sessions/{id}` | The session with its current state. |
| `DELETE /sessions/{id}` | Ends the open process of the session. Removes each Claude chat with the tag of the session from the session store of Claude Code. |
| `GET /sessions/{id}/events` | Session stream. Starts the Claude Code process of the session if none runs (REQ-148). The first event is the `state`. Then the last reply, if it is not older than REPLY_REPLAY (600 s) and no stream got it. |
| `POST /sessions/{id}/commands` | Starts the Claude Code process of the session if none runs. Runs one command at a time in each session: `409` `busy` in a state other than `idle`. `duplicate` for the ID of the last command of the session. |
| `POST /sessions/{id}/interrupt` | Interrupts the command that runs in the session. |
| `GET /events` | Agent stream: `notice` with the kind `lifecycle`, and `log` (REQ-091). |
| `GET /config`, `GET /config/{key}`, `PUT /config/{key}` | The configuration of the server (section 8.3, REQ-106, REQ-107). |

- The Claude server has no operation that restarts it. The Agent Broker restarts its container `claude_code_server` through Docker.
- The Claude server makes the session ID of the agent API itself at the creation of a session. It is not a Claude session ID. The exception is a Claude chat with no valid tag (section 5). The session ID does not change during the life of the session. `/clear` or a failed resume gives a new Claude session ID (REQ-111, REQ-137). The server then writes the tag of the new Claude session (section 5). It clears the tag of the old one.

**Required behaviour.** The server shall do these. The IDs come from the SRS of voice_code. Code and tests use them.

*Languages*

- **REQ-001 Supported languages.**
  - **Basic Flow:** The Claude server shall detect the languages in SUPPORTED_LANGUAGES (`en`, `pl`).
- **REQ-002 Language of a reply.**
  - **Trigger:** A reply is complete.
  - **Basic Flow:** The Claude server shall give the reply the language that it detects in the reply text.
  - **Alternative Flow:** The confidence of the detection is less than LANGUAGE_THRESHOLD (0.70) → the Claude server keeps the current language.
- **REQ-004 Language at session start.**
  - **Trigger:** The first Claude Code process of a session starts after the start of the Claude server, or `/clear` starts a new Claude chat.
  - **Basic Flow:** The Claude server shall set the current language of the session to DEFAULT_LANGUAGE (`en`). The language of a session stays in memory for the life of the server. A later process start and a failed resume do not reset it.

*Lifecycle*

- **REQ-069 Start at boot.**
  - **Trigger:** The machine starts.
  - **Basic Flow:** The system shall start the Claude server, also when no user logs in. The restart policy `unless-stopped` of Docker Compose starts it, unless the owner stopped it.
- **REQ-152 Restart after an end.**
  - **Trigger:** The process of a container ends.
  - **Basic Flow:** The system shall start the container again with the same image, through the restart policy `unless-stopped` of Docker Compose.
- **REQ-074 Manual update.**
  - **Basic Flow:** The system shall apply new code only when the owner runs `update.sh` on the host. `update.sh` pulls the repository, builds the image and runs `docker compose up -d`. A restart of the container does not update the code. A push to the branch does not restart the container.
  - **Alternative Flow:** A configuration file or a secret changes → the change applies at the next start of the container.
- **REQ-076 Dependency versions.**
  - **Basic Flow:** The system shall not change a dependency version automatically. The owner changes a pin by hand.

*Logs*

- **REQ-082 Log line.**
  - **Basic Flow:** The system shall write each log line with the time, the level, the component and the message.
- **REQ-083 Level of each component.**
  - **Basic Flow:** The Claude server shall have one log level for each component. The default is SERVER_LOG_LEVEL (ERROR). The server shall write all lines, at all levels, to its log file. The level of a component selects only the lines that go to the agent stream.
- **REQ-086 Unexpected error.**
  - **Trigger:** An unexpected error occurs.
  - **Basic Flow:** The container shall write the error with its traceback to its log file before it stops.
- **REQ-090 Server log.**
  - **Basic Flow:** The Claude server shall write all its lines to its log file. At start, it shall write its version: the commit ID, the commit date and the commit subject, with a maximum of COMMIT_SUBJECT_MAX (80 characters).
- **REQ-091 Server log lines on the agent stream.**
  - **Basic Flow:** The Claude server shall send each line at or above the level of its component as a log event on its agent stream. It shall send a maximum of LOG_EVENT_RATE (20 events/s) log events in each second.
  - **Alternative Flow:** The rate limit drops lines → the next event that goes out gives the number of dropped lines.
- **REQ-092 Log file size.**
  - **Basic Flow:** The system shall start a new log file at LOG_FILE_SIZE (5 MB) and keep LOG_FILE_COUNT (5 files) old files.
- **REQ-093 Health line.**
  - **Basic Flow:** The Claude server shall write a health line at DEBUG every HEARTBEAT (60 s). The line shows the number of open processes and the state of each, and the free memory.
- **REQ-094 Approvals and slash commands.**
  - **Basic Flow:** The Claude server shall log at INFO each approved action and each slash command.

*Configuration*

- **REQ-101 Default and local values.**
  - **Basic Flow:** The Claude server shall have two configuration files: the default values, which come with the code, and the local values of the machine. A local value replaces the default value of the same key. The owner can edit the local file by hand.
- **REQ-103 Changes go to the local file.**
  - **Trigger:** A menu or the configuration API changes a value.
  - **Basic Flow:** The system shall write the value only into the local file and keep the comments of that file.
- **REQ-105 Local values after an update.**
  - **Trigger:** A container starts with new code.
  - **Basic Flow:** The system shall keep the local values. A key that is new in the default values gets its default value.
  - **Exception Flow:** A local value has a key that the default values do not have → the system logs a WARNING and does not use the value.
- **REQ-104 Secrets.**
  - **Basic Flow:** The Claude server shall keep no secrets in the configuration files. The files give the names of vault entries. The server shall get each secret only from its vault, VAULT, with no fallback.
- **REQ-106 Read the server configuration.**
  - **Trigger:** The Agent Broker asks for the server configuration for a client.
  - **Basic Flow:** The Claude server shall give all values, or one value.
- **REQ-107 Set a server configuration value.**
  - **Trigger:** The Agent Broker sets a server configuration value for a client.
  - **Basic Flow:** The Claude server shall apply the value at once and save it to its configuration file.
  - **Alternative Flow:**
    - The value applies only at restart ([DESIGN.md](DESIGN.md), section 8.3) → the Claude server saves it and answers "applies at restart".
    - The value is `claude.model` or `claude.effort` → the Claude server saves it as the default for new sessions. It does not change the process of an open session.

*Claude sessions*

- **REQ-151 Agent API.**
  - **Basic Flow:** The Claude server shall implement the agent API of the Agent Broker ([DESIGN.md](DESIGN.md), section 6.1). It shall listen only on `127.0.0.1`, port SERVER_PORT (38444), with no TLS and no authentication.
- **REQ-147 Several sessions.**
  - **Basic Flow:** The Claude server shall hold several Claude sessions. It shall run one command at a time in each session. It shall accept a new command for a session only in the state `idle` of that session. Several sessions shall work in parallel.
- **REQ-148 Process of a session.**
  - **Basic Flow:** The Claude server shall run one Claude Code process for each open session. It shall start the process when a stream names the session, or at the first command of the session.
  - **Alternative Flow:** No stream names the session and no command runs for SESSION_CLOSE_GRACE (60 s) → the Claude server ends the process of the session.
- **REQ-149 Workspace of a session.**
  - **Trigger:** A client creates a session with a workspace.
  - **Basic Flow:** The Claude server shall bind the session to the workspace folder under WORKSPACE_ROOT (`/workspaces`) for the whole life of the session. WORKSPACE_ROOT is a host folder that the container mounts. It must not be in the clone of the system, and it must not be a submodule.
  - **Alternative Flow:** The folder does not exist and the request has `force` → the Claude server creates the folder.
  - **Exception Flow:**
    - The folder does not exist and the request has no `force` → the Claude server answers `404` `workspace_not_found`.
    - The path resolves outside WORKSPACE_ROOT (`/workspaces`) → the Claude server answers `400`.
- **REQ-150 Client of a session.**
  - **Basic Flow:** The Claude server shall store these values in the tag of the Claude session: the client ID, the session ID of the agent API, the creation time, the model and the effort. A tag without model and effort is valid. It shall list all Claude sessions of all workspaces. A session with no tag has the client `null`. The Claude server shall keep no file of its own for the sessions.
- **REQ-154 Stable session ID.**
  - **Basic Flow:** The Claude server shall make the session ID of the agent API itself when it creates a session. This ID is not a Claude session ID. The Claude server shall keep it for the whole life of the session. This applies also when `/clear` or a failed resume gives a new Claude session ID (REQ-111, REQ-137).
- **REQ-155 Delete a session.**
  - **Trigger:** A client deletes a session.
  - **Basic Flow:** The Claude server shall end the open process of the session and remove each stored Claude chat with the tag of the session.
- **REQ-111 Resume at the start of a process.**
  - **Trigger:** The Claude Code process of a session starts.
  - **Basic Flow:** The Claude server shall resume the Claude session.
  - **Exception Flow:** The resume fails → the Claude server starts a new Claude session, sends a notice and logs a WARNING. If a command was open, the Claude server sends the command to the new Claude session. The Claude server clears the tag of the old Claude session. The client continues to use the same session ID (REQ-154).
- **REQ-114 Model and effort.**
  - **Basic Flow:** The Claude server shall start the process of a session with the model and the effort of the tag of the session. If the tag has no value, it shall use CLAUDE_MODEL (`opus`) and CLAUDE_EFFORT (`medium`).
- **REQ-115 Mode of a command.**
  - **Basic Flow:** The Claude server shall accept a command with the mode `voice` or `text`. A command without a mode is a `text` command.
  - **Alternative Flow:** A voice command comes → the Claude server puts VOICE_MODE_PREFIX before the text of the command.
- **REQ-117 Clarifying questions.**
  - **Basic Flow:** The Claude server shall make Claude ask clarifying questions in the reply text. The user answers with the next command.
- **REQ-118 No time limit.**
  - **Basic Flow:** The Claude server shall give a command no time limit while Claude sends events.
- **REQ-119 Status.**
  - **Pre-condition:** Claude works.
  - **Trigger:** The status text changes.
  - **Basic Flow:** The Claude server shall send a status. The text names the tool action, or gives the first STATUS_WORDS (6) words of the current text block.
- **REQ-120 Lifecycle notices.**
  - **Trigger:** A Claude session starts, resumes, is new, stops, crashes or is interrupted.
  - **Basic Flow:** The Claude server shall send a notice of kind `lifecycle` on the session stream of that session.
- **REQ-121 Git push.**
  - **Trigger:** Claude uses git in a workspace.
  - **Basic Flow:** The system shall give git the GitHub token from the vault entry CLAUDE_GIT_CREDENTIALS. The log shall show only the entry name.
- **REQ-122 Claude login.**
  - **Basic Flow:** The Claude server shall log in to Claude with the long-lived token from the vault.
- **REQ-123 No token check.**
  - **Basic Flow:** The system shall not check the validity of tokens. A failure shows when a token is used.

*Permissions*

- **REQ-124 Permission mode.**
  - **Basic Flow:** The Claude server shall run Claude in the permission mode PERMISSION_MODE (`auto`).
- **REQ-125 Approve each prompt.**
  - **Trigger:** Claude asks for a permission.
  - **Basic Flow:** The Claude server shall allow the action and log it. A client never sees a permission prompt.

*Command results*

- **REQ-126 Command results.**
  - **Trigger:** A command ends, or a result comes from Claude Code.
  - **Basic Flow:** When a command ends with success, the Claude server shall send a reply with the command ID, the message and the language.
  - **Alternative Flow:**
    - The command is interrupted → the Claude server sends a notice of kind `lifecycle`.
    - A result comes and no command is open → the Claude server logs the result and does not send it to the clients.
  - **Exception Flow:**
    - The command ends with an error result → the Claude server sends a notice of kind `command_failed` with the error text. It does not wait and does not retry. Examples: usage limit, spend limit, login expired, low credit, context too long.
    - Claude reports an authentication failure → the Claude server sends a `command_failed` notice with the text "Claude login expired".
    - Claude Code ends while a command is open → the Claude server sends a `command_failed` notice for the command.

*Slash commands*

- **REQ-132 Slash commands.**
  - **Trigger:** A command text starts with `/name args` or `/claude name args`.
  - **Basic Flow:**
    1. The Claude server shall treat the text as a slash command and remove the prefix `/claude`.
    2. The Claude server shall send the slash command to Claude Code without VOICE_MODE_PREFIX, in each mode.
    3. When the slash command ends, the Claude server shall reply with the output of the command in English, or "Done." if there is no output.
  - **Alternative Flow:** The Claude server has no list of the slash command names of the session → it sends each slash command.
  - **Exception Flow:** The session does not know the name of the slash command → the Claude server does not send it and replies "Unknown command /name".
- **REQ-136 Keep the model and the effort.**
  - **Trigger:** Claude Code confirms a change by `/model` or `/effort`.
  - **Basic Flow:** The Claude server shall save the value in the tag of that session and as CLAUDE_MODEL (`opus`) or CLAUDE_EFFORT (`medium`). No other session changes.
- **REQ-137 New session after /clear.**
  - **Trigger:** `/clear` starts a new Claude session.
  - **Basic Flow:** The Claude server shall write the tag of the session into the new Claude session (REQ-150). It shall clear the tag of the old Claude session. It shall not delete the old Claude session. The session ID of the agent API does not change (REQ-154).

**Command line.** `run.sh test` runs the tests in a venv. CI uses it.

**Update.** `update.sh` on the host pulls the repository, builds the image and runs `docker compose up -d` (section 7.4).

**Claude Code: Claude Agent SDK.** The `session` component uses one `ClaudeSDKClient` for each open session: connect with the options (working directory of the session, resume, model, effort, permission mode, `can_use_tool`, `disallowed_tools` `AskUserQuestion`, environment with the Claude token, partial messages), send a prompt, receive the messages, interrupt, read the slash commands with `get_server_info`. The model and the effort come from the tag of the session, else from the configuration. Claude Code keeps its sessions in its home folder, in the state folder of the server: a resume works after a new image.

**git_credential: git credential protocol.** Git starts the helper with `get`, `store` or `erase`. For `get`, the helper writes the GitHub token from the vault entry CLAUDE_GIT_CREDENTIALS.

### 6.2 Component interfaces

| Component | Interface | Used by |
| --- | --- | --- |
| `api` | aiohttp application with the routes of the agent API | `app` |
| `session` | Create, list, read and delete a session; open and close the process of a session; run a command, interrupt, silence check, heartbeat; state of each session | `api`, `app` |
| `hub` | Subscribe to a session or to the agent stream, publish, state, status, reply, notice, log; last reply of each session | `api`, `session` |
| `status` | Status text of a tool, a retry or a stream event; approval line | `session` |
| `language` | Update the reply language from a text; reset to the default | `session` |
| `slash` | Parse a slash command; names from the SDK command list | `session` |
| `settings` | Load the default and local configuration; keys that apply at restart | `app`, `git_credential` |
| `git_credential` | Command-line entry point for git | git |
| `config` | Configuration file: get, set, items, save; validators | `settings`, `api` |
| `vault` | Secrets: open, get | `app`, `git_credential` |
| `logs` | Logger of a component; set levels; setup; handlers | all |
| `messages` | Validate a message or an event against the schema of the Agent Broker | `api`, `hub`, `app` |
| `sse` | Encode an event | `api` |
| `sysinfo` | Uptime, version, free memory | `app` |
| `dependencies` | Find a shareable submodule | `vault`, `messages`, `workspace`, `update.sh` |

## 7. Key flows

### 7.1 Reconnect and reply replay

```mermaid
sequenceDiagram
    participant AB as Agent Broker
    participant CS as Claude server
    AB-xCS: session stream breaks
    AB->>CS: GET /sessions/{id}/events
    CS-->>AB: state
    opt last reply not older than REPLY_REPLAY and no stream got it
        CS-->>AB: reply
    end
```

- REPLY_REPLAY (600 s) is defined in the [DESIGN of the Agent Broker][broker], section 12. The broker and its clients connect again by their own rules.

### 7.2 Crash of Claude Code

```mermaid
sequenceDiagram
    participant CS as Claude server
    participant CC as Claude Code (process of session s)
    participant AB as Agent Broker
    CC-xCS: process ends
    opt command open in s
        CS-->>AB: session stream of s: notice command_failed
    end
    loop each value of CLAUDE_RESTART_BACKOFF, up to CLAUDE_MAX_RESTARTS in CLAUDE_RESTART_WINDOW
        CS->>CC: start with resume (session ID of s)
    end
    alt resumed
        CS-->>AB: session stream of s: notice lifecycle
    else limit reached
        CS->>CS: log ERROR
        CS-->>AB: session stream of s: notice lifecycle (stopped)
    end
```

- The end of a process after SESSION_CLOSE_GRACE (60 s) is not a crash.
- CLAUDE_MAX_RESTARTS (3) counts the failures of each session separately.
- These steps apply to a process that a stream or a command uses. For the other cases and for the state `stopped`, see the session rules in section 5.

### 7.3 Silence restart

```mermaid
sequenceDiagram
    participant CC as Claude Code (process of session s)
    participant CS as Claude server
    participant AB as Agent Broker
    Note over CC,CS: command open in s, no SDK event for SILENCE_RESTART
    CS-->>AB: session stream of s: notice command_dropped
    CS->>CS: log ERROR
    CS->>CC: end the process of s
    CS->>CC: start with resume (session ID of s), as REQ-148 says
```

- The silence restart ends only the process of that session. The other sessions and the server continue.

### 7.4 Update of the code

```mermaid
flowchart TD
    A["Owner runs update.sh on the host"] --> B["Pull the repository"]
    B --> C["Build the image<br/>docker compose build"]
    C --> D["Start the container<br/>docker compose up -d"]
    E["The container ends"] --> F["Docker starts it again<br/>restart policy unless-stopped, same image"]
```

- Only `update.sh` changes the code of the container. A restart of the container does not update the code.

### 7.5 Configuration change

```mermaid
sequenceDiagram
    participant AB as Agent Broker
    participant CS as Claude server
    AB->>CS: GET /config
    CS-->>AB: ConfigValues
    AB->>CS: PUT /config/{key}
    CS->>CS: apply and save
    CS-->>AB: ConfigSetResult (now or at_restart)
```

- A client of the broker, e.g. the server configuration menu of voice_code, starts these requests through the broker.

## 8. Data model

### 8.1 State of the Claude server

| Item | Where | Content |
| --- | --- | --- |
| Sessions | home folder of Claude Code (`.local_assets/home/`) | Each Claude session with its workspace folder and its tag (the client ID, the session ID of the agent API, the creation time, the model and the effort) |
| Open session | memory, one for each open session | The `ClaudeSDKClient` and its process, the state (`idle`, `working`, `stopped`), the slash command names, the open streams |
| Reply language | memory, one for each session | The current language. It stays for the life of the server. Only `/clear` resets it |
| Last command ID | memory, one for each session | Detects a duplicate command |
| Last reply | memory, one for each session | The reply, the time when it was ready, the flag "sent" |

The server keeps no status or notice events. It keeps no file of its own.

### 8.2 Message schemas

The Agent Broker owns the message schema: `messages.schema.json` ([DESIGN of the Agent Broker][broker], section 8.2). This project keeps no copy. The server reads the file from the folder of the Agent Broker that `dependencies.txt` gives. A message that does not agree with its schema is an error.

Notice kinds that the Claude server sends:

| Kind | Meaning |
| --- | --- |
| `lifecycle` | The Claude session started, was resumed, is new, stopped, crashed, or was interrupted. |
| `command_failed` | A command ended with an error result. `text` holds the error text of Claude Code. |
| `command_dropped` | The silence check ends the process of the session. The open command is dropped. |

How the server sees the end of a command:

| Condition | What Claude Code reports | Server action |
| --- | --- | --- |
| Normal end | `ResultMessage`, subtype `success` | `reply` |
| Usage limit or spend limit | Error result, e.g. "You've hit your session limit · resets 3:45pm" | `notice` `command_failed` |
| Authentication failure, low credit, context too long, failed compaction | Error result | `notice` `command_failed` |
| API errors (5xx, 529, timeouts) | Up to 10 retries with back-off, each a `system` event `api_retry`, then an error result | `status` while it retries, then `notice` `command_failed` |
| Connection lost during a response | Up to 3 automatic continuations, then an incomplete result | `reply` or `notice` `command_failed` |
| Interrupt | Result with `terminal_reason` `aborted_streaming` or `aborted_tools` | `notice` `lifecycle` |
| Process ends | `ProcessError` or `ResultError` | Watchdog (7.4) |

### 8.3 Configuration files

The server has two YAML files (REQ-101):

- The default values: [config/config.yaml](../config/config.yaml), committed, in the image. It is the reference of the keys.
- The local values: `.local_assets/config/local.yaml` of the project, on the host. It holds only the keys that differ from the defaults. `PUT /config/{key}` writes only this file (REQ-103). The owner can edit it by hand.

At start, the local values replace the defaults of the same keys. A local key that the defaults do not have gets a WARNING and is not used (REQ-105). A relative path starts at the folder of the project. The files hold no secrets, only the names of vault entries.

| Section | Content |
| --- | --- |
| `listen` | SERVER_PORT (38444) on `listen.host` (`127.0.0.1`) |
| `server` | REPLY_REPLAY (600 s), WORKSPACE_ROOT (`/workspaces`), SESSION_CLOSE_GRACE (60 s) |
| `claude` | CLAUDE_GIT_CREDENTIALS, PERMISSION_MODE (`auto`), CLAUDE_MODEL (`opus`), CLAUDE_EFFORT (`medium`), VOICE_MODE_PREFIX, SILENCE_RESTART (3600 s) |
| `language` | SUPPORTED_LANGUAGES (`en`, `pl`), DEFAULT_LANGUAGE (`en`), LANGUAGE_THRESHOLD (0.70) |
| `watchdog` | HEARTBEAT (60 s), CLAUDE_RESTART_BACKOFF (1, 5, 30 s), CLAUDE_MAX_RESTARTS (3) |
| `logging` | SERVER_LOG_LEVEL (ERROR) of each component. It selects the lines that go to the agent stream. |
| `credentials` | VAULT and the vault entry of each secret |

When a change applies:

- A change by hand applies after a restart of the container.
- A change from `PUT /config/{key}` applies at once, except for `listen.*`, `credentials.*`, `claude.permission_mode` and `server.workspace_root`. The process keeps the start values of these keys until it restarts.
- A change of `claude.model` or `claude.effort` by `PUT /config/{key}` changes only the default for new sessions. It does not change the process of an open session. A session with `null` in its tag uses the new default at its next process start. `/model` and `/effort` in a session change that session (its tag) and the default.
- `claude.git_credentials` applies at the next git operation: the helper reads the configuration file each time. It gets the vault home from the start of the server.
- `language.default` applies to a session at its first process after the start of the server, and at `/clear` (REQ-004).
- EXTRA_APT_PACKAGES comes from the file `.env` in the project folder (not committed). Docker Compose reads it.

### 8.4 Vault entries

The vault is the repository `vault-claude_server` (VAULT). It holds only the secrets of the server.

| Entry | Secrets | Used by |
| --- | --- | --- |
| `Claude Code voice_code 01` | `token` (from `claude setup-token`) | `session`: the login of Claude Code |
| `GitHub npstash/all 01` (CLAUDE_GIT_CREDENTIALS) | `token`, `username` | `git_credential` |

- The clone on the host enrols one time: `enrol`, then `approve-enrol` in a trusted clone. In the container, the key file is plain, because a container has no OS keyring. Only the account of the container (UID 1000) can read it.
- The Compose file mounts the vault folder of the host into the container, with write access: the vault tool writes its access log there.
- The container needs no GitHub credential for the code: `update.sh` pulls on the host.

### 8.5 Local files

All local files are in the gitignored `.local_assets/` of the project. This folder is the state folder: the Compose file mounts it into the container. It stays when the image or the container changes.

| File | Content |
| --- | --- |
| `config/local.yaml` | The local configuration values (section 8.3) |
| `logs/` | Log files with all levels (LOG_FILE_SIZE (5 MB), LOG_FILE_COUNT (5 files)) |
| `home/` | The home folder of Claude Code in the container: its sessions and settings |
| `build/` | The build context of the last image (section 9.5) |

## 9. Deployment

### 9.1 Target machine

The target machine is nuc15. The [DESIGN of voice_code](https://github.com/npstash/voice_code/blob/main/sdd/DESIGN.md), section 9.1, describes it. The Agent Broker, the voice client and the other services run there in their own containers.

### 9.2 Processes and network

- Docker Compose defines the container `claude_code_server` with the restart policy `unless-stopped`. Docker starts it again after an end and at boot, unless the owner stopped it.
- The image holds the code. `update.sh` on the host pulls, builds and runs `docker compose up -d` (section 7.4).
- The Agent Broker restarts the container by its name `claude_code_server`.
- The container uses the network of the host. The server listens on `127.0.0.1`, port SERVER_PORT (38444), with no TLS and no authentication. Each process on the machine can call it (QAS-016).
- The container runs as the user of the clone on the host (`update.sh` gives the UID and the GID).

### 9.3 Dependencies

| Dependency | Use |
| --- | --- |
| `claude-agent-sdk` 0.2.159 | Claude Code. The Linux wheel bundles Claude Code. |
| `lingua-language-detector` | Language of replies |
| `aiohttp` | HTTP server, SSE |
| `ruamel.yaml` | Configuration |
| `jsonschema` | Check of the messages |
| `cryptography`, `keyring` | The vault tool |
| `messages.schema.json` of the Agent Broker | The message schema. From the folder of the Agent Broker that `dependencies.txt` gives. |
| `pytest`, `mypy` | Tests |
| Ubuntu packages | `python3`, `python3-venv`, `ca-certificates`, `git`, and the tools of Claude Code: `nodejs`, `npm`, `build-essential`, `curl`, `ripgrep`, `jq`, and the packages in EXTRA_APT_PACKAGES |
| Docker Engine, Compose, buildx | Host: image and container |

- The project finds maya-agent-kit, the vault and the Agent Broker through `dependencies.txt` (rule submodule-dependencies of maya-agent-kit).
- The Agent Broker is a direct dependency: the server implements its agent API. The server does not call the broker.

### 9.4 Tests

- CI (GitHub Actions of the repository gustaw_claude_server) runs `run.sh test`. It uses a fake SDK client, a fake session store and fake secrets (QAS-013). mypy strict runs as a test.
- A contract test runs the `agent_api` provider of the Agent Broker against the server.
- The repository of the Agent Broker is private. CI cannot check it out. The tests that need the schema or the provider fail in CI.
- A test that needs an element of the target environment has the pytest mark `target`. `run.sh test` and CI do not run these tests.
- Each such test also has a mark `target_<element>` for each element that it needs. A test can need more than one element.

| Mark | Element | Tests |
| --- | --- | --- |
| `target_claude` | The real Claude Code, with the token of the vault | The tests with the real Claude Code |

- `run.sh test -m target` runs the tests with the mark `target`. `-m target_<element>` selects the tests of one element.
- A test covers only this project and its direct dependencies: the Agent Broker, the Claude Agent SDK and Claude Code.

### 9.5 Images

- `update.sh` builds the image from the clone of the host (`docker compose build`). The build context is `.local_assets/build/` of the project. It holds `git archive` of the current commit of the project and of `maya/tools/auth`. It also holds the schema file of the Agent Broker. Thus the image holds only committed code.
- The image has the layout of the workspace: `/workspace/projects/gustaw/gustaw_claude_server/`, `/workspace/maya/tools/auth/`, `/workspace/projects/gustaw/gustaw_agent_broker/` (only the schema), `/workspace/vaults/vault-claude_server/` (mounted). The server finds them with `dependencies.txt`, in the clone and in the image.
- The session workspaces are mounted at WORKSPACE_ROOT (`/workspaces`), beside the image layout under `/workspace`.
- Base image: `ubuntu:26.04`. Python 3.14 of Ubuntu; a venv with the pinned requirements.
- The Compose file is `compose.yaml` in the project folder. It names the image, the container, the restart policy, the mounts and the network.

| Mount (host → container) | Use |
| --- | --- |
| `.local_assets/` → the same path in `/workspace` | State folder |
| The folder of VAULT on the host → `/workspace/vaults/vault-claude_server` | Vault |
| `../../../../claude-code` → WORKSPACE_ROOT (`/workspaces`) | Workspaces |

- The host path of the workspaces is a fixed path, relative to the project folder: the folder `claude-code` next to the folder of the workspace repository. The vault has no fixed path: `update.sh` finds it with `dependencies.txt` and gives it to Compose.

## 10. Architecture decisions

The ADRs are in voice_code, where the server was before the move. The decisions are in the [ADL](ADL.md).

- [ADR-20261003-server_client_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261003-server_client_split.md): Split Voice Code into a Claude server and a voice client.
- [ADR-20261115-service_split][adr]: Use an agent broker and an audio service; move the Claude server to its own project.

## 11. Open issues

The open issues are in [TODO.md](TODO.md).

## 12. Default values

| Name | Default | Unit | Configuration key | Meaning |
| --- | --- | --- | --- | --- |
| SERVER_PORT | 38444 | — | `listen.port` | Port of the agent API on `127.0.0.1` |
| WORKSPACE_ROOT | `/workspaces` | — | `server.workspace_root` | Root of the session workspaces |
| SESSION_CLOSE_GRACE | 60 | s | `server.session_close_grace_s` | Time before the process of an unused session ends |
| SUPPORTED_LANGUAGES | `en`, `pl` | — | `language.supported` | Languages of the reply language detection |
| DEFAULT_LANGUAGE | `en` | — | `language.default` | Language at the first process of a session and after `/clear` |
| LANGUAGE_THRESHOLD | 0.70 | — | `language.threshold` | Minimum confidence of the reply language detection |
| SERVER_LOG_LEVEL | ERROR | — | `logging.levels.[component]` | Default log level of each server component |
| LOG_EVENT_RATE | 20 | events/s | — | Maximum log events that the server sends in each second |
| COMMIT_SUBJECT_MAX | 80 | characters | — | Maximum length of the commit subject in the start line |
| LOG_FILE_SIZE | 5 | MB | — | Size of a log file before a new file starts |
| LOG_FILE_COUNT | 5 | files | — | Old log files kept |
| HEARTBEAT | 60 | s | `watchdog.heartbeat_s` | Interval of the health line |
| VAULT | `vault-claude_server` | — | `credentials.vault` | The name of the vault of the project. `dependencies.txt` gives its folder (rule submodule-dependencies of maya-agent-kit) |
| CLAUDE_MODEL | `opus` | — | `claude.model` | Model of a session with no model in its tag |
| CLAUDE_EFFORT | `medium` | — | `claude.effort` | Effort of a session with no effort in its tag |
| VOICE_MODE_PREFIX | `[Voice mode] This command was spoken and transcribed by speech recognition. It can contain recognition errors. The reply will be spoken.` | — | `claude.voice_mode_prefix` | Line before the text of a voice command |
| STATUS_WORDS | 6 | words | — | Words of a text block in a status |
| CLAUDE_GIT_CREDENTIALS | — | vault entry | `claude.git_credentials` | Vault entry of the GitHub token |
| PERMISSION_MODE | `auto` | — | `claude.permission_mode` | Permission mode of Claude Code |
| EVENT_PUSH_MAX | 0.5 | s | — | Maximum time from an SDK event to the receipt by the client |
| CLAUDE_RESTART_BACKOFF | 1, 5, 30 | s | `watchdog.claude_restart_backoff_s` | Waits before the resumes after a crash |
| CLAUDE_MAX_RESTARTS | 3 | — | `watchdog.claude_max_restarts` | Maximum failures of one session in CLAUDE_RESTART_WINDOW |
| CLAUDE_RESTART_WINDOW | 10 | min | — | Time window of CLAUDE_MAX_RESTARTS |
| SILENCE_RESTART | 3600 | s | `claude.silence_restart_s` | Time without SDK events that ends the process of a session |
