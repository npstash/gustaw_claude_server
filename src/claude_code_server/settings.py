"""The configuration file of the Claude server."""
from __future__ import annotations

import os
from pathlib import Path

from . import config as cfg
from .jsontypes import JsonObject, JsonValue

PROJECT = Path(__file__).resolve().parents[2]
CONFIG_FILE = PROJECT / "config" / "config.yaml"
# The folder of the server below each XDG base folder.
APP_FOLDER = Path("gustaw") / "claude_server"


def xdg_folder(variable: str, default: str) -> Path:
    """The folder of the server below the XDG base folder of ``variable``, e.g. XDG_CONFIG_HOME."""
    base = os.environ.get(variable) or str(Path.home() / default)
    return Path(base) / APP_FOLDER


LOCAL_CONFIG = xdg_folder("XDG_CONFIG_HOME", ".config") / "local.yaml"
LOG_FILE = xdg_folder("XDG_STATE_HOME", ".local/state") / "logs" / "server.log"
COMPONENTS = ("api", "claude_session", "watchdog")
LANGUAGES = ("en", "pl")
EFFORTS = ("low", "medium", "high", "xhigh", "max")    # the effort levels of Claude Code

# A change of these keys applies only after a restart of the server.
# The server reads them from StartValues. A change of the other keys applies at once.
# An entry that ends with a dot is a section. The other entries are full keys.
RESTART_PREFIXES = (
    "listen.",
    "credentials.",
    "claude.permission_mode",
    "server.workspace_root",
)


def _models(value: JsonValue) -> None:
    if not isinstance(value, list) or not value or any(not isinstance(v, str) or not v.strip() for v in value):
        raise cfg.ConfigError("give a list of model IDs, e.g. [opus, sonnet]")


def _languages(value: JsonValue) -> None:
    if not isinstance(value, list) or not value or any(v not in LANGUAGES for v in value):
        raise cfg.ConfigError(f"give a list with items from: {', '.join(LANGUAGES)}")


def _backoff(value: JsonValue) -> None:
    if not isinstance(value, list) or not value or any(
            isinstance(v, bool) or not isinstance(v, (int, float)) or v < 0 for v in value):
        raise cfg.ConfigError("give a list of seconds, for example 1, 5, 30")


def _non_empty_string(value: JsonValue) -> None:
    if not isinstance(value, str) or not value.strip():
        raise cfg.ConfigError("give a non-empty text")


def _socket_path(value: JsonValue) -> None:
    if not isinstance(value, str) or (value and not value.startswith("/")):
        raise cfg.ConfigError("give an absolute socket path, or an empty text for no vaultkeeper")


def _port(value: JsonValue) -> None:
    if isinstance(value, bool) or not isinstance(value, int) or not 0 <= value <= 65535:
        raise cfg.ConfigError("give an integer from 0 to 65535")


VALIDATORS: dict[str, cfg.Validator] = {
    "listen.host": _non_empty_string,
    "listen.port": _port,
    "server.reply_replay_s": cfg.number_range(0),
    "server.workspace_root": _non_empty_string,
    "server.session_close_grace_s": cfg.number_range(0),
    "claude.git_credentials": cfg.secret_ref,
    "claude.permission_mode": cfg.one_of("default", "acceptEdits", "plan", "bypassPermissions",
                                         "dontAsk", "auto"),
    "claude.voice_mode_prefix": lambda v: None,
    "claude.models": _models,
    "claude.default_model": _non_empty_string,
    "claude.default_effort": cfg.one_of(*EFFORTS),
    "claude.silence_restart_s": cfg.number_range(1),
    "language.supported": _languages,
    "language.default": cfg.one_of(*LANGUAGES),
    "language.threshold": cfg.number_range(0.0, 1.0),
    "watchdog.heartbeat_s": cfg.number_range(1),
    "watchdog.claude_restart_backoff_s": _backoff,
    "watchdog.claude_max_restarts": cfg.number_range(1),
    **{f"logging.levels.{c}": cfg.log_level for c in COMPONENTS},
    "credentials.vault": lambda v: None,
    "credentials.vaultkeeper": _socket_path,
    **{f"credentials.secrets.{n}": cfg.secret_ref
       for n in ("claude_code_token",)},
}


def credentials(conf: cfg.ConfigFile | cfg.StartValues) -> JsonObject:
    """The ``credentials`` section for ``secrets_proxy.open_secrets``.

    An empty ``vaultkeeper`` means no vaultkeeper: the section then has no such key.
    """
    section = conf.section("credentials")
    if section.get("vaultkeeper") == "":
        del section["vaultkeeper"]
    return section


def load(path: Path = CONFIG_FILE, local_path: Path | None = LOCAL_CONFIG) -> cfg.ConfigFile:
    """Load the default values and the local values of this machine."""
    return cfg.ConfigFile(path, VALIDATORS, local_path=local_path)


def applies_at_restart(key: str) -> bool:
    """Tell if the process keeps the start value of this key until it restarts.

    The result is true for a key in RESTART_PREFIXES and for a section that contains such a key.
    """
    return any(
        p.startswith(key + ".") or (key.startswith(p) if p.endswith(".") else key == p)
        for p in RESTART_PREFIXES)

