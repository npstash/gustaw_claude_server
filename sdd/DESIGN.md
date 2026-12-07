# Design — Claude server

The full view of the architecture of the Claude server. This is the source of truth for the intended architecture. For the reasons, see the ADRs of voice_code and the [ADL](ADL.md). The structure follows the C4 model, levels 1 to 3.

Diagrams are Mermaid `flowchart` with C4 conventions. Values are uppercase names. Their defaults are in [Default values](#12-default-values), or in the design of the project that defines them.

The Claude server is an agent behind the Agent Broker. The [DESIGN of the Agent Broker][broker] defines the agent API and the message schema. The server came from voice_code ([ADR-20261115-service_split][adr], step 3).

[broker]: https://github.com/npstash/gustaw_agent_broker/blob/main/sdd/DESIGN.md
[adr]: https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261115-service_split.md

## 1. Overview

The Claude server runs Claude Code for the clients of the Agent Broker. It holds several sessions. Each session has its own workspace folder and, while it is open, its own Claude Code process. Only the Agent Broker calls the server. A client, e.g. the voice client of voice_code, sees the server only as the agent `claude` of the broker.

## 2. Architectural drivers

- Functional requirements: none. This project has no SRS.
- Quality attributes: none defined. This project has no QAS.
- Constraints:
  - All components are free. The Claude service is the only remote service for the conversation. GitHub is used for git.
  - The target platform is Ubuntu Server 26.04 LTS, in a Docker container (section 9). Python 3.14 in the image; 3.12 or later for the tests.
  - The server listens on `127.0.0.1` only. Only the Agent Broker calls it.
  - Claude Code runs only through the Claude Agent SDK for Python, never by UI automation.
  - pip installs the Python dependencies. The image adds the system packages (section 9.3). The SDK wheel bundles Claude Code.

## 3. System context (C4 level 1)

System boundary: the Claude server and its Claude Code processes are inside the system. The Agent Broker, vaultkeeper, the vault, the workspaces and Docker are outside.

```mermaid
flowchart TD
    AB["Agent Broker<br/><i>external system, project gustaw_agent_broker</i>"]
    S["Claude server<br/><i>this system</i>"]
    A["Claude service<br/><i>external system, Anthropic</i>"]
    G["GitHub<br/><i>external system</i>"]
    V[("vault-gustaw_claude_server<br/><i>vault</i>")]
    VK["vaultkeeper<br/><i>external system, project gustaw_vaultkeeper</i>"]
    W[("Workspaces<br/><i>host folder</i>")]
    DK["Docker engine<br/><i>host</i>"]
    C["Clients of the broker<br/><i>e.g. the voice client of voice_code</i>"]

    C -->|commands, events, HTTPS| AB
    AB -->|agent API, HTTP on 127.0.0.1| S
    AB -->|restarts the container, Docker socket| DK
    S -->|prompts, HTTPS| A
    S -->|reads and changes files, runs git| W
    W -->|git push, HTTPS| G
    S -->|gets secrets, Unix socket| VK
    VK -->|reads secrets| V
    S -.->|reads secrets, host without vaultkeeper| V
    DK -->|starts, restarts| S
```

- **Agent Broker:** Gives one API for several agents to its clients. It calls the server through the agent API. It restarts the container of the server.
- **Claude service:** The model behind Claude Code.
- **GitHub:** The remote of the repositories in the workspaces.
- **vaultkeeper:** The credential service of the host. It gives the secrets of the vault to the server and to the git credential helper through the socket VAULTKEEPER ([gustaw_vaultkeeper](https://github.com/npstash/gustaw_vaultkeeper)).
- **Vault:** The secrets: the repository `vault-gustaw_claude_server` (VAULT). A host without vaultkeeper mounts it. See [maya/tools/auth](https://github.com/npstash/maya-agent-kit/blob/main/tools/auth/README.md).
- **Workspaces:** The host folder that holds the workspace folders of the sessions (section 9.4).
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

The project has no components in separate folders. The modules of the package `gustaw_claude_server` are the components.

```mermaid
flowchart TD
    B["Agent Broker"]
    subgraph CS["Claude server"]
        API["api<br/><i>agent API, SSE</i>"]
        SES["session<br/><i>Claude sessions, processes, commands, watchdog</i>"]
        HUB["hub<br/><i>events of each session, last replies, agent stream</i>"]
        ST["status<br/><i>status texts, approval lines</i>"]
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
    SES --> SL
    SES -->|Agent SDK| CC
    CC -->|git starts it| GCH
    GCH --> VLT
    SET --> CFG
```

| Component | Responsibility |
| --- | --- |
| `api` | The agent API (section 6.1) and the streams. No TLS and no authentication. Checks each message against the schema of the Agent Broker. Sends no heartbeat. |
| `session` | The Claude sessions: create, list, read, delete. One Claude Code process for each open session: start, resume, end after SESSION_CLOSE_GRACE (60 s). Commands, interrupt, slash commands, permissions. One command at a time in each session. The watchdog of each process: resume after a crash, silence restart. The session store of Claude Code holds the sessions, their workspaces and their tags (section 8.1). The server keeps no file of its own. |
| `catalogue` | The sessions and their tags in the session store of Claude Code: create, find, bind, list, delete (section 8.1). |
| `process` | The Claude Code process of one open session: start, resume, commands, slash commands, the watchdog and the silence restart (sections 7.2, 7.3 and 7.6). |
| `workspace` | The workspace root and the workspace folder of a session. |
| `jsontypes` | The types of JSON values. |
| `hub` | Sends the events of a session to each stream of that session. Keeps the last reply or background result of each session for REPLY_REPLAY (600 s) ([DESIGN of the Agent Broker][broker], section 12). Sends the notices and the log events on the agent stream. |
| `status` | Makes the short status texts from tool use and text blocks. Makes the approval log lines. |
| `slash` | Finds a slash command in a command text. |
| `settings` | The configuration of the server: validators, keys that apply at restart (section 8.3). |
| `git_credential` | The git credential helper of the workspaces. Git starts it as a separate process. |
| `app` | Starts the server: configuration, logs, the check of the schema of the Agent Broker, vault, API. The log handler of `app` gives the log lines at or above the level of each component to `hub`. It gives a maximum of LOG_EVENT_RATE (20 events/s) log events in each second. Ends with the exit code. |
| `config` | Reads the default values and the local values (YAML) and merges them. A local value can add a field to a mapping value with a validator, e.g. the vault entry of a secret reference. Writes changes only to the local file and keeps its comments. Checks the types and the validators. |
| `secrets_proxy` | Gets the secrets from vaultkeeper, from the vault through the vault tool, or from environment variables. It is an unchanged copy of the reference code of maya-agent-kit (`tools/auth`). |
| `logs` | Log lines with time, level, component and message. The log file gets all levels. One level for each component selects the lines that go to the agent stream. Log file rotation. |
| `messages` | Checks each message against `messages.schema.json` of the Agent Broker (section 8.2). Keeps no copy of the schema. |
| `sse` | Encodes the events of the streams. |
| `sysinfo` | Uptime, free memory, and the version for the start line and the status. |
| `dependencies` | Finds maya-agent-kit, the vault and the Agent Broker with `dependencies.txt`. It is an unchanged copy of the reference code of maya-agent-kit (rule submodule-dependencies). |

## 6. Interfaces

### 6.1 Container interfaces

**Agent API.** The Claude server implements the agent API of the Agent Broker ([DESIGN of the Agent Broker][broker], section 6.1.2). HTTP on `127.0.0.1`, port SERVER_PORT (38444). No TLS and no authentication. The messages are in `messages.schema.json` of the Agent Broker (its section 8.2). What the Claude server does:

| Operation | Claude server |
| --- | --- |
| `GET /status` | `AgentStatus`: uptime, version, number of open sessions. |
| `GET /models` | `ModelList`: the models of CLAUDE_MODELS (`opus`, `sonnet`, `haiku`), and DEFAULT_MODEL (`opus`). An alias gets the name "Claude" and the alias, e.g. "Claude Opus"; a full model ID is its own name. |
| `GET /efforts` | `EffortList`: `low`, `medium`, `high`, `xhigh`, `max` (the efforts of Claude Code), and DEFAULT_EFFORT (`medium`). |
| `POST /sessions` | Creates a Claude session in the workspace folder under WORKSPACE_ROOT (`~/workspaces`), with its model, its effort (DEFAULT_EFFORT (`medium`) if none) and its tool policy. A model that is not in CLAUDE_MODELS or an unknown effort gives `400` `invalid_setting`. The server writes the tag of the Claude session at the first command (section 5). With `force`, creates a folder that does not exist. |
| `PUT /sessions/{id}/settings` | Keeps the new model or effort in the tag of the session. `409` `busy` while a command runs. An open process gets a new model at once (`set_model`). A new effort ends the open process: the next start resumes the chat with the new effort. A stream that is open starts the process again at once. |
| `GET /sessions` | Lists all Claude sessions of all workspaces. A session with no tag has the client `null`. |
| `GET /sessions/{id}` | The session with its current state. |
| `DELETE /sessions/{id}` | Ends the open process of the session. Removes each Claude chat with the tag of the session from the session store of Claude Code. |
| `GET /sessions/{id}/events` | Session stream. Starts the Claude Code process of the session if none runs. The first event is the `state`. Then the last reply or background result, if it is not older than REPLY_REPLAY (600 s) and no stream got it. |
| `POST /sessions/{id}/commands` | Starts the Claude Code process of the session if none runs. Runs one command at a time in each session: `409` `busy` in a state other than `idle`. `duplicate` for the ID of the last command of the session. |
| `POST /sessions/{id}/interrupt` | Interrupts the command that runs in the session. |
| `GET /events` | Agent stream: `notice` with the kind `lifecycle`, and `log`. |
| `GET /config`, `GET /config/{key}`, `PUT /config/{key}` | The configuration of the server (section 8.3). |

- The Claude server has no operation that restarts it. The Agent Broker restarts its container `gustaw_claude_server` through Docker.
- The Claude server makes the session ID of the agent API itself at the creation of a session. It is not a Claude session ID. The exception is a Claude chat with no valid tag (section 5). The session ID does not change during the life of the session. `/clear` or a failed resume gives a new Claude session ID. The server then writes the tag of the new Claude session (section 5). It clears the tag of the old one.

**Behaviour.** The server follows the session states and the failures of the agent API ([DESIGN of the Agent Broker][broker], section 6.1.1). It adds the behaviour below, which the agent API leaves open. Flows 7.2, 7.3 and 7.6 give the details of a crash, a silence restart and a command.

- A new session is only in memory until its first command gives a Claude session ID. Then the server writes the tag. A restart before the first command loses the session. The clients get `404`.
- A Claude chat with no valid tag has its Claude session ID as its session ID. Its client is `null`. At its first command through the API, the server writes the tag with this ID and `client: null`.
- After `/clear` or a failed resume, the new Claude chat gets the tag. The server clears the tag of the old chat. It does not delete the old chat. The old chat becomes a session of its own with no tag, as in the rule above.
- The SDK reads a tag only in the last 64 KB of a chat file. The catalogue can fail to find a session ID in a get, a stream, a command or a delete. Then the server reads the whole file of each chat with no tag under WORKSPACE_ROOT (`~/workspaces`). It looks for a tag line with this ID. If it finds one, the server binds the session again and writes the tag at the end of the file. `GET /sessions` does not search the whole files.
- The `title` of a session is the custom title of the Claude chat. If the chat has none, it is the summary of the SDK. A session that is only in memory has the `title` `null`.
- `created_at` comes from the tag. For a session that is only in memory, it is the creation time. `last_modified` is the time of the current Claude chat.
- The server does not list a Claude chat with a `cwd` outside WORKSPACE_ROOT (`~/workspaces`). Its ID gives `404`.
- WORKSPACE_ROOT (`~/workspaces`) can be invalid at the start. It is invalid if it is missing, inside the clone of the system, or a submodule. Then the server starts and logs an ERROR, which also goes to the agent stream. Each `POST /sessions` gives `404` `workspace_not_found` with the reason. `GET /status` and the configuration routes work.
- Each session keeps its own model, effort and tool policy in its tag. They come from `POST /sessions`. A process start uses the values of the tag. Only an older session with no model or no effort in its tag uses DEFAULT_MODEL (`opus`) and DEFAULT_EFFORT (`medium`). `/model` and `/effort` in a session change that session only. No default and no other session changes.
- The server checks the schema of the Agent Broker before it starts. If the schema is missing, the server logs an ERROR that names `setup.sh` and ends with exit code 1.
- A session with no process has the state `idle`. The state `stopped` occurs only after the watchdog gives up (more than CLAUDE_MAX_RESTARTS (3) failures in CLAUDE_RESTART_WINDOW (10 min), section 7.2). A new command in `stopped` starts with a fresh failure count.
- A crash of a process that no stream and no command uses causes no restart and no notice. The session becomes `idle` with no process. The next stream or command resumes it.
- The number of open processes has no limit.
- Claude Code can start a turn itself, e.g. when a background task of an earlier command ends. The first message of the model with no open command starts a background turn. A message of a subagent does not start one. During a background turn, the session is `working` and sends `status` events. A new command gets `409` `busy`.
- A background turn that ends with a result text gives `notice` `background_result` with the text and no `command_id`. A failed or interrupted background turn, or one without text, gives only a log line.
- The server keeps the IDs of the tasks of Claude Code that run (task started; task notification or task update with an end status). The process does not end after SESSION_CLOSE_GRACE (60 s) while a task runs. The end of a process ends its tasks.
- The agent stream carries `log` events and server `lifecycle` notices only. At shutdown, it gets "Claude server stops.".

**Configuration.** `GET /config` and `PUT /config/{key}` work on the files of section 8.3. When a change applies:

- A change by hand applies after a restart of the container.
- A change from `PUT /config/{key}` applies at once, except for `listen.*`, `credentials.*`, `claude.permission_mode` and `server.workspace_root`. The process keeps the start values of these keys until it restarts.
- A change of `claude.default_model` or `claude.default_effort` by `PUT /config/{key}` changes the defaults of `GET /models` and `GET /efforts`, and the effort of a new session that gives none. It does not change a session that has its values in its tag. `claude.models` changes the list of `GET /models` at once.
- `claude.git_credentials` applies at the next git operation: the helper reads the configuration file each time. It gets the socket of vaultkeeper, the vault home, or the path of the token file, from the start of the server.
- EXTRA_APT_PACKAGES and GUSTAW_CLAUDE_SERVER_WORKSPACES come from `config.env` of the configuration folder on the host (section 9.4). A variable of the environment of `update.sh` and `prepare.sh` replaces a value of `config.env`.

**Command line.** `run.sh test` runs the tests in a venv. CI uses it.

**Update.** `update.sh` on the host pulls the repository, builds the image, runs `prepare.sh` and runs `docker compose up -d` (section 7.4). `--dry-run` prints the steps. `--no-up` stops before `docker compose up -d`. `--purge` removes each image `gustaw_claude_server:<commit>` of an earlier build after the build; without it, no image is removed. `--override FILE` adds the mounts of a host, e.g. the socket folder of vaultkeeper (section 9.4).

**Claude Code: Claude Agent SDK.** The `session` component uses one `ClaudeSDKClient` for each open session: connect with the options (working directory of the session, resume, model, effort, permission mode, `can_use_tool`, `tools` (the allowlist of the tool policy), `disallowed_tools` (`AskUserQuestion` and the denylist of the tool policy), environment with the Claude token, partial messages), send a prompt, receive the messages, change the model of an open session with `set_model`, interrupt, read the slash commands with `get_server_info`. The model, the effort and the tool policy come from the tag of the session. Claude Code keeps its sessions in its home folder, in the state folder of the server: a resume works after a new image.

**git_credential: git credential protocol.** Git starts the helper with `get`, `store` or `erase`. For `get`, the helper writes the GitHub token CLAUDE_GIT_CREDENTIALS. If VAULT is set, it gets the token from vaultkeeper (`GUSTAW_CLAUDE_SERVER_VAULTKEEPER`, the socket VAULTKEEPER from the start of the server), else from the vault home (`GUSTAW_CLAUDE_SERVER_VAULT_HOME`). If VAULT is empty, it reads the file of `GUSTAW_CLAUDE_SERVER_GIT_TOKEN_FILE`. The helper does not read a token value from the environment.

### 6.2 Component interfaces

| Component | Interface | Used by |
| --- | --- | --- |
| `api` | aiohttp application with the routes of the agent API | `app` |
| `session` | Create, list, read and delete a session; open and close the process of a session; run a command, interrupt, silence check, heartbeat; state of each session | `api`, `app` |
| `catalogue` | Create, find, bind, list and delete a session with its model, effort and tool policy; change its model and effort | `session` |
| `process` | Open and close the process of a session; run a command, interrupt, silence check | `session` |
| `workspace` | Check the workspace root; resolve the workspace of a session | `catalogue` |
| `jsontypes` | The JSON value types | all |
| `hub` | Subscribe to a session or to the agent stream, publish, state, status, reply, notice, log; last reply of each session | `api`, `session` |
| `status` | Status text of a tool, a retry or a stream event; approval line | `session` |
| `slash` | Parse a slash command; names from the SDK command list | `session` |
| `settings` | Load the default and local configuration; keys that apply at restart | `app`, `git_credential` |
| `git_credential` | Command-line entry point for git | git |
| `config` | Configuration file: get, set, items, save; validators | `settings`, `api` |
| `secrets_proxy` | Secrets: open, get | `app`, `git_credential` |
| `logs` | Logger of a component; set levels; setup; handlers | all |
| `messages` | Validate a message or an event against the schema of the Agent Broker | `api`, `hub`, `app` |
| `sse` | Encode an event | `api` |
| `sysinfo` | Uptime, version, free memory | `app` |
| `dependencies` | Find a shareable submodule | `app`, `git_credential`, `messages`, `workspace`, `prepare.sh`, `update.sh` |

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

- The end of a process after SESSION_CLOSE_GRACE (60 s) is not a crash. SESSION_CLOSE_GRACE starts only when no stream is open, and no command, background turn or task runs.
- CLAUDE_MAX_RESTARTS (3) counts the failures of each session separately.
- These steps apply to a process that a stream or a command uses. For the other cases and for the state `stopped`, see the session rules in section 5.

### 7.3 Silence restart

```mermaid
sequenceDiagram
    participant CC as Claude Code (process of session s)
    participant CS as Claude server
    participant AB as Agent Broker
    Note over CC,CS: command, background turn or task in s, no SDK event for the silence limit
    CS-->>AB: session stream of s: notice command_dropped
    CS->>CS: log ERROR
    CS->>CC: end the process of s
    CS->>CC: start with resume (session ID of s), as for a new stream
```

- The silence limit is SILENCE_RESTART (3600 s). While a task of Claude Code runs, it is the larger of SILENCE_RESTART and BACKGROUND_TASK_LIMIT (8 h). This applies also with no open command.
- The notice `command_dropped` comes only for an open command.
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

### 7.6 Command in a session

```mermaid
sequenceDiagram
    participant AB as Agent Broker
    participant CS as Claude server
    participant CC as Claude Code (process of session s)
    AB->>CS: POST /sessions/{id}/commands (command ID, text, mode)
    alt the state is not idle
        CS-->>AB: 409 busy
    else the ID of the last command of s
        CS-->>AB: duplicate
    else
        CS-->>AB: 202 accepted
        CS->>CC: start with resume, if no process runs
        alt slash command
            CS->>CC: the command, without the prefix /claude and without VOICE_MODE_PREFIX
        else mode voice
            CS->>CC: VOICE_MODE_PREFIX + text
        else mode text
            CS->>CC: text
        end
        loop while Claude Code sends events
            CC-->>CS: SDK event; a permission prompt gets allow and an INFO line
            CS-->>AB: status
        end
        CC-->>CS: result
        alt success
            CS-->>AB: reply (command ID, message)
        else error result
            CS-->>AB: notice command_failed (error text)
        end
    end
```

- A command without a mode is a `text` command. A command has no time limit while Claude Code sends events.
- Claude Code runs in PERMISSION_MODE (`auto`). The server allows each permission prompt and logs it at INFO. A client never sees a prompt. The tool `AskUserQuestion` is disallowed: Claude asks clarifying questions in the reply text.
- The tool policy of a session: `allow` (not `null`) gives the only tools of Claude Code (`tools`); `deny` adds tools to `disallowed_tools`. The names are the tool names of Claude Code, e.g. `WebSearch`, `WebFetch`, `Bash`.
- The status text names the tool action, or gives the first STATUS_WORDS (6) words of the current text block. A status text is for speech and shows no command line, pattern, path or URL: a shell command gives "running a command", a search gives "searching files". In the words of a text block, a path gives its last part (e.g. `client.py`) and a URL gives "a link". A word is a path if it starts with `/`, `~/`, `./` or `../`, or has two or more `/` or `\`.
- The reply has no language. The Agent Broker gives the language of each reply (API of the Agent Broker, section 6.1.1).
- A slash command: the server sends a name from the command list of the session. An unknown name gets the reply "Unknown command /name". With no command list, the server sends each slash command. The reply is the output of the command in English, or "Done." if there is no output. The server logs each slash command at INFO.
- `/model` and `/effort` change the tag of the session only. The tag keeps only a value of `GET /models` or `GET /efforts`: e.g. `/effort ultracode` works for the open process, but the next process uses the effort of the tag. `/clear` starts a new Claude chat: section 5 gives the rules of the tag and of the language.
- An authentication failure gives `command_failed` with the text "Claude login expired". The server does not check the token before.
- A result with no open command is the end of a background turn (section 5).

How the server sees the end of a command:

| Condition | What Claude Code reports | Server action |
| --- | --- | --- |
| Normal end | `ResultMessage`, subtype `success` | `reply` |
| Usage limit or spend limit | Error result, e.g. "You've hit your session limit · resets 3:45pm" | `notice` `command_failed` |
| Authentication failure, low credit, context too long, failed compaction | Error result | `notice` `command_failed` |
| API errors (5xx, 529, timeouts) | Up to 10 retries with back-off, each a `system` event `api_retry`, then an error result | `status` `retry` for each retry: `attempt` is the retry number of Claude Code plus 1 (the next try), `retry_at` is the time plus `retry_delay_ms`. Without a number or a delay, `status` `activity`. Then `notice` `command_failed` |
| Connection lost during a response | Up to 3 automatic continuations, then an incomplete result | `reply` or `notice` `command_failed` |
| Interrupt | Result with `terminal_reason` `aborted_streaming` or `aborted_tools` | `notice` `command_dropped` |
| Process ends | `ProcessError` or `ResultError` | Watchdog (section 7.2) |

## 8. Data model

### 8.1 State of the Claude server

| Item | Where | Content |
| --- | --- | --- |
| Sessions | the session store of Claude Code (`.claude/` and `.claude.json` in `HOME`) | Each Claude session with its workspace folder and its tag (the client ID, the session ID of the agent API, the creation time, the model and the effort) |
| Open session | memory, one for each open session | The `ClaudeSDKClient` and its process, the state (`idle`, `working`, `stopped`), the slash command names, the open streams |
| Last command ID | memory, one for each session | Detects a duplicate command |
| Last reply | memory, one for each session | The reply or the background result, the time when it was ready, the flag "sent" |

The server keeps no status or notice events. It keeps no file of its own.

- The tag of a Claude chat is JSON with these fields: `client` (the client ID or `null`), `session` (the session ID of the agent API), `created_at` (UTC, ISO 8601). The optional fields `model` and `effort` are a string or `null`, and `tools` is a `ToolPolicy` or `null`. A new session writes all three. `null` or a missing field is an older tag: the session uses DEFAULT_MODEL (`opus`), DEFAULT_EFFORT (`medium`) and each tool. A tag in another format counts as no tag. A tag without these fields is valid. The server writes its tag over a tag in another format.

### 8.2 Message schemas

The Agent Broker owns the message schema: `messages.schema.json` ([DESIGN of the Agent Broker][broker], section 8.2). This project keeps no copy. The server reads the file from the folder of the Agent Broker that `dependencies.txt` gives. A message that does not agree with its schema is an error.

Notice kinds that the Claude server sends, as the agent API defines them ([DESIGN of the Agent Broker][broker], section 6.1.1, "Failures"):

| Kind | Meaning |
| --- | --- |
| `lifecycle` | The Claude session started, was resumed, is new, crashed, or stopped. |
| `command_failed` | A command ended with an error result. `text` holds the error text of Claude Code. |
| `command_dropped` | An interrupt, or the silence check ends the process of the session. The open command is dropped. |
| `background_result` | A background turn ended with a result text (section 5). `command_id` is `null`. |

### 8.3 Configuration files

The server has two YAML files:

- The default values: [config/config.yaml](../config/config.yaml), committed, in the image. It is the reference of the keys.
- The local values: `local.yaml` of the configuration folder `${XDG_CONFIG_HOME:-$HOME/.config}/gustaw_claude_server/`, on the host. It holds only the keys that differ from the defaults. `PUT /config/{key}` writes only this file. The owner can edit it by hand.

At start, the local values replace the defaults of the same keys. A local key that the defaults do not have gets a WARNING and is not used. A relative path starts at the folder of the project. The files hold no secrets, only the names of vault entries and environment variables.

| Section | Content |
| --- | --- |
| `listen` | SERVER_PORT (38444) on `listen.host` (`127.0.0.1`) |
| `server` | REPLY_REPLAY (600 s), WORKSPACE_ROOT (`~/workspaces`), SESSION_CLOSE_GRACE (60 s) |
| `claude` | CLAUDE_GIT_CREDENTIALS, PERMISSION_MODE (`auto`), CLAUDE_MODELS (`opus`, `sonnet`, `haiku`), DEFAULT_MODEL (`opus`), DEFAULT_EFFORT (`medium`), VOICE_MODE_PREFIX, SILENCE_RESTART (3600 s), BACKGROUND_TASK_LIMIT (28800 s) |
| `watchdog` | HEARTBEAT (60 s), CLAUDE_RESTART_BACKOFF (1, 5, 30 s), CLAUDE_MAX_RESTARTS (3) |
| `logging` | SERVER_LOG_LEVEL (ERROR) of each component. It selects the lines that go to the agent stream. |
| `credentials` | VAULT, VAULTKEEPER, and the key and the environment variable of each secret. The local file gives the vault entry of each secret |

### 8.4 Secrets

The component `secrets_proxy` selects the source of the secrets one time, at the start:

- VAULT and VAULTKEEPER are set: each secret comes from the daemon vaultkeeper of the host, through its socket.
  A missing or refused secret stops the start. There is no fallback.
- VAULT is set and VAULTKEEPER is empty: each secret comes from the vault. A missing secret stops the start. There is no fallback.
- VAULT is empty: each secret comes from its environment variable, or from the file of `<variable>_FILE`.
  The server removes these variables from its environment. The processes of Claude Code do not get them.

| Secret | Vault key | Environment variable | Used by |
| --- | --- | --- | --- |
| Claude token (from `claude setup-token`) | `token` | `GUSTAW_CLAUDE_SERVER_CLAUDE_CODE_TOKEN` | `session`: the login of Claude Code |
| GitHub token (CLAUDE_GIT_CREDENTIALS) | `token` | only `GUSTAW_CLAUDE_SERVER_GIT_TOKEN_FILE` | `git_credential` |

- The project names no vault entry. The local file of the host gives the vault entry of each secret (section 8.3).
- The Compose file reads the variables from `gustaw_claude_server.env` of the configuration folder, if the file exists.
- A host with vaultkeeper mounts `/run/gustaw` read-only with `compose.override.yaml` (section 9.4). Its grants file
  `vaultkeeper-grants.override.yaml` grants each vault entry. The container has no vault and no vault tool.
- A host with a vault and without vaultkeeper mounts the vault and the vault tool with `compose.override.yaml` (section 9.4).
  The clone of the vault on the host enrols one time. In the container, the key file is plain, because a
  container has no OS keyring.
- The vault tool writes its access log into the vault. Thus the vault mount is read-write.
- The container needs no GitHub credential for the code: `update.sh` pulls on the host.

### 8.5 Local files

The local files are in the XDG folders of the host user, below `gustaw_claude_server/`. They stay when the image,
the container or the clone changes. The paths below `HOME` in the container are the same as on the host (section 9.4).

| File | Content |
| --- | --- |
| Configuration folder: `local.yaml` | The local configuration values (section 8.3) |
| Configuration folder: `config.env` | The operator values of `prepare.sh` and `update.sh` (section 9.4) |
| Configuration folder: `gustaw_claude_server.env` | The secrets without a vault (section 8.4) |
| Data folder: `claude/`, `claude.json` | The session store and the settings of Claude Code |
| State folder: `logs/` | Log files with all levels (LOG_FILE_SIZE (5 MB), LOG_FILE_COUNT (5 files)) |
| `.local_assets/build/` of the clone | The build context of the last image (section 9.4) |

## 9. Deployment

### 9.1 Target environment

The target host: ASUS NUC 15 Pro+, Intel Core Ultra 5 225H, 32 GB, Ubuntu Server 26.04 LTS, Docker Engine with the rootful daemon. Other services run there in their own containers, e.g. the Agent Broker.

### 9.2 Processes and network

- Docker Compose defines the container `gustaw_claude_server` with the restart policy `unless-stopped`. Docker starts it again after an end and at boot, unless the owner stopped it.
- The image holds the code. `update.sh` on the host pulls, builds, runs `prepare.sh` and runs `docker compose up -d` (section 7.4).
- The Agent Broker restarts the container by its name `gustaw_claude_server`.
- The container uses the network of the host. The server listens on `127.0.0.1`, port SERVER_PORT (38444), with no TLS and no authentication. Each process on the machine can call it.
- The container runs as the service user of the host, if the host names one (section 9.4). Else it runs as the user of `prepare.sh`. `prepare.sh` gives the UID and the GID.
- The container has a read-only rootfs and `no-new-privileges`. vaultkeeper refuses a caller without them.

### 9.3 Dependencies

| Dependency | Use |
| --- | --- |
| `claude-agent-sdk` 0.2.159 | Claude Code. The Linux wheel bundles Claude Code. |
| `aiohttp` | HTTP server, SSE |
| `ruamel.yaml` | Configuration |
| `jsonschema` | Check of the messages |
| `cryptography`, `keyring` | The vault tool, if a host mounts it |
| `messages.schema.json` of the Agent Broker | The message schema. From the folder of the Agent Broker that `dependencies.txt` gives. |
| `pytest`, `mypy` | Tests |
| Ubuntu packages | `python3`, `python3-venv`, `ca-certificates`, `git`, and the tools of Claude Code: `nodejs`, `npm`, `build-essential`, `curl`, `ripgrep`, `jq`, and the packages in EXTRA_APT_PACKAGES |
| Docker Engine, Compose, buildx | Host: image and container |

- The project finds maya-agent-kit, the vault and the Agent Broker through `dependencies.txt` (rule submodule-dependencies of maya-agent-kit). The image holds no part of maya-agent-kit.
- The Agent Broker is a direct dependency: the server implements its agent API. The server does not call the broker.

### 9.4 Images

- `update.sh` builds the image `gustaw_claude_server:<commit>` and `gustaw_claude_server:latest` from the clone of the host. The build context
  is `.local_assets/build/` of the project. It holds `git archive` of the current commit of the project and the schema
  file of the Agent Broker. Thus the image holds only committed code.
- The image has this layout: the code in `/opt/gustaw_claude_server/`, the schema in `/opt/gustaw_agent_broker/`.
  A host mounts the vault and the vault tool beside them. The server finds them with `dependencies.txt`, in the clone and in the image.
- Base image: `ubuntu:26.04`. Python 3.14 of Ubuntu; a venv with the pinned requirements.
- The `Dockerfile` names the base image by tag in `BASE_IMAGE`. `update.sh` pulls the tag and builds from its digest. The label `gustaw.base.image` of the image holds the tag with the digest. Each build upgrades the apt packages from the live Ubuntu archive. The image of the last build stays as `gustaw_claude_server:previous` for a rollback.
- The Compose file is `compose.yaml` in the project folder. It holds no value of a host. `prepare.sh` copies it into
  the deploy folder `${HOME}/containers/gustaw_claude_server/` and writes `.env` beside it.
- `HOME` is a tmpfs: `/home/gustaw_claude_server`. The mounts below it have the same path as on the host.
- `/tmp` is a tmpfs of the process user: Claude Code and the tools of the sessions write there. The rootfs is read-only.

| Mount (host → container) | Use |
| --- | --- |
| `${XDG_CONFIG_HOME:-$HOME/.config}/gustaw_claude_server/` → `~/.config/gustaw_claude_server/` | Configuration, read-write |
| `${XDG_DATA_HOME:-$HOME/.local/share}/gustaw_claude_server/claude/` → `~/.claude/` | Session store of Claude Code |
| `${XDG_DATA_HOME:-$HOME/.local/share}/gustaw_claude_server/claude.json` → `~/.claude.json` | Settings of Claude Code |
| `${XDG_STATE_HOME:-$HOME/.local/state}/gustaw_claude_server/` → `~/.local/state/gustaw_claude_server/` | Log files |
| GUSTAW_CLAUDE_SERVER_WORKSPACES (default: `workspaces/` of the data folder) → WORKSPACE_ROOT (`~/workspaces`) | Workspaces |
| `compose.override.yaml` of a host with vaultkeeper: `/run/gustaw/` → `/run/gustaw/` | Socket of vaultkeeper, read-only |
| `compose.override.yaml` of a host without vaultkeeper: the folder of VAULT → `/opt/vault-gustaw_claude_server/` | Vault, read-write |
| `compose.override.yaml` of a host without vaultkeeper: `tools/auth` of maya-agent-kit → `/opt/maya/tools/auth/` | Vault tool, read-only |

- The host path of the workspaces is GUSTAW_CLAUDE_SERVER_WORKSPACES in `config.env` of the configuration folder. It must be absolute.
- `prepare.sh` makes the host folders and the file `claude.json`. With `--override FILE`, it copies the file as
  `compose.override.yaml`, finds the vault and the vault tool with `dependencies.txt` and writes their folders into `.env`.
- Service user: `SERVICE_USER` of `config/service.env` in the folder of FILE. The process then runs as the service user,
  and the host folders are the XDG folders of the service user. `prepare.sh` makes them with `sudo -u`.
  The deploy folder stays in the home of the user that runs `prepare.sh`.
- Grants files: `prepare.sh` copies `hostops-grants.yaml` and `vaultkeeper-grants.yaml` of the project, and each
  `.override.yaml` of the folder of FILE, into the deploy folder, mode 644. It replaces each `${NAME}` with its value in `.env`.

## 10. Architecture decisions

The ADRs are in voice_code, where the server was before the move. The decisions are in the [ADL](ADL.md).

- [ADR-20261003-server_client_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261003-server_client_split.md): Split Voice Code into a Claude server and a voice client.
- [ADR-20261115-service_split][adr]: Use an agent broker and an audio service; move the Claude server to its own project.

## 11. Open issues

The open issues are in the [GitHub issues](https://github.com/npstash/gustaw_claude_server/issues) of the repository.

## 12. Default values

| Name | Default | Unit | Configuration key | Meaning |
| --- | --- | --- | --- | --- |
| SERVER_PORT | 38444 | — | `listen.port` | Port of the agent API on `127.0.0.1` |
| WORKSPACE_ROOT | `~/workspaces` | — | `server.workspace_root` | Root of the session workspaces |
| SESSION_CLOSE_GRACE | 60 | s | `server.session_close_grace_s` | Time before the process of an unused session ends |
| SERVER_LOG_LEVEL | ERROR | — | `logging.levels.[component]` | Default log level of each server component |
| LOG_EVENT_RATE | 20 | events/s | — | Maximum log events that the server sends in each second |
| COMMIT_SUBJECT_MAX | 80 | characters | — | Maximum length of the commit subject in the start line |
| LOG_FILE_SIZE | 5 | MB | — | Size of a log file before a new file starts |
| LOG_FILE_COUNT | 5 | files | — | Old log files kept |
| HEARTBEAT | 60 | s | `watchdog.heartbeat_s` | Interval of the health line |
| VAULT | empty | — | `credentials.vault` | The name of the vault of the project, e.g. `vault-gustaw_claude_server`. `dependencies.txt` gives its folder (rule submodule-dependencies of maya-agent-kit). Empty: the secrets come from the environment |
| VAULTKEEPER | empty | — | `credentials.vaultkeeper` | The socket of the daemon vaultkeeper, e.g. `/run/gustaw/vaultkeeper.sock`. With VAULT: the secrets come from vaultkeeper. Empty: no vaultkeeper |
| CLAUDE_MODELS | `opus`, `sonnet`, `haiku` | — | `claude.models` | The models of `GET /models`: aliases or full model IDs of Claude Code |
| DEFAULT_MODEL | `opus` | — | `claude.default_model` | The default of `GET /models`, and the model of an older session with no model in its tag. DEFAULT_MODEL of the Agent Broker |
| DEFAULT_EFFORT | `medium` | — | `claude.default_effort` | The default of `GET /efforts`, the effort of a new session that gives none, and of an older session. DEFAULT_EFFORT of the Agent Broker |
| VOICE_MODE_PREFIX | `[Voice mode] This command was spoken and transcribed by speech recognition. It can contain recognition errors. The reply will be spoken.` | — | `claude.voice_mode_prefix` | Line before the text of a voice command |
| STATUS_WORDS | 6 | words | — | Words of a text block in a status |
| CLAUDE_GIT_CREDENTIALS | — | secret reference | `claude.git_credentials` | Vault key and environment variable of the GitHub token; the local file gives the vault entry |
| PERMISSION_MODE | `auto` | — | `claude.permission_mode` | Permission mode of Claude Code |
| CLAUDE_RESTART_BACKOFF | 1, 5, 30 | s | `watchdog.claude_restart_backoff_s` | Waits before the resumes after a crash |
| CLAUDE_MAX_RESTARTS | 3 | — | `watchdog.claude_max_restarts` | Maximum failures of one session in CLAUDE_RESTART_WINDOW |
| CLAUDE_RESTART_WINDOW | 10 | min | — | Time window of CLAUDE_MAX_RESTARTS |
| SILENCE_RESTART | 3600 | s | `claude.silence_restart_s` | Time without SDK events that ends the process of a session |
| BACKGROUND_TASK_LIMIT | 28800 | s | `claude.background_task_limit_s` | While a task of Claude Code runs, the silence limit is the larger of this and SILENCE_RESTART |
