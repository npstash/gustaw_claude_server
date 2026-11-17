# Quality Attribute Scenarios — Claude server

Quality attribute scenarios in the ADD (SEI) format. Each scenario is measurable and testable. The artifacts are the components of [DESIGN.md](DESIGN.md). The IDs come from the QAS of voice_code. They do not change.

Values are uppercase names. Their defaults are in [Default values](#default-values), in [SRS.md](SRS.md#default-values), in [DESIGN.md](DESIGN.md#12-default-values), or in the design of the project that defines them.

---

## QAS-003 — Push of agent events

- **Quality attribute:** Performance (responsiveness of the status cues)
- **Source of stimulus:** Claude Code
- **Stimulus:** Reports a new activity, or ends a command.
- **Environment:** Normal operation. The Agent Broker has a stream of the session open.
- **Artifact:** Claude server: event hub and API
- **Response:** The Claude server sends the status or the reply on each stream of the session, without a request of the Agent Broker.
- **Response measure:** Time from the SDK event to the send on the stream ≤ EVENT_PUSH_MAX (0.5 s)
- **Related ADR:** —
- **Verification (test):** **MISSING:** a test that measures the time. `test_voice_command_gives_status_and_reply` checks only the events.

## QAS-004 — Command sent again

- **Quality attribute:** Reliability
- **Source of stimulus:** The Agent Broker, for a client
- **Stimulus:** Gets no answer and sends the same command again with the same ID.
- **Environment:** The network fails after the Claude server received the command.
- **Artifact:** Claude server: API and session
- **Response:** The Claude server runs the command one time in the session. It answers the second request with the status `duplicate`.
- **Response measure:** Number of runs of the command = 1
- **Related ADR:** [ADR-20261003-server_client_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261003-server_client_split.md)
- **Verification (test):** `test_duplicate_and_busy`

## QAS-005 — Claude Code ends

- **Quality attribute:** Availability
- **Source of stimulus:** Claude Code
- **Stimulus:** The process of an open session ends. The end after SESSION_CLOSE_GRACE (60 s) does not count.
- **Environment:** Normal operation, with or without an open command.
- **Artifact:** Claude server: session and its watchdog
- **Response:** The server resumes the session after each value of CLAUDE_RESTART_BACKOFF (1, 5, 30 s) in turn. After more than CLAUDE_MAX_RESTARTS (3) failures in CLAUDE_RESTART_WINDOW (10 min), it stops the retries, logs an ERROR and sends a notice. The limit counts the failures of each session separately.
- **Response measure:** First resume after the first value of CLAUDE_RESTART_BACKOFF (1, 5, 30 s). No retry after the limit.
- **Related ADR:** —
- **Verification (test):** `test_crash_resumes_session_and_fails_open_command`, `test_repeated_crashes_stop_the_retries`, `test_failed_resume_starts_new_session_and_sends_the_command_again`

## QAS-006 — Silent command

- **Quality attribute:** Availability
- **Source of stimulus:** Claude Code
- **Stimulus:** Sends no event for SILENCE_RESTART (3600 s) while a command is open.
- **Environment:** A command is open.
- **Artifact:** Claude server: session and its watchdog
- **Response:** The server sends a notice of kind `command_dropped`, logs an ERROR and ends the process of that session. The other sessions continue. The server resumes the session as REQ-148 says. The dropped command is not sent again.
- **Response measure:** End of the process at SILENCE_RESTART (3600 s) after the last event. The dropped command runs 0 more times.
- **Related ADR:** —
- **Verification (test):** `test_silence_check_drops_command_and_restarts`

## QAS-007 — Stream lost

- **Quality attribute:** Availability
- **Source of stimulus:** The network, or a restart of the Agent Broker or of the Claude server
- **Stimulus:** The session stream breaks. The Agent Broker opens it again.
- **Environment:** Normal operation. A reply can be ready while no stream is open.
- **Artifact:** Claude server: event hub
- **Response:** At each new stream, the Claude server sends the state of the session. Then it sends the last reply one time, if it is not older than REPLY_REPLAY (600 s) and no stream got it. The [DESIGN of the Agent Broker](https://github.com/npstash/gustaw_agent_broker/blob/main/sdd/DESIGN.md), section 12, defines REPLY_REPLAY.
- **Response measure:** A reply not older than REPLY_REPLAY (600 s) goes out 1 time.
- **Related ADR:** [ADR-20261003-server_client_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261003-server_client_split.md)
- **Verification (test):** `test_last_reply_replay`, `test_reply_too_old_is_not_replayed`

## QAS-011 — Secrets

- **Quality attribute:** Security
- **Source of stimulus:** The system
- **Stimulus:** Uses a secret: a token or a password.
- **Environment:** Normal operation, all log levels.
- **Artifact:** Claude server: vault, git_credential, logs
- **Response:** The system gets the secret only from the vault. It does not write the secret to the repository, to a log or to a stream.
- **Response measure:** Secret values in the repository, the logs and the streams = 0
- **Related ADR:** —
- **Verification (test):** `test_git_credential_helper`. **MISSING:** a test that checks the log lines for secret values.

## QAS-012 — New client

- **Quality attribute:** Modifiability
- **Source of stimulus:** The owner
- **Stimulus:** Adds a new client, e.g. a phone app or a RAG client.
- **Environment:** Development.
- **Artifact:** Claude server
- **Response:** The new client uses the Agent Broker with its client library and its message schema. The Claude server does not change.
- **Response measure:** Changes in the Claude server = 0
- **Related ADR:** [ADR-20261003-server_client_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261003-server_client_split.md), [ADR-20261115-service_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261115-service_split.md)
- **Verification (test):** Review. The command-line mode of voice_code is a second client that needed no change of the server.

## QAS-013 — Tests without secrets

- **Quality attribute:** Testability
- **Source of stimulus:** CI
- **Stimulus:** Runs the tests of the server.
- **Environment:** GitHub Actions, without Claude Code and without secrets.
- **Artifact:** Claude server
- **Response:** The tests run against a fake SDK client, a fake session store and fake secrets.
- **Response measure:** Tests that need Claude Code or secrets in CI = 0
- **Related ADR:** [ADR-20261003-server_client_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261003-server_client_split.md)
- **Verification (test):** CI workflow `tests.yml`. The tests with the mark `target` do not run in CI (DESIGN.md, section 9.4).

## QAS-016 — Request from another machine

- **Quality attribute:** Security
- **Source of stimulus:** A program on another machine in the network
- **Stimulus:** Sends a request to the port SERVER_PORT (38444) of the target machine.
- **Environment:** The Claude server listens only on `127.0.0.1`, with no authentication (REQ-151). The Agent Broker authenticates the clients.
- **Artifact:** Claude server: API
- **Response:** The request does not reach the Claude server.
- **Response measure:** Requests from another machine that have an effect = 0
- **Related ADR:** [ADR-20261115-service_split](https://github.com/npstash/voice_code/blob/main/sdd/adr/ADR-20261115-service_split.md)
- **Verification (test):** **MISSING:** a test of the listen address.

---

## Scenario register

| ID | Attribute | Measure | ADR | Test |
| :-: | :-: | :-: | :-: | :-: |
| QAS-003 | Performance | ≤ EVENT_PUSH_MAX (0.5 s) | — | **MISSING** |
| QAS-004 | Reliability | 1 run | ADR-20261003-server_client_split | yes |
| QAS-005 | Availability | backoff, limit | — | yes |
| QAS-006 | Availability | end of the process at SILENCE_RESTART (3600 s) | — | yes |
| QAS-007 | Availability | 1 replay | ADR-20261003-server_client_split | yes |
| QAS-011 | Security | 0 secret values | — | partial |
| QAS-012 | Modifiability | 0 server changes | ADR-20261003-server_client_split, ADR-20261115-service_split | review |
| QAS-013 | Testability | 0 such tests in CI | ADR-20261003-server_client_split | yes |
| QAS-016 | Security | 0 effects | ADR-20261115-service_split | **MISSING** |

## Default values

| Name | Default | Unit | Configuration key | Meaning |
| --- | --- | --- | --- | --- |
| EVENT_PUSH_MAX | 0.5 | s | — | Maximum time from an SDK event to the receipt by the client |
| CLAUDE_RESTART_BACKOFF | 1, 5, 30 | s | `watchdog.claude_restart_backoff_s` | Waits before the resumes after a crash |
| CLAUDE_MAX_RESTARTS | 3 | — | `watchdog.claude_max_restarts` | Maximum failures of one session in CLAUDE_RESTART_WINDOW |
| CLAUDE_RESTART_WINDOW | 10 | min | — | Time window of CLAUDE_MAX_RESTARTS |
| SILENCE_RESTART | 3600 | s | `claude.silence_restart_s` | Time without SDK events that ends the process of a session |
