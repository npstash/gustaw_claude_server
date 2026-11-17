# Software Requirements Specification (SRS) — Claude server

The required behaviour of the Claude server: the agent for Claude Code behind the Agent Broker. See [DESIGN.md](DESIGN.md), section 4. Only the Agent Broker calls the server. A client of the broker, e.g. the voice client of voice_code, reaches it only through the broker. The requirement IDs come from the SRS of voice_code. They do not change.

**Requirement format:** Structured

Values are uppercase names. Their defaults are in [Default values](#default-values), in [DESIGN.md](DESIGN.md#12-default-values), or in the document that the table names.

---

## 1. Languages

#### REQ-001 — Supported languages

- **Basic Flow:** The Claude server shall detect the languages in SUPPORTED_LANGUAGES (`en`, `pl`).

#### REQ-002 — Language of a reply

- **Trigger:** A reply is complete.
- **Basic Flow:** The Claude server shall give the reply the language that it detects in the reply text.
- **Alternative Flow:** The confidence of the detection is less than LANGUAGE_THRESHOLD (0.70) → the Claude server keeps the current language.

#### REQ-004 — Language at session start

- **Trigger:** The first Claude Code process of a session starts after the start of the Claude server, or `/clear` starts a new Claude chat.
- **Basic Flow:** The Claude server shall set the current language of the session to DEFAULT_LANGUAGE (`en`). The language of a session stays in memory for the life of the server. A later process start and a failed resume do not reset it.

## 2. Lifecycle

#### REQ-069 — Start at boot

- **Trigger:** The machine starts.
- **Basic Flow:** The system shall start the Claude server, also when no user logs in. The restart policy `unless-stopped` of Docker Compose starts it, unless the owner stopped it.

#### REQ-152 — Restart after an end

- **Trigger:** The process of a container ends.
- **Basic Flow:** The system shall start the container again with the same image, through the restart policy `unless-stopped` of Docker Compose.

#### REQ-074 — Manual update

- **Basic Flow:** The system shall apply new code only when the owner runs `update.sh` on the host. `update.sh` pulls the repository, builds the image and runs `docker compose up -d`. A restart of the container does not update the code. A push to the branch does not restart the container.
- **Alternative Flow:** A configuration file or a secret changes → the change applies at the next start of the container.

#### REQ-076 — Dependency versions

- **Basic Flow:** The system shall not change a dependency version automatically. The owner changes a pin by hand.

## 3. Logs

#### REQ-082 — Log line

- **Basic Flow:** The system shall write each log line with the time, the level, the component and the message.

#### REQ-083 — Level of each component

- **Basic Flow:** The Claude server shall have one log level for each component. The default is SERVER_LOG_LEVEL (ERROR). The server shall write all lines, at all levels, to its log file. The level of a component selects only the lines that go to the agent stream.

#### REQ-086 — Unexpected error

- **Trigger:** An unexpected error occurs.
- **Basic Flow:** The container shall write the error with its traceback to its log file before it stops.

#### REQ-090 — Server log

- **Basic Flow:** The Claude server shall write all its lines to its log file. At start, it shall write its version: the commit ID, the commit date and the commit subject, with a maximum of COMMIT_SUBJECT_MAX (80 characters).

#### REQ-091 — Server log lines on the agent stream

- **Basic Flow:** The Claude server shall send each line at or above the level of its component as a log event on its agent stream. It shall send a maximum of LOG_EVENT_RATE (20 events/s) log events in each second.
- **Alternative Flow:** The rate limit drops lines → the next event that goes out gives the number of dropped lines.

#### REQ-092 — Log file size

- **Basic Flow:** The system shall start a new log file at LOG_FILE_SIZE (5 MB) and keep LOG_FILE_COUNT (5 files) old files.

#### REQ-093 — Health line

- **Basic Flow:** The Claude server shall write a health line at DEBUG every HEARTBEAT (60 s). The line shows the number of open processes and the state of each, and the free memory.

#### REQ-094 — Approvals and slash commands

- **Basic Flow:** The Claude server shall log at INFO each approved action and each slash command.

## 4. Configuration

#### REQ-101 — Default and local values

- **Basic Flow:** The Claude server shall have two configuration files: the default values, which come with the code, and the local values of the machine. A local value replaces the default value of the same key. The owner can edit the local file by hand.

#### REQ-103 — Changes go to the local file

- **Trigger:** A menu or the configuration API changes a value.
- **Basic Flow:** The system shall write the value only into the local file and keep the comments of that file.

#### REQ-105 — Local values after an update

- **Trigger:** A container starts with new code.
- **Basic Flow:** The system shall keep the local values. A key that is new in the default values gets its default value.
- **Exception Flow:** A local value has a key that the default values do not have → the system logs a WARNING and does not use the value.

#### REQ-104 — Secrets

- **Basic Flow:** The Claude server shall keep no secrets in the configuration files. The files give the names of vault entries. The server shall get each secret only from its vault, VAULT, with no fallback.

#### REQ-106 — Read the server configuration

- **Trigger:** The Agent Broker asks for the server configuration for a client.
- **Basic Flow:** The Claude server shall give all values, or one value.

#### REQ-107 — Set a server configuration value

- **Trigger:** The Agent Broker sets a server configuration value for a client.
- **Basic Flow:** The Claude server shall apply the value at once and save it to its configuration file.
- **Alternative Flow:**
  - The value applies only at restart ([DESIGN.md](DESIGN.md), section 8.3) → the Claude server saves it and answers "applies at restart".
  - The value is `claude.model` or `claude.effort` → the Claude server saves it as the default for new sessions. It does not change the process of an open session.

## 5. Claude sessions

#### REQ-151 — Agent API

- **Basic Flow:** The Claude server shall implement the agent API of the Agent Broker ([DESIGN.md](DESIGN.md), section 6.1). It shall listen only on `127.0.0.1`, port SERVER_PORT (38444), with no TLS and no authentication.

#### REQ-147 — Several sessions

- **Basic Flow:** The Claude server shall hold several Claude sessions. It shall run one command at a time in each session. It shall accept a new command for a session only in the state `idle` of that session. Several sessions shall work in parallel.

#### REQ-148 — Process of a session

- **Basic Flow:** The Claude server shall run one Claude Code process for each open session. It shall start the process when a stream names the session, or at the first command of the session.
- **Alternative Flow:** No stream names the session and no command runs for SESSION_CLOSE_GRACE (60 s) → the Claude server ends the process of the session.

#### REQ-149 — Workspace of a session

- **Trigger:** A client creates a session with a workspace.
- **Basic Flow:** The Claude server shall bind the session to the workspace folder under WORKSPACE_ROOT (`/workspaces`) for the whole life of the session. WORKSPACE_ROOT is a host folder that the container mounts. It must not be in the clone of the system, and it must not be a submodule.
- **Alternative Flow:** The folder does not exist and the request has `force` → the Claude server creates the folder.
- **Exception Flow:**
  - The folder does not exist and the request has no `force` → the Claude server answers `404` `workspace_not_found`.
  - The path resolves outside WORKSPACE_ROOT (`/workspaces`) → the Claude server answers `400`.

#### REQ-150 — Client of a session

- **Basic Flow:** The Claude server shall store these values in the tag of the Claude session: the client ID, the session ID of the agent API, the creation time, the model and the effort. A tag without model and effort is valid. It shall list all Claude sessions of all workspaces. A session with no tag has the client `null`. The Claude server shall keep no file of its own for the sessions.

#### REQ-154 — Stable session ID

- **Basic Flow:** The Claude server shall make the session ID of the agent API itself when it creates a session. This ID is not a Claude session ID. The Claude server shall keep it for the whole life of the session. This applies also when `/clear` or a failed resume gives a new Claude session ID (REQ-111, REQ-137).

#### REQ-155 — Delete a session

- **Trigger:** A client deletes a session.
- **Basic Flow:** The Claude server shall end the open process of the session and remove each stored Claude chat with the tag of the session.

#### REQ-111 — Resume at the start of a process

- **Trigger:** The Claude Code process of a session starts.
- **Basic Flow:** The Claude server shall resume the Claude session.
- **Exception Flow:** The resume fails → the Claude server starts a new Claude session, sends a notice and logs a WARNING. If a command was open, the Claude server sends the command to the new Claude session. The Claude server clears the tag of the old Claude session. The client continues to use the same session ID (REQ-154).

#### REQ-114 — Model and effort

- **Basic Flow:** The Claude server shall start the process of a session with the model and the effort of the tag of the session. If the tag has no value, it shall use CLAUDE_MODEL (`opus`) and CLAUDE_EFFORT (`medium`).

#### REQ-115 — Mode of a command

- **Basic Flow:** The Claude server shall accept a command with the mode `voice` or `text`. A command without a mode is a `text` command.
- **Alternative Flow:** A voice command comes → the Claude server puts VOICE_MODE_PREFIX before the text of the command.

#### REQ-117 — Clarifying questions

- **Basic Flow:** The Claude server shall make Claude ask clarifying questions in the reply text. The user answers with the next command.

#### REQ-118 — No time limit

- **Basic Flow:** The Claude server shall give a command no time limit while Claude sends events.

#### REQ-119 — Status

- **Pre-condition:** Claude works.
- **Trigger:** The status text changes.
- **Basic Flow:** The Claude server shall send a status. The text names the tool action, or gives the first STATUS_WORDS (6) words of the current text block.

#### REQ-120 — Lifecycle notices

- **Trigger:** A Claude session starts, resumes, is new, stops, crashes or is interrupted.
- **Basic Flow:** The Claude server shall send a notice of kind `lifecycle` on the session stream of that session.

#### REQ-121 — Git push

- **Trigger:** Claude uses git in a workspace.
- **Basic Flow:** The system shall give git the GitHub token from the vault entry CLAUDE_GIT_CREDENTIALS. The log shall show only the entry name.

#### REQ-122 — Claude login

- **Basic Flow:** The Claude server shall log in to Claude with the long-lived token from the vault.

#### REQ-123 — No token check

- **Basic Flow:** The system shall not check the validity of tokens. A failure shows when a token is used.

## 6. Permissions

#### REQ-124 — Permission mode

- **Basic Flow:** The Claude server shall run Claude in the permission mode PERMISSION_MODE (`auto`).

#### REQ-125 — Approve each prompt

- **Trigger:** Claude asks for a permission.
- **Basic Flow:** The Claude server shall allow the action and log it. A client never sees a permission prompt.

## 7. Command results

#### REQ-126 — Command results

- **Trigger:** A command ends, or a result comes from Claude Code.
- **Basic Flow:** When a command ends with success, the Claude server shall send a reply with the command ID, the message and the language.
- **Alternative Flow:**
  - The command is interrupted → the Claude server sends a notice of kind `lifecycle`.
  - A result comes and no command is open → the Claude server logs the result and does not send it to the clients.
- **Exception Flow:**
  - The command ends with an error result → the Claude server sends a notice of kind `command_failed` with the error text. It does not wait and does not retry. Examples: usage limit, spend limit, login expired, low credit, context too long.
  - Claude reports an authentication failure → the Claude server sends a `command_failed` notice with the text "Claude login expired".
  - Claude Code ends while a command is open → the Claude server sends a `command_failed` notice for the command.

## 8. Slash commands

#### REQ-132 — Slash commands

- **Trigger:** A command text starts with `/name args` or `/claude name args`.
- **Basic Flow:**
  1. The Claude server shall treat the text as a slash command and remove the prefix `/claude`.
  2. The Claude server shall send the slash command to Claude Code without VOICE_MODE_PREFIX, in each mode.
  3. When the slash command ends, the Claude server shall reply with the output of the command in English, or "Done." if there is no output.
- **Alternative Flow:** The Claude server has no list of the slash command names of the session → it sends each slash command.
- **Exception Flow:** The session does not know the name of the slash command → the Claude server does not send it and replies "Unknown command /name".

#### REQ-136 — Keep the model and the effort

- **Trigger:** Claude Code confirms a change by `/model` or `/effort`.
- **Basic Flow:** The Claude server shall save the value in the tag of that session and as CLAUDE_MODEL (`opus`) or CLAUDE_EFFORT (`medium`). No other session changes.

#### REQ-137 — New session after /clear

- **Trigger:** `/clear` starts a new Claude session.
- **Basic Flow:** The Claude server shall write the tag of the session into the new Claude session (REQ-150). It shall clear the tag of the old Claude session. It shall not delete the old Claude session. The session ID of the agent API does not change (REQ-154).

## Default values

| Name | Default | Unit | Configuration key | Meaning |
| --- | --- | --- | --- | --- |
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
