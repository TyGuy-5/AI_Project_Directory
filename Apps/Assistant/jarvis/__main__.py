#!/usr/bin/env python3
"""
J.A.R.V.I.S. — Terminal & Multi-Form CLI Interface
Just A Rather Very Intelligent System

Usage:
    python -m jarvis                              # Interactive REPL (chat)
    python -m jarvis --ask "/briefing"            # One-shot directive/prompt
    python -m jarvis ask "What is the time?"      # One-shot subcommand
    python -m jarvis --diagnostics                # Subsystem diagnostics scan
    python -m jarvis doctor [--strict]            # Comprehensive health check
    python -m jarvis web [--host ...] [--port ..] # Web HUD server
    python -m jarvis daemon [run|once|status|list]# Background scheduler daemon
    python -m jarvis desktop [--dry-run|--status] # Desktop companion
    python -m jarvis skill [list|show|run]        # Skill catalog
    python -m jarvis schedule [list|add|remove|run] # Persistent task scheduler
    python -m jarvis trace [list|search <query>]  # FTS5 trace store
    python -m jarvis pair [status|create|unpair]  # Companion phone-link pairing
"""

from __future__ import annotations

import argparse
import shlex
import signal
import sys
import time
from typing import Sequence

# ── ANSI Color Helpers ──────────────────────────────────────


class Colors:
    """ANSI escape codes for terminal styling."""

    RESET = "\033[0m"
    BOLD = "\033[1m"
    DIM = "\033[2m"
    ITALIC = "\033[3m"
    CYAN = "\033[36m"
    BLUE = "\033[34m"
    GREEN = "\033[32m"
    YELLOW = "\033[33m"
    RED = "\033[31m"
    MAGENTA = "\033[35m"
    WHITE = "\033[97m"
    GRAY = "\033[90m"

    BCYAN = "\033[96m"
    BBLUE = "\033[94m"
    BGREEN = "\033[92m"

    @classmethod
    def styled(cls, text: str, *styles: str) -> str:
        prefix = "".join(styles)
        return f"{prefix}{text}{cls.RESET}"


# ── Banner ──────────────────────────────────────────────────

BANNER = f"""{Colors.CYAN}{Colors.BOLD}
     ██╗ █████╗ ██████╗ ██╗   ██╗██╗███████╗
     ██║██╔══██╗██╔══██╗██║   ██║██║██╔════╝
     ██║███████║██████╔╝██║   ██║██║███████╗
██   ██║██╔══██║██╔══██╗╚██╗ ██╔╝██║╚════██║
╚█████╔╝██║  ██║██║  ██║ ╚████╔╝ ██║███████║
 ╚════╝ ╚═╝  ╚═╝╚═╝  ╚═╝  ╚═══╝  ╚═╝╚══════╝{Colors.RESET}
{Colors.DIM}  Just A Rather Very Intelligent System — Mark I{Colors.RESET}
"""

DIVIDER = f"{Colors.DIM}{'─' * 56}{Colors.RESET}"


# ── Spinner ─────────────────────────────────────────────────


class Spinner:
    """Simple animated spinner for thinking state."""

    FRAMES = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]

    def __init__(self, message: str = "Processing"):
        self.message = message
        self._running = False
        self._thread = None

    def start(self):
        if not sys.stdout.isatty():
            return
        import threading

        self._running = True
        self._thread = threading.Thread(target=self._spin, daemon=True)
        self._thread.start()

    def stop(self):
        self._running = False
        if self._thread:
            self._thread.join(timeout=1)
        if sys.stdout.isatty():
            sys.stdout.write("\r" + " " * 60 + "\r")
            sys.stdout.flush()

    def _spin(self):
        i = 0
        while self._running:
            frame = self.FRAMES[i % len(self.FRAMES)]
            sys.stdout.write(
                f"\r  {Colors.CYAN}{frame}{Colors.RESET} "
                f"{Colors.DIM}{self.message}...{Colors.RESET}"
            )
            sys.stdout.flush()
            time.sleep(0.08)
            i += 1


# ── Two-Stage Argparse ──────────────────────────────────────


def _build_top_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="jarvis",
        description="J.A.R.V.I.S. — Multi-Form AI Assistant",
        add_help=False,
    )
    parser.add_argument("--config", "-c", type=str, default=None, help="Path to a custom settings.yaml")
    parser.add_argument("--model", "-m", type=str, default=None, help="Override the active LLM model")
    parser.add_argument("--provider", type=str, default=None, help="Override active LLM provider")
    parser.add_argument("--voice", "-v", action="store_true", help="Enable text-to-speech output")
    parser.add_argument("--no-stream", action="store_true", help="Disable streaming (wait for full response)")
    parser.add_argument("--no-greeting", action="store_true", help="Skip the startup greeting")
    parser.add_argument("--diagnostics", "-d", action="store_true", help="Run subsystem diagnostics scan and exit")
    parser.add_argument("--ask", type=str, default=None, help="Run a single prompt or /command and exit")
    parser.add_argument("--agent", action="store_true", help="Enable multi-step agent loop for this session")
    parser.add_argument("--strict", action="store_true", help="Fail if Ollama / primary model is unreachable")
    return parser


