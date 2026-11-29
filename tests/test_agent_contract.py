"""The contract suite of the agent API from the Agent Broker, run against this server with a fake Claude Code."""
from __future__ import annotations

import asyncio
import importlib
import sys
from collections.abc import Awaitable, Callable
from pathlib import Path

import pytest

from gustaw_claude_server import dependencies, settings
from gustaw_claude_server import workspace as workspace_module

from helpers import Harness

RunContract = Callable[[str, str], Awaitable[dict[str, str]]]


def load_contract() -> RunContract:
    """The function run_contract of the client library of the Agent Broker. If the clone is missing, run setup.sh."""
    try:
        broker = dependencies.find("gustaw_agent_broker", settings.PROJECT)
    except dependencies.DependencyError as exc:
        raise RuntimeError(f"the Agent Broker is not found: run setup.sh ({exc})") from None
    src = str(broker / "components" / "client" / "src")
    if src not in sys.path:
        sys.path.insert(0, src)
    module = importlib.import_module("gustaw_agent_broker_client.contract")
    run_contract: RunContract = getattr(module, "run_contract")
    return run_contract


@pytest.fixture(autouse=True)
def own_clone(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    """The clone of the system is a folder of the test, so that the workspace root is not in it."""
    clone = tmp_path / "system-clone"
    clone.mkdir()
    monkeypatch.setattr(workspace_module, "OWN_CLONE", clone)


def test_server_passes_the_contract_of_the_agent_api(tmp_path: Path) -> None:
    run_contract = load_contract()

    async def scenario() -> dict[str, str]:
        async with Harness(tmp_path) as harness:
            return await run_contract(harness.url, "contract")

    failed = asyncio.run(scenario())
    assert failed == {}, failed
