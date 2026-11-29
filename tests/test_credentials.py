"""Tests of the sources of the secrets: the vault entries in local.yaml, vaultkeeper, the vault and the environment."""
from __future__ import annotations

import json
import re
import socket
import threading
from collections.abc import Iterator, Mapping
from pathlib import Path

import pytest

from gustaw_claude_server import app as app_module
from gustaw_claude_server import config as cfg
from gustaw_claude_server import dependencies, secrets_proxy, settings
from gustaw_claude_server.app import Server
from gustaw_claude_server.git_credential import git_token
from gustaw_claude_server.jsontypes import JsonObject
from doubles import FakeSecrets
from fake_store import FakeChatStore
from helpers import fake_detector

# The socket in the current folder, the test folder. A Unix socket path has a length limit: the path of tmp_path is too long.
SOCKET_NAME = "vaultkeeper.sock"
SOCKET = f"/proc/self/cwd/{SOCKET_NAME}"


class FakeVaultkeeper:
    """A fake daemon vaultkeeper on a Unix socket: one JSON line for each request, one JSON line for each response.

    ``systems`` maps a (vault, system) pair to its secrets. Each other pair gets the error not-granted.
    ``requests`` records each request.
    """

    def __init__(self, path: Path, systems: Mapping[tuple[str, str], Mapping[str, str]]):
        self.systems = dict(systems)
        self.requests: list[JsonObject] = []
        self._server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self._server.bind(str(path))
        self._server.listen()
        self._server.settimeout(5)
        self._thread = threading.Thread(target=self._serve, daemon=True)
        self._thread.start()

    def _serve(self) -> None:
        while True:
            try:
                conn, _ = self._server.accept()
            except OSError:
                return
            with conn, conn.makefile("rb") as lines:
                for line in lines:
                    request = json.loads(line)
                    if not isinstance(request, dict):
                        return
                    self.requests.append(request)
                    found = self.systems.get((str(request.get("vault")), str(request.get("system"))))
                    response: JsonObject = (
                        {"ok": True, "result": {"url": "", "authority_info": "", "secrets": dict(found)}}
                        if found is not None and request.get("op") == "get"
                        else {"ok": False, "error": "not-granted"})
                    conn.sendall(json.dumps(response).encode() + b"\n")

    def close(self) -> None:
        self._server.close()
        self._thread.join(timeout=5)