def _build_subcommand_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="jarvis",
        description="J.A.R.V.I.S. — Multi-Form AI Assistant",
    )
    # Include top-level flags in help text
    parser.add_argument("--config", "-c", type=str, default=None, help="Path to a custom settings.yaml")
    parser.add_argument("--model", "-m", type=str, default=None, help="Override the active LLM model")
    parser.add_argument("--provider", type=str, default=None, help="Override active LLM provider")
    parser.add_argument("--voice", "-v", action="store_true", help="Enable text-to-speech output")
    parser.add_argument("--no-stream", action="store_true", help="Disable streaming")
    parser.add_argument("--no-greeting", action="store_true", help="Skip startup greeting")
    parser.add_argument("--diagnostics", "-d", action="store_true", help="Run subsystem diagnostics and exit")
    parser.add_argument("--ask", type=str, default=None, help="Execute one prompt/command and exit")
    parser.add_argument("--agent", action="store_true", help="Enable multi-step agent loop")
    parser.add_argument("--strict", action="store_true", help="Require live Ollama/model connection")

    sub = parser.add_subparsers(dest="command")

    p_ask = sub.add_parser("ask", help="Run a single prompt or /command")
    p_ask.add_argument("prompt", nargs="+", help="Prompt or slash-command text")

    sub.add_parser("chat", help="Start interactive terminal REPL")

    p_web = sub.add_parser("web", help="Launch Web HUD server")
    p_web.add_argument("--host", default="127.0.0.1", help="Bind host (default 127.0.0.1)")
    p_web.add_argument("--port", "-p", type=int, default=5000, help="Bind port (default 5000)")
    p_web.add_argument("--debug", action="store_true", help="Enable Flask debug mode")

    p_daemon = sub.add_parser("daemon", help="Run or inspect background scheduler daemon")
    p_daemon.add_argument("action", nargs="?", default=None, choices=["run", "once", "status", "list"])
    p_daemon.add_argument("--once", action="store_true")
    p_daemon.add_argument("--status", action="store_true")
    p_daemon.add_argument("--list", action="store_true")
    p_daemon.add_argument("--poll-interval", type=int, default=None)

    p_desktop = sub.add_parser("desktop", help="Launch desktop companion")
    p_desktop.add_argument("--dry-run", action="store_true")
    p_desktop.add_argument("--status", action="store_true")
    p_desktop.add_argument("--wake", type=str, default=None)

    p_doc = sub.add_parser("doctor", help="Run comprehensive diagnostics")
    p_doc.add_argument("--strict", action="store_true", help="Treat offline Ollama as failure")

    p_skill = sub.add_parser("skill", help="Manage SKILL.md skills")
    p_skill.add_argument("skill_args", nargs="*", help="[list|show <name>|run <name> [input]|quarantined]")

    p_sched = sub.add_parser("schedule", help="Manage scheduled tasks")
    p_sched.add_argument("schedule_args", nargs="*", help="[list|add <type> <expr> <prompt>|remove <id>|run <id>]")

    p_trace = sub.add_parser("trace", help="Query FTS5 trace store")
    p_trace.add_argument("trace_args", nargs="*", help="[list|recent [n]|search <query>|show <id>]")

    p_pair = sub.add_parser("pair", help="Manage companion phone-link pairing key")
    p_pair.add_argument("pair_action", nargs="?", default="status", choices=["status", "create", "unpair"])

    p_deflock = sub.add_parser("deflock", help="Search, update, and map DeFlock ALPR cameras")
    p_deflock.add_argument(
        "deflock_args",
        nargs=argparse.REMAINDER,
        help="[status|search <q>|near <lat,lon>|show <id>|update|import <file>|export <file>|map]",
    )

    return parser


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    raw_argv = list(sys.argv[1:] if argv is None else argv)

    # Stage 1: extract top-level flags anywhere before subcommand parsing
    top_parser = _build_top_parser()
    top_ns, remaining = top_parser.parse_known_args(raw_argv)

    # Stage 2: parse subcommand from remaining positional/subcommand args
    sub_parser = _build_subcommand_parser()
    if remaining:
        sub_ns = sub_parser.parse_args(remaining)
    else:
        sub_ns = argparse.Namespace(command=None)

    # Merge top-level flags cleanly (top_ns takes precedence when set)
    for attr in ("config", "model", "provider", "voice", "no_stream", "no_greeting", "diagnostics", "ask", "agent", "strict"):
        top_val = getattr(top_ns, attr, None)
        sub_val = getattr(sub_ns, attr, None)
        if isinstance(top_val, bool):
            setattr(sub_ns, attr, bool(top_val or sub_val))
        else:
            setattr(sub_ns, attr, top_val if top_val is not None else sub_val)

    return sub_ns


