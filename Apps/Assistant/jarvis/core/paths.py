"""Central, env-aware resolution of J.A.R.V.I.S. home and data directories.

Resolution precedence (highest first):
1. ``$JARVIS_HOME``
2. ``$OPENJARVIS_HOME``
3. ``$XDG_DATA_HOME/jarvis``
4. ``~/.jarvis``

Defense in depth: the resolved root must never live inside the Jarvis source
repository tree so tests and runtime state cannot pollute the checkout.
"""

from __future__ import annotations

import os
from pathlib import Path

_DEFAULT_DIR_NAME = ".jarvis"
_XDG_SUBDIR_NAME = "jarvis"


class ConfigurationError(RuntimeError):
    """Raised when the resolved home directory violates isolation guarantees."""


def _find_source_root() -> Path | None:
    """Detect the repository root directly via ``jarvis/__init__.py``.

    Does not depend on ``pyproject.toml`` so isolation enforcement holds even
    before packaging metadata exists or when running from a source checkout.
    """
    pkg_root = Path(__file__).resolve().parent.parent
    repo_root = pkg_root.parent
    if (pkg_root / "__init__.py").is_file():
        return repo_root
    return None


def _reject_source_tree(path: Path) -> Path:
    """Raise ``ConfigurationError`` if *path* falls inside the Jarvis repo tree."""
    source_root = _find_source_root()
    if source_root is not None:
        try:
            path.relative_to(source_root.resolve())
        except ValueError:
            pass
        else:
            raise ConfigurationError(
                f"Jarvis home ({path}) is inside the source tree ({source_root}). "
                "Refusing to write runtime state inside the repository. "
                "Set JARVIS_HOME (or OPENJARVIS_HOME / XDG_DATA_HOME) outside the repo."
            )
    return path


def get_config_dir() -> Path:
    """Resolve the single root directory for Jarvis runtime state."""
    env_home = os.environ.get("JARVIS_HOME") or os.environ.get("OPENJARVIS_HOME")
    if env_home:
        resolved = Path(env_home).expanduser().resolve()
        return _reject_source_tree(resolved)

    xdg_data = os.environ.get("XDG_DATA_HOME")
    if xdg_data:
        resolved = (Path(xdg_data).expanduser() / _XDG_SUBDIR_NAME).resolve()
        return _reject_source_tree(resolved)

    resolved = (Path.home() / _DEFAULT_DIR_NAME).resolve()
    return _reject_source_tree(resolved)


def get_data_dir() -> Path:
    """Resolve the directory for persistent data (databases, blobs, audio)."""
    return get_config_dir()


def get_cache_dir() -> Path:
    """Resolve the directory for regenerable caches (captures, temp artifacts)."""
    return get_config_dir() / "cache"


def get_config_path() -> Path:
    """Resolve the user override ``settings.yaml`` path under the Jarvis root."""
    return get_config_dir() / "settings.yaml"


__all__ = [
    "ConfigurationError",
    "get_cache_dir",
    "get_config_dir",
    "get_config_path",
    "get_data_dir",
]
