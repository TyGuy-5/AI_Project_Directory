"""Desktop Companion CLI entrypoint (`python -m jarvis.desktop [--dry-run|--status|--wake]`)."""

from __future__ import annotations

import argparse
import json
import sys

from ..core.config import Config
from ..core.engine import JarvisEngine
from .companion import DesktopCompanion, has_window_server


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="jarvis.desktop",
        description="J.A.R.V.I.S. macOS Menu-Bar & Voice Wake-Word Companion",
    )
    parser.add_argument("--dry-run", action="store_true", help="Run deterministic headless state-machine check and exit")
    parser.add_argument("--status", action="store_true", help="Print companion status and exit")
    parser.add_argument("--wake", type=str, default=None, help="Process a wake phrase through the companion state machine")
    parser.add_argument("--config", "-c", type=str, default=None, help="Custom settings.yaml path")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    config = Config(config_path=args.config)

    if args.status:
        companion = DesktopCompanion(config=config)
        print(json.dumps(companion.status_dict(), indent=2))
        return 0

    engine = JarvisEngine(config)
    engine.startup(strict=False)
    companion = DesktopCompanion(engine=engine, config=config)

    try:
        if args.dry_run:
            report = companion.run_headless_dry_run()
            print(json.dumps(report, indent=2, default=str))
            return 0

        if args.wake is not None:
            res = companion.process_transcript(args.wake, require_wake=True)
            print(json.dumps(res, indent=2, default=str))
            return 0

        if has_window_server():
            return companion.run_gui_menubar()
        return companion._run_headless_loop()
    finally:
        engine.shutdown()


if __name__ == "__main__":
    sys.exit(main())