# ── Terminal Formatting Helpers ─────────────────────────────


def print_jarvis(text: str, end: str = "\n"):
    sys.stdout.write(f"  {Colors.BCYAN}▎{Colors.RESET} {text}{end}")
    sys.stdout.flush()


def print_tool_output(text: str):
    for line in text.split("\n"):
        print(f"  {Colors.DIM}│{Colors.RESET} {Colors.WHITE}{line}{Colors.RESET}")


def print_error(text: str):
    print(f"  {Colors.RED}✖{Colors.RESET} {text}")


def print_info(text: str):
    print(f"  {Colors.DIM}ℹ {text}{Colors.RESET}")


# ── Subcommand Runners ──────────────────────────────────────


def _build_config(args: argparse.Namespace):
    from .core.config import Config

    config = Config(config_path=args.config)
    if args.model:
        config._data.setdefault("model", {})["name"] = args.model
    if args.provider:
        config._data.setdefault("provider", {})["active"] = args.provider
    if args.voice:
        config._data.setdefault("voice", {})["enabled"] = True
    if args.no_stream:
        config._data.setdefault("ui", {})["streaming"] = False
    if args.agent:
        config._data.setdefault("agent", {})["enabled"] = True
    return config


def _run_diagnostics(config, *, strict: bool = False) -> int:
    from .core.diagnostics import SystemDiagnostics

    diag = SystemDiagnostics(config, strict=strict)
    report = diag.run_all(strict=strict)
    print(diag.format_terminal_report(report))
    return 0 if report["fail_count"] == 0 else 1


def _run_ask(config, prompt: str, *, strict: bool = False, agent_mode: bool | None = None) -> int:
    from .core.engine import JarvisEngine

    engine = JarvisEngine(config)
    try:
        engine.startup(strict=strict)
        engine.enable_voice()
        output = engine.process_input(prompt, agent_mode=agent_mode)
        if output and output != "__EXIT__":
            print(output)
        return 0
    finally:
        engine.shutdown()


def _run_pair(action: str) -> int:
    from .security.phone_link import HEADER, pair, paired, unpair

    if action == "create":
        token = pair()
        print(f"Companion paired. Header: {HEADER} | Token: {token}")
        return 0
    if action == "unpair":
        unpair()
        print("Companion unpaired and phone.key removed.")
        return 0
    print(f"Companion paired: {'YES' if paired() else 'NO'} (header: {HEADER})")
    return 0


