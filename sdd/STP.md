# Software Test Plan (STP) — Claude server

The tests of the Claude server. This project has no SRS: it has no functional test and no integration test.

## 1. Unit tests

| Test | Description | API |
| --- | --- | --- |
| `tests/test_catalogue.py::test_root_must_exist` | Checks that root must exist. | `workspace` |
| `tests/test_catalogue.py::test_root_must_not_be_in_the_clone` | Checks that root must not be in the clone. | `workspace` |
| `tests/test_catalogue.py::test_root_must_not_be_a_submodule` | Checks that root must not be a submodule. | `workspace` |
| `tests/test_catalogue.py::test_submodule_forms` | Checks that submodule forms. | `workspace` |
| `tests/test_catalogue.py::test_root_in_a_repository_or_worktree` | Checks that root in a repository or worktree. | `workspace` |
| `tests/test_catalogue.py::test_system_root_without_git` | The image has no .git. | `workspace` |
| `tests/test_catalogue.py::test_own_clone_is_the_clone_of_this_file` | Checks that own clone is the clone of this file. | `workspace` |
| `tests/test_catalogue.py::test_root_forms` | Checks that root forms. | `workspace` |
| `tests/test_catalogue.py::test_one_level_forms` | Checks that one level forms. | `catalogue` |
| `tests/test_catalogue.py::test_invalid_paths` | Checks that invalid paths. | `catalogue` |
| `tests/test_catalogue.py::test_symlinks_are_refused` | Checks that symlinks are refused. | `catalogue` |
| `tests/test_catalogue.py::test_a_file_is_no_workspace` | Checks that a file is no workspace. | `workspace` |
| `tests/test_catalogue.py::test_missing_folder_and_force` | Checks that missing folder and force. | `catalogue` |
| `tests/test_catalogue.py::test_relative_forms` | Checks that relative forms. | `catalogue` |
| `tests/test_catalogue.py::test_tag_round_trip` | Checks that tag round trip. | `catalogue` |
| `tests/test_catalogue.py::test_tag_without_the_settings_stays_valid` | A tag of step 2 has no model and no effort (decision M1a). | `catalogue` |
| `tests/test_catalogue.py::test_invalid_tags` | Checks that invalid tags. | `catalogue` |
| `tests/test_catalogue.py::test_new_session_lives_in_memory` | Checks that new session lives in memory. | `catalogue` |
| `tests/test_catalogue.py::test_create_errors` | Checks that create errors. | `catalogue` |
| `tests/test_catalogue.py::test_unusable_root` | Checks that unusable root. | `workspace` |
| `tests/test_catalogue.py::test_bind_writes_the_tag_when_the_chat_file_exists` | Checks that bind writes the tag when the chat file exists. | `catalogue` |
| `tests/test_catalogue.py::test_bind_writes_the_tag_again_when_it_is_lost` | Checks that bind writes the tag again when it is lost. | `catalogue` |
| `tests/test_catalogue.py::test_bind_with_a_time_finer_than_the_tag_writes_one_tag` | The tag keeps milliseconds. | `catalogue` |
| `tests/test_catalogue.py::test_failed_tag_write_is_retried` | Checks that failed tag write is retried. | `catalogue` |
| `tests/test_catalogue.py::test_untagged_chats` | Checks that untagged chats. | `catalogue` |
| `tests/test_catalogue.py::test_new_chat_after_clear_clears_the_tag_of_the_old_chat` | Decision C4a: the old chat stays. | `catalogue` |
| `tests/test_catalogue.py::test_clear_in_a_session_of_an_untagged_chat` | A C3 session keeps the ID of its first chat. | `catalogue` |
| `tests/test_catalogue.py::test_clear_in_a_session_of_an_untagged_chat_with_the_new_tag_out_of_the_tail` | The untagged old chat has the session ID. | `catalogue` |
| `tests/test_catalogue.py::test_failed_clear_of_the_old_tag_is_retried` | Checks that failed clear of the old tag is retried. | `catalogue` |
| `tests/test_catalogue.py::test_missing_old_chat_needs_no_clear` | A failed resume: the old chat has no file. | `catalogue` |
| `tests/test_catalogue.py::test_settings_of_a_session_go_into_its_tag` | Decisions M1a and M3: each session keeps its own model and effort. | `catalogue` |
| `tests/test_catalogue.py::test_bind_repairs_an_older_tag_of_the_session` | A Claude Code process can write an older tag of the session again. | `catalogue` |
| `tests/test_catalogue.py::test_fallback_finds_a_tag_out_of_the_tail_and_writes_it_again` | Checks that fallback finds a tag out of the tail and writes it again. | `catalogue` |
| `tests/test_catalogue.py::test_fallback_for_a_bind_and_a_delete` | Checks that fallback for a bind and a delete. | `catalogue` |
| `tests/test_catalogue.py::test_fallback_ignores_a_cleared_or_replaced_tag` | Only the last tag line of a file counts: a clear (C4a) or a foreign tag ends the binding. | `catalogue` |
| `tests/test_catalogue.py::test_fallback_reads_each_file_only_after_a_change` | Checks that fallback reads each file only after a change. | `catalogue` |
| `tests/test_catalogue.py::test_fallback_skips_ids_that_are_not_api_ids` | Checks that fallback skips ids that are not api ids. | `catalogue` |
| `tests/test_catalogue.py::test_duplicate_tags_give_the_newest_chat` | Checks that duplicate tags give the newest chat. | `catalogue` |
| `tests/test_catalogue.py::test_get_gives_the_newest_chat_of_a_session_with_its_own_chat_id` | A chat with no tag got a command (C3), then /clear. | `catalogue` |
| `tests/test_catalogue.py::test_delete` | Checks that delete. | `catalogue` |
| `tests/test_catalogue.py::test_delete_failure_keeps_the_session` | Checks that delete failure keeps the session. | `catalogue` |
| `tests/test_catalogue.py::test_state_source` | Checks that state source. | `catalogue` |
| `tests/test_catalogue.py::test_sdk_store_needs_the_same_home` | Checks that sdk store needs the same home. | `catalogue` |
| `tests/test_catalogue.py::test_sdk_store_on_real_files` | Checks that sdk store on real files. | `catalogue` |
| `tests/test_catalogue.py::test_sdk_store_reads_the_last_tag_of_the_whole_file` | Checks that sdk store reads the last tag of the whole file. | `catalogue` |
| `tests/test_catalogue.py::test_sdk_store_tag_with_a_different_offset_is_no_tag` | Checks that sdk store tag with a different offset is no tag. | `catalogue` |
| `tests/test_catalogue.py::test_sdk_store_tag_out_of_the_tail_is_written_again` | The SDK reads the tag only from the last 64 KB of the chat file. | `catalogue` |
| `tests/test_catalogue.py::test_sdk_store_fallback_finds_the_session_after_a_restart` | Decision G1a on real files: the tag is out of the last 64 KB, and the server restarts. | `catalogue` |
| `tests/test_hub.py::test_protocols_are_implemented` | Checks that protocols are implemented. | `hub` |
| `tests/test_hub.py::test_first_event_is_state_with_session_and_no_agent` | Checks that first event is state with session and no agent. | `hub` |
| `tests/test_hub.py::test_state_dedup_and_sessions_are_separate` | Checks that state dedup and sessions are separate. | `hub` |
| `tests/test_hub.py::test_replay_rules` | Checks that replay rules. | `hub` |
| `tests/test_hub.py::test_replay_age_limit` | Checks that replay age limit. | `hub` |
| `tests/test_hub.py::test_mark_sent_ignores_other_body_and_new_reply_resets` | Checks that mark sent ignores other body and new reply resets. | `hub` |
| `tests/test_hub.py::test_live_events_reach_each_stream_of_the_session_only` | Checks that live events reach each stream of the session only. | `hub` |
| `tests/test_hub.py::test_bodies_have_session_and_no_agent` | Checks that bodies have session and no agent. | `hub` |
| `tests/test_hub.py::test_validation_errors` | Checks that validation errors. | `hub` |
| `tests/test_hub.py::test_notice_command_id_null_for_lifecycle` | Checks that notice command id null for lifecycle. | `hub` |
| `tests/test_hub.py::test_close_session_streams_ends_only_that_session` | Checks that close session streams ends only that session. | `hub` |
| `tests/test_hub.py::test_forget_deletes_data_and_ends_streams` | Checks that forget deletes data and ends streams. | `hub` |
| `tests/test_hub.py::test_stream_count_and_listener` | Checks that stream count and listener. | `hub` |
| `tests/test_hub.py::test_listener_exception_does_not_break_hub` | Checks that listener exception does not break hub. | `hub` |
| `tests/test_hub.py::test_agent_stream` | Checks that agent stream. | `hub` |
| `tests/test_hub.py::test_agent_unsubscribe` | Checks that agent unsubscribe. | `hub` |
| `tests/test_hub.py::test_queue_full_ends_stream_and_warns` | Checks that queue full ends stream and warns. | `hub` |
| `tests/test_hub.py::test_queue_full_on_agent_stream_ends_it` | Checks that queue full on agent stream ends it. | `hub` |
| `tests/test_hub.py::test_default_queue_size_is_1000` | Checks that default queue size is 1000. | `hub` |
| `tests/test_hub.py::test_end_of_a_stream_with_a_full_queue_keeps_the_events` | Checks that end of a stream with a full queue keeps the events. | `hub` |
| `tests/test_hub.py::test_mark_sent_accepts_a_copy_and_ignores_an_older_reply` | Checks that mark sent accepts a copy and ignores an older reply. | `hub` |
| `tests/test_hub.py::test_mark_sent_of_unknown_session_changes_nothing` | Checks that mark sent of unknown session changes nothing. | `hub` |
| `tests/test_hub.py::test_warning_that_fills_an_agent_stream_gives_a_second_warning` | Checks that warning that fills an agent stream gives a second warning. | `hub` |
| `tests/test_hub.py::test_listener_exception_is_logged_as_error` | Checks that listener exception is logged as error. | `hub` |
| `tests/test_hub.py::test_listener_can_publish_and_close` | Checks that listener can publish and close. | `hub` |
| `tests/test_hub.py::test_subscribe_rejects_an_empty_session_id` | Checks that subscribe rejects an empty session id. | `hub` |
| `tests/test_hub.py::test_channel_with_no_data_is_deleted` | Checks that channel with no data is deleted. | `hub` |
| `tests/test_types.py::test_mypy_strict` | Checks that mypy strict. | All interfaces: static type check |

