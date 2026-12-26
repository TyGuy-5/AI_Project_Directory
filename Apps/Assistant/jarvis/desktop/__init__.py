"""macOS Menu-Bar & Voice Wake-Word Desktop Companion for J.A.R.V.I.S."""

from .companion import (
    DesktopCompanion,
    detect_wake_word,
    has_window_server,
    is_stop_phrase,
)

__all__ = [
    "DesktopCompanion",
    "detect_wake_word",
    "has_window_server",
    "is_stop_phrase",
]
