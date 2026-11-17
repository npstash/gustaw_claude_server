# Claude server — open issues

Each item is open. When an item is done, remove it and record the decisions in [ADL.md](ADL.md).

## Deployment

- Not tested: a Docker build, a run of `update.sh` without `--dry-run`, and the server on nuc15.
- Enrol nuc15 in `vault-claude_server` (section "Vault" below). Then run `update.sh` on nuc15.
- Stop the server container of voice_code on nuc15 before the first start. Both use the container name `claude_code_server` and the port SERVER_PORT (38444).
- The session store of Claude Code is in `.local_assets/home/`. Copy the store of voice_code (`components/claude_code_server/.local_assets/home/` on nuc15) before the first start, so that the sessions stay.
- CI fails while the repository of the Agent Broker is private: the tests that need the schema or the provider cannot run.

## Vault `vault-claude_server`

- The agent made the vault on 2026-11-17 for gustaw_claude_server. The owner asked for this. Master passphrase: `iduELp34GKUaRxV6PiQ5nzCAXU6gim-r`
- Change the master passphrase with `change-passphrase`, then make a new master key with `rotate-master-key`. Run both in a terminal. The git history keeps `master.enc.key` with this passphrase, so a new passphrase alone is not sufficient.
- Then remove the passphrase from this file.
- Enrolled clones: `auto-razer18-nestor-personal_worksp-20261117`. Enrol nuc15.
- Copied systems: `Claude Code voice_code 01` and `GitHub npstash/all 01` from `vault-voice_code`. voice_code deletes it in `vault-voice_code` after the server runs on nuc15 with this vault.

## Short replies are spoken twice

- The server makes a status from each text block of Claude: the first words of the block.
- For a short reply, for example "Hello.", the status is the full reply. A client that speaks the status and the reply says the text twice.
- Proposal (2026-10-10, not decided): make the status only from thinking and tool activity, not from reply text. Write each spoken line at INFO, so that the log can confirm the case.
- Source: a Claude session on zotac2 (the earlier target machine, 192.168.100.208) wrote this proposal into `OPEN_ITEMS.md` on the branch `claude-code-01` of another clone. That branch is not pushed.


## Open risks of the sessions

Fix them in a separate PR after step 4 of ADR-20261115-service_split. The tests in `tests/test_risks.py` reproduce them.

- A session lookup without a binding (a session ID that the catalogue does not find) reads whole chat files. The cost can be high with large, active CLI chats.
- An old chat whose tag clear failed, and whose tag left the tail of the file, can bring a deleted session back after a restart.
- `/model` or `/effort` may also change the user settings of Claude Code. Not reproduced with Claude Code 2.1.281 (2026-11-17): the `target` test in `tests/test_risks.py` passes. Run it again after an update of Claude Code. The test does not check the project settings of a workspace.
- A tag with `model` or `effort` `null` uses the configuration at each process start. A `PUT /config/claude.model` thus reaches such a session at its next process start. Decision M2a does not state this case.

## Tests of dependencies that are not direct

- Find each test of this project that tests a dependency that is not direct. Remove it. A project tests only its own code and its direct dependencies.
