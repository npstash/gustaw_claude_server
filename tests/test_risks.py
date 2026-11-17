"""Reproduction tests of the open risks of step 2 (sdd/TODO.md, "Open points of step 2").

Each test asserts the correct behaviour. It fails today, thus it has ``xfail(strict=True)``
(owner decision R1b). After a fix, the test passes and the strict mark fails the run. Then remove the mark.
"""
from __future__ import annotations

import uuid
from pathlib import Path

import pytest

from claude_code_server import workspace as workspace_module
from claude_code_server.catalogue import Catalogue, ChatStoreError, decode_tag

from fake_store import T0, FakeChatStore
from test_session import Rig, run, settle



@pytest.fixture(autouse=True)
def own_clone(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """The clone of the system is a folder of the test, so that tmp_path is not in it."""
    (tmp_path / ".git").mkdir()
    clone = tmp_path / "system-clone"
    clone.mkdir()
    monkeypatch.setattr(workspace_module, "OWN_CLONE", clone)
    return clone


@pytest.fixture
def root(tmp_path: Path) -> Path:
    folder = tmp_path / "workspaces"
    folder.mkdir()
    return folder.resolve()


def make(store: FakeChatStore, root: Path) -> Catalogue:
    return Catalogue(store, root, now=lambda: T0)


@pytest.mark.xfail(strict=True, reason="risk: a lookup without a binding reads whole chat files; see sdd/TODO.md")
@pytest.mark.parametrize("known", [False, True], ids=["unknown-id", "untagged-chat"])
def test_lookup_without_a_binding_reads_no_whole_file(root: Path, known: bool) -> None:
    """Look up an ID that no tag names: an unknown ID, or the ID of an untagged chat (C3)."""
    store = FakeChatStore()
    chat = store.add(root)
    store.add(root)
    session_id = chat if known else str(uuid.uuid4())

    async def scenario() -> None:
        record = await make(store, root).get(session_id)
        assert (record.claude_session_id if record is not None else None) == (chat if known else None)
        assert store.file_reads == []

    run(scenario)


@pytest.mark.xfail(strict=True, reason="risk: an old chat with a failed tag clear brings a deleted session back; "
                                       "see sdd/TODO.md")
def test_deleted_session_stays_deleted_after_a_failed_clear(root: Path) -> None:
    store = FakeChatStore()

    async def scenario() -> None:
        first_run = make(store, root)
        record = await first_run.create("c", ".", False)
        old, new = store.add(root), store.add(root)
        await first_run.bind(record.id, old)
        store.clear_error = ChatStoreError("busy")
        await first_run.bind(record.id, new)                # the clear of the tag of the old chat fails
        store.clear_error = None
        store.push_out_tag(old)                             # the tag leaves the 64 KB tail of the old chat
        assert await make(store, root).delete(record.id)    # after a restart
        assert await make(store, root).get(record.id) is None   # after another restart

    run(scenario)


@pytest.mark.xfail(strict=True, reason="risk: a session without model in its tag follows the default of the "
                                       "configuration at each process start; see sdd/TODO.md")
def test_new_session_keeps_the_default_model_of_its_creation(root: Path) -> None:
    async def scenario() -> None:
        rig = Rig(root)
        sid = await rig.create()
        await rig.command(sid, "first")
        tag = decode_tag(rig.store.chats[rig.clients[0].session_id].tag)
        assert tag is not None and (tag.model, tag.effort) == ("opus", "medium")      # decision R2a
        await rig.timer.advance(61)                          # the grace ends the process
        assert rig.sessions.open_sessions() == 0
        rig.config["claude.model"], rig.config["claude.effort"] = "sonnet", "high"
        await rig.command(sid, "second")
        await settle()
        assert len(rig.clients) == 2
        assert (rig.clients[1].options.model, rig.clients[1].options.effort) == ("opus", "medium")
        await rig.sessions.shutdown()

    run(scenario)
