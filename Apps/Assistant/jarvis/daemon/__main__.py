"""Daemon & TaskScheduler entrypoint (`python -m jarvis.daemon [--once|--status|--list]`)."""

from __future__ import annotations

import argparse
import signal
import sys
import threading

from ..core.config import Config
from ..core.engine import JarvisEngine
from .scheduler import SchedulerStore, TaskScheduler


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="jarvis.daemon",
        description="J.A.R.V.I.S. Background Task Scheduler Daemon",
    )
    parser.add_argument("--once", action="store_true", help="Run all due scheduled tasks once and exit")
    parser.add_argument("--status", action="store_true", help="Print scheduler status and exit")
    parser.add_argument("--list", action="store_true", help="List scheduled tasks and exit")
    parser.add_argument("--poll-interval", type=int, default=None, help="Override poll interval in seconds")
    parser.add_argument("--config", "-c", type=str, default=None, help="Custom settings.yaml path")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    config = Config(config_path=args.config)
    poll = args.poll_interval if args.poll_interval is not None else config.scheduler_poll_interval

    if args.status or args.list:
        store = SchedulerStore()
        try:
            tasks = store.list_tasks()
            if args.status:
                active = sum(1 for t in tasks if t["status"] == "active")
                paused = sum(1 for t in tasks if t["status"] == "paused")
                completed = sum(1 for t in tasks if t["status"] == "completed")
                print(
                    f"J.A.R.V.I.S. Scheduler Status\n"
                    f"  DB: {store._db_path}\n"
                    f"  Poll Interval: {poll}s\n"
                    f"  Tasks: {len(tasks)} total ({active} active, {paused} paused, {completed} completed)"
                )
            if args.list:
                if not tasks:
                    print("No scheduled tasks.")
                else:
                    for t in tasks:
                        print(
                            f"  [{t['id']}] ({t['status']}) {t['schedule_type']}:{t['schedule_value']} "
                            f"next={t.get('next_run')} | {t['prompt']}"
                        )
        finally:
            store.close()
        return 0

    engine = JarvisEngine(config)
    engine.startup(strict=False)
    scheduler = TaskScheduler(engine.scheduler_store, engine=engine, poll_interval=poll)

    try:
        if args.once:
            executed = scheduler.run_due_once()
            print(f"Scheduler --once complete: {len(executed)} due task(s) executed.")
            for item in executed:
                status = "OK" if item["success"] else "ERROR"
                print(f"  [{status}] {item['task_id']}: {item['prompt']}")
            return 0

        stop_event = threading.Event()

        def _handle_signal(_sig, _frame):
            stop_event.set()

        signal.signal(signal.SIGINT, _handle_signal)
        signal.signal(signal.SIGTERM, _handle_signal)

        scheduler.start()
        print(f"J.A.R.V.I.S. Daemon online (poll_interval={poll}s). Press Ctrl+C to stop.")
        while not stop_event.is_set():
            stop_event.wait(timeout=1.0)
        scheduler.stop()
        return 0
    finally:
        engine.shutdown()


if __name__ == "__main__":
    sys.exit(main())
