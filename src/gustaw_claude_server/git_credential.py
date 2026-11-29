"""Git credential helper for the working repository.

Git starts this script with the operation as the argument: get, store or erase.
For get, write the GitHub token that claude.git_credentials names. If the configuration names a vault, get it
from vaultkeeper (GUSTAW_CLAUDE_SERVER_VAULTKEEPER) or from the vault home (GUSTAW_CLAUDE_SERVER_VAULT_HOME). Else read the file
of GUSTAW_CLAUDE_SERVER_GIT_TOKEN_FILE. Log the name of the source. Never log the value.
"""
from __future__ import annotations

import logging
import os
import sys
from collections.abc import Callable, Iterable, Mapping
from pathlib import Path
from typing import TextIO

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

# Absolute imports: git starts this file as a script, without a parent package.
from gustaw_claude_server import dependencies, logs, secrets_proxy, settings  # noqa: E402
from gustaw_claude_server.config import ConfigError, ConfigFile, StartValues  # noqa: E402
from gustaw_claude_server.dependencies import DependencyError  # noqa: E402
from gustaw_claude_server.session import GIT_TOKEN_FILE_ENV, VAULT_HOME_ENV, VAULTKEEPER_ENV  # noqa: E402


def read_request(stream: Iterable[str]) -> dict[str, str]:
    request: dict[str, str] = {}
    for line in stream:
        line = line.rstrip("\r\n")
        if not line:
            break
        key, _, value = line.partition("=")
        request[key] = value
    return request


def git_token(conf: ConfigFile | StartValues, environ: Mapping[str, str] = os.environ) -> str:
    """The GitHub token: through vaultkeeper or from the vault if the configuration names a vault.

    Without a vault: from GUSTAW_CLAUDE_SERVER_GIT_TOKEN_FILE.
    """
    ref = conf.get("claude.git_credentials")
    vault_name = conf.get("credentials.vault", None)
    credentials: dict[str, object] = {"secrets": {"git": ref}}
    if vault_name:
        credentials["vault"] = vault_name
        # The socket of vaultkeeper from the start of the server: there is no vault folder in the container.
        socket_path = environ.get(VAULTKEEPER_ENV)
        if socket_path:
            credentials["vaultkeeper"] = socket_path
            return secrets_proxy.open_secrets(credentials, _no_lookup).get_secret("git")
        # The vault home from the start of the server: credentials.* applies at restart.
        vault_home = environ.get(VAULT_HOME_ENV)

        def find(name: str) -> Path:
            if name == vault_name and vault_home:
                return Path(vault_home)
            return dependencies.find(name, settings.PROJECT)

        return secrets_proxy.open_secrets(credentials, find).get_secret("git")
    # Only the file: a token value in the environment of a session would be visible to the agent.
    file = environ.get(GIT_TOKEN_FILE_ENV, "")
    return secrets_proxy.open_secrets(credentials, _no_lookup, {GIT_TOKEN_FILE_ENV: file}).get_secret("git")


def _no_lookup(name: str) -> Path:
    raise secrets_proxy.SecretError(f"no lookup of {name} without a vault folder")


def answer(operation: str, stdin: Iterable[str] = sys.stdin, stdout: TextIO = sys.stdout,
           config: ConfigFile | StartValues | None = None,
           token_source: Callable[[ConfigFile | StartValues], str] = git_token) -> int:
    request = read_request(stdin)
    if operation != "get":
        return 0
    log = logs.get("claude_session")
    conf = config or settings.load()
    source = conf.get("claude.git_credentials")
    name = str(source.get("entry") or source.get("env")) if isinstance(source, dict) else "?"
    try:
        token = token_source(conf)
    except (secrets_proxy.SecretError, DependencyError, ConfigError) as exc:
        log.error("Git credentials: the token '%s' is not available: %s", name, exc)
        return 1
    log.info("Git credentials from '%s' for %s://%s", name,
             request.get("protocol", "?"), request.get("host", "?"))
    # GitHub ignores the user name of a token.
    stdout.write(f"username=x-access-token\npassword={token}\n")
    stdout.flush()
    return 0


def main(argv: list[str]) -> int:
    root = logging.getLogger(logs.ROOT)
    root.setLevel(logging.INFO)
    root.propagate = False
    settings.LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
    logs.add_handler(logging.FileHandler(settings.LOG_FILE, encoding="utf-8"))
    return answer(argv[1] if len(argv) > 1 else "")


if __name__ == "__main__":
    sys.exit(main(sys.argv))