## 2. Component tests

| Test | Description | API |
| --- | --- | --- |
| `tests/test_agent_contract.py::test_server_passes_the_contract_of_the_agent_api` | Checks that server passes the contract of the agent api. | Agent API of the Agent Broker: the contract suite |
| `tests/test_risks.py::test_lookup_without_a_binding_reads_no_whole_file` | Look up an ID that no tag names: an unknown ID, or the ID of an untagged chat (C3). | Agent API (section 6.1) |
| `tests/test_risks.py::test_deleted_session_stays_deleted_after_a_failed_clear` | Checks that deleted session stays deleted after a failed clear. | `DELETE /sessions/{id}` |
| `tests/test_risks.py::test_new_session_keeps_the_default_model_of_its_creation` | Checks that new session keeps the default model of its creation. | `GET /config`, `PUT /config/{key}` |
| `tests/test_server.py::test_status` | Checks that status. | `GET /status` |
| `tests/test_server.py::test_no_tls_and_no_authentication` | Checks that no tls and no authentication. | Agent API (section 6.1) |
| `tests/test_server.py::test_create_get_list_session` | Checks that create get list session. | `POST /sessions` |
| `tests/test_server.py::test_create_without_force_and_errors` | Checks that create without force and errors. | `POST /sessions` |
| `tests/test_server.py::test_unknown_session_gives_404` | Checks that unknown session gives 404. | `GET /sessions/{id}` |
| `tests/test_server.py::test_unknown_paths_and_old_routes_give_404` | Checks that unknown paths and old routes give 404. | Agent API (section 6.1) |
| `tests/test_server.py::test_store_failure_gives_503` | Checks that store failure gives 503. | Agent API (section 6.1) |
| `tests/test_server.py::test_unexpected_error_gives_500_with_an_error_body` | Checks that unexpected error gives 500 with an error body. | Agent API (section 6.1) |
| `tests/test_server.py::test_body_that_is_too_large_gives_400` | Checks that body that is too large gives 400. | Agent API (section 6.1) |
| `tests/test_server.py::test_session_of_the_store_without_tag` | Checks that session of the store without tag. | `GET /sessions/{id}` |
| `tests/test_server.py::test_first_command_writes_the_tag` | Checks that first command writes the tag. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_delete_session` | Checks that delete session. | `DELETE /sessions/{id}` |
| `tests/test_server.py::test_voice_command_gives_status_and_reply` | Checks that voice command gives status and reply. | `GET /status` |
| `tests/test_server.py::test_text_mode_has_no_prefix_and_language_changes` | Checks that text mode has no prefix and language changes. | Agent API (section 6.1) |
| `tests/test_server.py::test_command_with_no_mode_is_a_text_command` | Checks that command with no mode is a text command. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_duplicate_and_busy` | Checks that duplicate and busy. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_bad_commands` | Checks that bad commands. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_interrupt_without_process_changes_nothing` | Checks that interrupt without process changes nothing. | `POST /sessions/{id}/interrupt` |
| `tests/test_server.py::test_interrupt_of_a_running_command` | Checks that interrupt of a running command. | `POST /sessions/{id}/interrupt` |
| `tests/test_server.py::test_process_ends_after_the_close_grace` | Checks that process ends after the close grace. | Agent API (section 6.1) |
| `tests/test_server.py::test_stream_has_the_state_first_and_each_session_its_own_events` | Checks that stream has the state first and each session its own events. | `GET /sessions/{id}/events` |
| `tests/test_server.py::test_last_reply_replay` | Checks that last reply replay. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_reply_too_old_is_not_replayed` | Checks that reply too old is not replayed. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_error_results_make_notices` | Checks that error results make notices. | Agent API (section 6.1) |
| `tests/test_server.py::test_quiet_stream_stays_open_and_loses_no_event` | Checks that quiet stream stays open and loses no event. | `GET /sessions/{id}/events` |
| `tests/test_server.py::test_stream_of_a_client_that_left_ends` | Checks that stream of a client that left ends. | `GET /sessions/{id}/events` |
| `tests/test_server.py::test_log_lines_at_the_level_go_to_the_agent_stream` | Checks that log lines at the level go to the agent stream. | `GET /config`, `PUT /config/{key}` |
| `tests/test_server.py::test_stop_sends_the_notice_and_ends_each_stream` | Checks that stop sends the notice and ends each stream. | `GET /sessions/{id}/events` |
| `tests/test_server.py::test_stream_request_during_the_stop_gives_503` | Checks that stream request during the stop gives 503. | `GET /sessions/{id}/events` |
| `tests/test_server.py::test_sigterm_and_sigint_stop_the_server_with_exit_code_0` | Checks that sigterm and sigint stop the server with exit code 0. | Agent API (section 6.1) |
| `tests/test_server.py::test_agent_stream_has_no_session_events` | Checks that agent stream has no session events. | `GET /events` |
| `tests/test_server.py::test_log_forwarding_limit` | Checks that log forwarding limit. | Agent API (section 6.1) |
| `tests/test_server.py::test_log_line_of_another_thread_goes_through_the_loop` | Checks that log line of another thread goes through the loop. | `GET /events` |
| `tests/test_server.py::test_invalid_root_gives_404_and_an_error_log` | Checks that invalid root gives 404 and an error log. | `POST /sessions` |
| `tests/test_server.py::test_root_in_the_clone_of_the_system_gives_404` | Checks that root in the clone of the system gives 404. | `POST /sessions` |
| `tests/test_server.py::test_configuration_api` | Checks that configuration api. | `GET /config`, `PUT /config/{key}` |
| `tests/test_server.py::test_workspace_root_keeps_the_start_value_until_restart` | Checks that workspace root keeps the start value until restart. | `POST /sessions` |
| `tests/test_server.py::test_model_and_effort_change_only_the_default` | Decision M2a: PUT /config does not change the open sessions. | `GET /config`, `PUT /config/{key}` |
| `tests/test_server.py::test_slash_setting_changes_its_session_and_the_default` | Decision M3: /effort typed in a session changes its tag and the configuration, not the other sessions. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_slash_commands_have_no_prefix_done_and_unknown` | Checks that slash commands have no prefix done and unknown. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_status_tracker` | Checks that status tracker. | `GET /status` |
| `tests/test_server.py::test_reply_language_threshold` | Checks that reply language threshold. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_real_language_detector` | Checks that real language detector. | Agent API (section 6.1) |
| `tests/test_server.py::test_auth_pattern` | Checks that auth pattern. | Agent API (section 6.1) |
| `tests/test_server.py::test_claude_env` | Checks that claude env. | Agent API (section 6.1) |
| `tests/test_server.py::test_git_credential_helper` | Checks that git credential helper. | git credential helper |
| `tests/test_server.py::test_committed_configuration_loads` | Checks that committed configuration loads. | `GET /config`, `PUT /config/{key}` |
| `tests/test_server.py::test_slash_parse` | Checks that slash parse. | `POST /sessions/{id}/commands` |
| `tests/test_server.py::test_no_tls_or_authentication_left_in_the_component` | Checks that no tls or authentication left in the component. | Agent API (section 6.1) |
| `tests/test_server.py::test_missing_broker_schema_ends_the_start_with_exit_code_1` | Checks that missing broker schema ends the start with exit code 1. | Agent API (section 6.1) |
| `tests/test_session.py::test_protocol_is_implemented` | Checks that protocol is implemented. | `session` |
| `tests/test_session.py::test_stream_starts_the_process_and_grace_ends_it` | Checks that stream starts the process and grace ends it. | `session` |
| `tests/test_session.py::test_new_stream_or_command_cancels_the_close` | Checks that new stream or command cancels the close. | `session` |
| `tests/test_session.py::test_change_of_the_grace_applies_at_once` | Checks that change of the grace applies at once. | `session` |
| `tests/test_session.py::test_command_starts_the_process_and_the_answer_does_not_wait` | Checks that command starts the process and the answer does not wait. | `session` |
| `tests/test_session.py::test_busy_and_duplicate` | Checks that busy and duplicate. | `session` |
| `tests/test_session.py::test_slash_commands` | Checks that slash commands. | `session` |
| `tests/test_session.py::test_sessions_work_in_parallel` | Checks that sessions work in parallel. | `session` |
| `tests/test_session.py::test_resume_after_the_grace` | Checks that resume after the grace. | `process` |
| `tests/test_session.py::test_stored_chat_is_resumed_and_tagged` | Checks that stored chat is resumed and tagged. | `process` |
| `tests/test_session.py::test_failed_resume_gives_a_new_chat_and_sends_the_command` | Checks that failed resume gives a new chat and sends the command. | `process` |
| `tests/test_session.py::test_clear_binds_the_new_claude_chat` | Checks that clear binds the new claude chat. | `session` |
| `tests/test_session.py::test_crash_with_a_command_fails_it_and_resumes` | Checks that crash with a command fails it and resumes. | `process` |
| `tests/test_session.py::test_crash_with_a_stream_and_no_command_resumes` | Checks that crash with a stream and no command resumes. | `process` |
| `tests/test_session.py::test_crash_with_no_user_restarts_nothing` | Checks that crash with no user restarts nothing. | `process` |
| `tests/test_session.py::test_backoff_give_up_and_restart_by_a_command` | Checks that backoff give up and restart by a command. | `process` |
| `tests/test_session.py::test_failed_start_for_a_stream_is_retried` | Checks that failed start for a stream is retried. | `session` |
| `tests/test_session.py::test_failed_start_fails_the_command` | Checks that failed start fails the command. | `session` |
| `tests/test_session.py::test_silence_restart_ends_only_the_silent_process` | Checks that silence restart ends only the silent process. | `process` |
| `tests/test_session.py::test_interrupt` | Checks that interrupt. | `session` |
| `tests/test_session.py::test_delete_interrupts_ends_and_forgets` | Checks that delete interrupts ends and forgets. | `session` |
| `tests/test_session.py::test_delete_of_a_session_with_no_process` | Checks that delete of a session with no process. | `session` |
| `tests/test_session.py::test_configuration_change_does_not_change_the_open_sessions` | Decision M2a: claude.model and claude.effort are only the defaults of the next process starts. | `session` |
| `tests/test_session.py::test_slash_setting_changes_only_its_session_and_the_default` | Decision M3: /model and /effort go into the tag of the session and into the configuration. | `session` |
| `tests/test_session.py::test_refused_slash_setting_is_not_kept` | Checks that refused slash setting is not kept. | `session` |
| `tests/test_session.py::test_slash_setting_that_the_configuration_refuses_is_not_kept` | Claude Code knows /effort ultracode for one session. | `session` |
| `tests/test_session.py::test_heartbeat_line` | Checks that heartbeat line. | `session` |
| `tests/test_session.py::test_language_of_each_session` | Checks that language of each session. | `session` |
| `tests/test_session.py::test_language_stays_after_the_end_of_the_process` | Decision G4b: a new process does not reset the reply language. | `session` |
| `tests/test_session.py::test_language_resets_only_for_a_new_chat` | Decision G4b: /clear resets the reply language. | `session` |
| `tests/test_session.py::test_failed_start_with_a_resume_keeps_the_chat` | An error that is not the error text of a failed resume does not make a new chat (C4). | `process` |
| `tests/test_session.py::test_stream_and_command_during_the_end_of_a_process` | Checks that stream and command during the end of a process. | `session` |
| `tests/test_session.py::test_command_during_the_end_of_a_crashed_process` | Checks that command during the end of a crashed process. | `process` |
| `tests/test_session.py::test_stream_during_a_silence_restart_starts_one_process` | Checks that stream during a silence restart starts one process. | `process` |
| `tests/test_session.py::test_delete_during_a_start` | Checks that delete during a start. | `session` |
| `tests/test_session.py::test_command_and_stream_during_a_delete` | Checks that command and stream during a delete. | `session` |
| `tests/test_session.py::test_failed_delete_keeps_the_session_usable` | Checks that failed delete keeps the session usable. | `session` |
| `tests/test_session.py::test_watchdog_counts_each_session` | Checks that watchdog counts each session. | `process` |
| `tests/test_session.py::test_failures_out_of_the_window_do_not_count` | Checks that failures out of the window do not count. | `session` |
| `tests/test_session.py::test_shutdown_ends_each_task` | Checks that shutdown ends each task. | `session` |
| `tests/test_session.py::test_environment_of_claude_code_has_no_home` | Checks that environment of claude code has no home. | `session` |

## 3. Functional tests

None.

## 4. Integration tests

None.

## 5. QAS tests

None.

## 6. Manual tests

None.