def _run_repl(config, args: argparse.Namespace) -> int:
    from .core.engine import JarvisEngine
    from .core.ollama_client import OllamaError

    print(BANNER)
    print(DIVIDER)

    spinner = Spinner("Initializing systems")
    spinner.start()

    try:
        engine = JarvisEngine(config)
        active_model = engine.startup(strict=args.strict)
        engine.enable_voice()
        spinner.stop()
    except OllamaError as e:
        spinner.stop()
        print_error(str(e))
        print_info("Make sure Ollama is running: ollama serve (or omit --strict for offline mode)")
        return 1
    except Exception as e:
        spinner.stop()
        print_error(f"Startup failed: {e}")
        return 1

    print_info(f"Provider: {engine.router.active_provider} | Model: {Colors.BGREEN}{active_model}{Colors.RESET}")
    print_info(f"Memory: {config.memory_dir}")
    voice_status = "enabled" if engine.voice else "disabled"
    print_info(f"Voice: {voice_status}")
    print_info(
        f"Type {Colors.BOLD}/help{Colors.RESET}{Colors.DIM} for commands, "
        f"{Colors.BOLD}/exit{Colors.RESET}{Colors.DIM} to quit"
    )
    print(DIVIDER)
    print()

    if not args.no_greeting and config.get("ui.startup_greeting", True):
        spinner = Spinner("Waking up")
        spinner.start()
        greeting = engine.greeting()
        spinner.stop()
        print_jarvis(greeting)
        print()

    def handle_sigint(_sig, _frame):
        print()
        print_info("Powering down subsystems...")
        engine.shutdown()
        print_jarvis(f"Until next time, {config.user_title}.")
        sys.exit(0)

    signal.signal(signal.SIGINT, handle_sigint)

    streaming = config.streaming and not args.no_stream

    try:
        while True:
            try:
                user_input = input(f"\n  {Colors.BBLUE}You ▸{Colors.RESET} ").strip()
                if not user_input:
                    continue
                print()

                if streaming and not user_input.startswith("/") and not engine.confirmations.has_pending():
                    try:
                        sys.stdout.write(f"  {Colors.BCYAN}▎{Colors.RESET} ")
                        for token in engine.process_input_stream(user_input):
                            sys.stdout.write(token)
                            sys.stdout.flush()
                        print()
                    except OllamaError as e:
                        print_error(str(e))
                    except KeyboardInterrupt:
                        print()
                        print_info("Response interrupted.")
                else:
                    if user_input.startswith("/"):
                        response = engine.process_input(user_input)
                    else:
                        spinner = Spinner("Analysing")
                        spinner.start()
                        try:
                            response = engine.process_input(user_input)
                        finally:
                            spinner.stop()

                    if response == "__EXIT__":
                        print_jarvis(
                            f"Powering down. All session data has been archived. "
                            f"Until next time, {config.user_title}."
                        )
                        break

                    if response:
                        if user_input.startswith("/"):
                            print_tool_output(response)
                        else:
                            print_jarvis(response)
            except EOFError:
                print()
                print_jarvis(f"Session concluded. Until next time, {config.user_title}.")
                break
            except KeyboardInterrupt:
                print()
                continue
    finally:
        engine.shutdown()
    return 0


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    config = _build_config(args)

    # Top-level flags take precedence for backward-compatibility
    if args.diagnostics:
        print(BANNER)
        print(DIVIDER)
        return _run_diagnostics(config, strict=args.strict)

    if args.ask is not None:
        return _run_ask(
            config,
            args.ask,
            strict=args.strict,
            agent_mode=True if args.agent else None,
        )

    cmd = args.command

    if cmd == "doctor":
        return _run_diagnostics(config, strict=args.strict)

    if cmd == "ask":
        prompt = " ".join(args.prompt)
        return _run_ask(
            config,
            prompt,
            strict=args.strict,
            agent_mode=True if args.agent else None,
        )

    if cmd == "web":
        from .web.app import app, init_engine

        init_engine(config=config, strict=args.strict)
        app.run(host=args.host, port=args.port, debug=args.debug)
        return 0

    if cmd == "daemon":
        from .daemon.__main__ import main as daemon_main

        d_argv: list[str] = []
        if args.config:
            d_argv.extend(["--config", args.config])
        if args.once or args.action == "once":
            d_argv.append("--once")
        elif args.status or args.action == "status":
            d_argv.append("--status")
        elif args.list or args.action == "list":
            d_argv.append("--list")
        if args.poll_interval is not None:
            d_argv.extend(["--poll-interval", str(args.poll_interval)])
        return daemon_main(d_argv)

    if cmd == "desktop":
        from .desktop.__main__ import main as desktop_main

        desk_argv: list[str] = []
        if args.config:
            desk_argv.extend(["--config", args.config])
        if args.dry_run:
            desk_argv.append("--dry-run")
        if args.status:
            desk_argv.append("--status")
        if args.wake is not None:
            desk_argv.extend(["--wake", args.wake])
        return desktop_main(desk_argv)

    if cmd == "skill":
        sub_args = " ".join(shlex.quote(a) if " " in a else a for a in (args.skill_args or ["list"]))
        return _run_ask(config, f"/skill {sub_args}", strict=args.strict)

    if cmd == "schedule":
        sub_args = " ".join(shlex.quote(a) if " " in a else a for a in (args.schedule_args or ["list"]))
        return _run_ask(config, f"/schedule {sub_args}", strict=args.strict)

    if cmd == "trace":
        t_args = list(args.trace_args or ["recent"])
        if t_args[0] == "list":
            t_args[0] = "recent"
        sub_args = " ".join(shlex.quote(a) if " " in a else a for a in t_args)
        return _run_ask(config, f"/traces {sub_args}", strict=args.strict)

    if cmd == "pair":
        return _run_pair(args.pair_action)

    if cmd == "deflock":
        d_args = list(args.deflock_args or ["status"])
        sub_args = " ".join(shlex.quote(a) if (" " in a or "," in a) else a for a in d_args)
        return _run_ask(config, f"/deflock {sub_args}", strict=args.strict)

    # Default or explicit `chat`: interactive REPL
    return _run_repl(config, args)


if __name__ == "__main__":
    sys.exit(main())