@pytest.fixture
def vaultkeeper(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Iterator[FakeVaultkeeper]:
    monkeypatch.chdir(tmp_path)
    daemon = FakeVaultkeeper(Path(SOCKET_NAME), {
        ("vault-gustaw_claude_server", "Claude test 01"): {"token": "oauth-from-vaultkeeper"},
        ("vault-gustaw_claude_server", "GitHub test 01"): {"token": "ghp_from_vaultkeeper"},
    })
    yield daemon
    daemon.close()


def write_local(tmp_path: Path, text: str) -> Path:
    path = tmp_path / "local.yaml"
    path.write_text(text, encoding="utf-8")
    return path


LOCAL_WITH_VAULTKEEPER = f"""\
claude:
  git_credentials: {{entry: "GitHub test 01"}}
credentials:
  vault: vault-gustaw_claude_server
  vaultkeeper: {SOCKET}
  secrets:
    claude_code_token: {{entry: "Claude test 01"}}
"""


# --- the vault entries in local.yaml ---------------------------------------------------

def test_committed_configuration_has_no_vault_entry() -> None:
    text = settings.CONFIG_FILE.read_text(encoding="utf-8")
    conf = settings.load(local_path=None)
    assert re.search(r'entry:\s*"[^<]', text) is None       # only the placeholder of a comment
    assert conf.get("credentials.secrets.claude_code_token") == {"key": "token", "env": "GUSTAW_CLAUDE_SERVER_CLAUDE_CODE_TOKEN"}
    assert conf.get("claude.git_credentials") == {"key": "token", "env": "GUSTAW_CLAUDE_SERVER_GIT_TOKEN"}
    assert conf.get("credentials.vaultkeeper") == ""


def test_local_file_adds_the_vault_entry_to_a_secret_reference(tmp_path: Path) -> None:
    local = write_local(tmp_path, """\
claude:
  git_credentials: {entry: "GitHub test 01"}
credentials:
  secrets:
    claude_code_token: {entry: "Claude test 01"}
listen:
  extra: 1
""")
    conf = settings.load(local_path=local)
    assert conf.get("credentials.secrets.claude_code_token") == {
        "key": "token", "env": "GUSTAW_CLAUDE_SERVER_CLAUDE_CODE_TOKEN", "entry": "Claude test 01"}
    assert conf.get("claude.git_credentials") == {
        "key": "token", "env": "GUSTAW_CLAUDE_SERVER_GIT_TOKEN", "entry": "GitHub test 01"}
    # A new key below a section without a validator stays unknown.
    assert conf.unknown_keys == ["listen.extra"]


def test_local_field_that_is_not_a_secret_field_stops_the_start(tmp_path: Path) -> None:
    local = write_local(tmp_path, "credentials:\n  secrets:\n    claude_code_token: {entri: x}\n")
    with pytest.raises(cfg.ConfigError):
        settings.load(local_path=local)


def test_vaultkeeper_must_be_an_absolute_path(tmp_path: Path) -> None:
    local = write_local(tmp_path, "credentials:\n  vaultkeeper: run/vaultkeeper.sock\n")
    with pytest.raises(cfg.ConfigError):
        settings.load(local_path=local)


def test_credentials_section_without_vaultkeeper_has_no_such_key() -> None:
    conf = settings.load(local_path=None)
    assert "vaultkeeper" not in settings.credentials(conf)


# --- the secrets of the server ----------------------------------------------------------

def load_with(tmp_path: Path, local_text: str) -> cfg.ConfigFile:
    """The committed configuration with a local file."""
    return settings.load(local_path=write_local(tmp_path, local_text))


def test_server_reads_its_secrets_through_vaultkeeper(tmp_path: Path, vaultkeeper: FakeVaultkeeper,
                                                      monkeypatch: pytest.MonkeyPatch) -> None:
    def no_lookup(name: str, start: Path | None = None) -> Path:
        raise AssertionError(f"lookup of {name}: vaultkeeper needs no vault folder")

    monkeypatch.setattr(dependencies, "find", no_lookup)
    secrets = app_module.open_server_secrets(load_with(tmp_path, LOCAL_WITH_VAULTKEEPER))
    assert secrets.get_secret("claude_code_token") == "oauth-from-vaultkeeper"
    assert vaultkeeper.requests == [{"op": "get", "vault": "vault-gustaw_claude_server", "system": "Claude test 01"}]


def test_server_start_fails_when_vaultkeeper_refuses(tmp_path: Path, vaultkeeper: FakeVaultkeeper) -> None:
    conf = load_with(tmp_path, LOCAL_WITH_VAULTKEEPER.replace("Claude test 01", "Other 01"))
    with pytest.raises(secrets_proxy.SecretError, match="not-granted"):
        app_module.open_server_secrets(conf)


def test_server_without_vault_reads_the_environment(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GUSTAW_CLAUDE_SERVER_CLAUDE_CODE_TOKEN", "oauth-from-env")
    secrets = app_module.open_server_secrets(settings.load(local_path=None))
    assert secrets.get_secret("claude_code_token") == "oauth-from-env"


def test_server_with_a_vault_and_no_vaultkeeper_uses_the_vault_tool(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    opened: list[tuple[str, Path]] = []

    class Credential:
        def secrets(self) -> dict[str, str]:
            return {"token": "oauth-from-vault"}

    def get_credential(system: str, vault_home: Path) -> Credential:
        opened.append((system, vault_home))
        return Credential()

    monkeypatch.setattr(secrets_proxy, "load_get_credential", lambda tool: get_credential)
    monkeypatch.setattr(dependencies, "find", lambda name, start=None: tmp_path / "found" / name)
    conf = load_with(tmp_path, LOCAL_WITH_VAULTKEEPER.replace(f"  vaultkeeper: {SOCKET}\n", ""))
    secrets = app_module.open_server_secrets(conf)
    assert secrets.get_secret("claude_code_token") == "oauth-from-vault"
    assert opened == [("Claude test 01", tmp_path / "found" / "vault-gustaw_claude_server")]


# --- the source of the git credential helper ----------------------------------------------

def helper_env(tmp_path: Path, conf: cfg.ConfigFile) -> dict[str, str]:
    root = tmp_path / "workspaces"
    root.mkdir(exist_ok=True)
    conf.set("server.workspace_root", root.as_posix(), save=False)
    server = Server(conf, FakeSecrets({"claude_code_token": "oauth"}), FakeChatStore(), detector_factory=fake_detector)
    return server._helper_env()


def test_helper_gets_the_socket_of_vaultkeeper(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(dependencies, "find", lambda name, start=None: tmp_path / "found" / name)
    env = helper_env(tmp_path, load_with(tmp_path, LOCAL_WITH_VAULTKEEPER))
    assert env == {"GUSTAW_CLAUDE_SERVER_VAULTKEEPER": SOCKET}


def test_helper_gets_the_vault_home_without_vaultkeeper(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(dependencies, "find", lambda name, start=None: tmp_path / "found" / name)
    conf = load_with(tmp_path, LOCAL_WITH_VAULTKEEPER.replace(f"  vaultkeeper: {SOCKET}\n", ""))
    assert helper_env(tmp_path, conf) == {"GUSTAW_CLAUDE_SERVER_VAULT_HOME": str(tmp_path / "found" / "vault-gustaw_claude_server")}


def test_helper_gets_the_token_file_without_a_vault(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GUSTAW_CLAUDE_SERVER_GIT_TOKEN_FILE", "/run/secrets/git-token")
    assert helper_env(tmp_path, settings.load(local_path=None)) == {"GUSTAW_CLAUDE_SERVER_GIT_TOKEN_FILE": "/run/secrets/git-token"}


def test_git_token_through_vaultkeeper(tmp_path: Path, vaultkeeper: FakeVaultkeeper,
                                       monkeypatch: pytest.MonkeyPatch) -> None:
    def no_lookup(name: str, start: Path | None = None) -> Path:
        raise AssertionError(f"lookup of {name}: vaultkeeper needs no vault folder")

    monkeypatch.setattr(dependencies, "find", no_lookup)
    conf = load_with(tmp_path, LOCAL_WITH_VAULTKEEPER)
    assert git_token(conf, {"GUSTAW_CLAUDE_SERVER_VAULTKEEPER": SOCKET}) == "ghp_from_vaultkeeper"
    assert vaultkeeper.requests == [{"op": "get", "vault": "vault-gustaw_claude_server", "system": "GitHub test 01"}]


def test_git_token_through_vaultkeeper_that_refuses(tmp_path: Path, vaultkeeper: FakeVaultkeeper) -> None:
    conf = load_with(tmp_path, LOCAL_WITH_VAULTKEEPER.replace("GitHub test 01", "GitHub other 01"))
    with pytest.raises(secrets_proxy.SecretError, match="not-granted"):
        git_token(conf, {"GUSTAW_CLAUDE_SERVER_VAULTKEEPER": SOCKET})


def test_git_token_with_a_vault_needs_its_entry(tmp_path: Path, vaultkeeper: FakeVaultkeeper) -> None:
    conf = load_with(tmp_path, "credentials:\n  vault: vault-gustaw_claude_server\n")
    with pytest.raises(secrets_proxy.SecretError, match="has no 'entry'"):
        git_token(conf, {"GUSTAW_CLAUDE_SERVER_VAULTKEEPER": SOCKET})
