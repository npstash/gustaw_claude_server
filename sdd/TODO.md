# Claude server — open issues

Each item is open. When an item is done, remove it and record the decisions in [ADL.md](ADL.md).

## Deployment

- CI fails while the repository of the Agent Broker is private: the tests that need the schema or the provider cannot run.

## Vault `vault-gustaw_claude_server`

- Enrolled clones: `auto-razer18-nestor-personal_worksp-20261117`, `auto-nuc15-nestor-vaultclaude_serve-20261118`.
- Copied systems: the Claude token and the GitHub token from `vault-voice_code`. voice_code deletes them in `vault-voice_code` after the server runs on nuc15 with this vault.
- After the server runs on the target host with vaultkeeper: unenrol the clone `auto-nuc15-nestor-vaultclaude_serve-20261118` from the vault, and delete its key file (flow 7.6 of the design of gustaw_vaultkeeper).

## Short replies are spoken twice

- The server makes a status from each text block of Claude: the first words of the block.
- For a short reply, for example "Hello.", the status is the full reply. A client that speaks the status and the reply says the text twice.
- Proposal (2026-10-10, not decided): make the status only from thinking and tool activity, not from reply text. Write each spoken line at INFO, so that the log can confirm the case.
- Source: a Claude session on zotac2 (the earlier target machine, 192.168.100.208) wrote this proposal into `OPEN_ITEMS.md` on the branch `claude-code-01` of another clone. That branch is not pushed.

## Open risks of the sessions

Fix them in a separate PR after step 4 of ADR-20261115-service_split. The tests in `tests/test_risks.py` reproduce the first three.

- A session lookup without a binding (a session ID that the catalogue does not find) reads whole chat files. The cost can be high with large, active CLI chats.
- An old chat whose tag clear failed, and whose tag left the tail of the file, can bring a deleted session back after a restart.
- `/model` or `/effort` may also change the user settings of Claude Code. Not reproduced by hand with Claude Code 2.1.281 (2026-11-17). Check it by hand after an update of Claude Code: this project has no integration tests (README, "Tests").
- A tag with `model` or `effort` `null` uses the configuration at each process start. A `PUT /config/claude.model` thus reaches such a session at its next process start. Decision M2a does not state this case.

