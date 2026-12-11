"""The contract suite of the agent API from the Agent Broker, run against this server with a fake Claude Code."""
from __future__ import annotations

import asyncio
from pathlib import Path

import pytest
from gustaw_agent_broker_client.contract import run_contract
from maya_auth import CredentialStore

from gustaw_claude_server import workspace as workspace_module

from helpers import Harness


@pytest.fixture(autouse=True)
def own_clone(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    """The clone of the system is a folder of the test, so that the workspace root is not in it."""
    clone = tmp_path / "system-clone"
    clone.mkdir()
    monkeypatch.setattr(workspace_module, "OWN_CLONE", clone)


def test_server_passes_the_contract_of_the_agent_api(tmp_path: Path, credential_store: CredentialStore) -> None:
    async def scenario() -> dict[str, str]:
        async with Harness(tmp_path, credential_store) as harness:
            return await run_contract(harness.url, "contract")

    failed = asyncio.run(scenario())
    assert failed == {}, failed
