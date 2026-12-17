#!/usr/bin/env python3
"""
J.A.R.V.I.S. — Terminal Interface
Just A Rather Very Intelligent System

Usage:
    python -m jarvis                     # Normal startup
    python -m jarvis --config path.yaml  # Custom config
    python -m jarvis --model llama3.2    # Override model
    python -m jarvis --voice             # Enable voice output
"""

import argparse
import sys
import os
import signal
import time
from pathlib import Path

# ── ANSI Color Helpers ──────────────────────────────────────

class Colors:
    """ANSI escape codes for terminal styling."""
    RESET   = "\033[0m"
    BOLD    = "\033[1m"
    DIM     = "\033[2m"
    ITALIC  = "\033[3m"
    CYAN    = "\033[36m"
    BLUE    = "\033[34m"
    GREEN   = "\033[32m"
    YELLOW  = "\033[33m"
    RED     = "\033[31m"
    MAGENTA = "\033[35m"
    WHITE   = "\033[97m"
    GRAY    = "\033[90m"

    # Bright variants
    BCYAN   = "\033[96m"
    BBLUE   = "\033[94m"
    BGREEN  = "\033[92m"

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
        import threading
        self._running = True
        self._thread = threading.Thread(target=self._spin, daemon=True)
        self._thread.start()

    def stop(self):
        self._running = False
        if self._thread:
            self._thread.join(timeout=1)
        # Clear the spinner line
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


# ── Main Application ───────────────────────────────────────

def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="J.A.R.V.I.S. — Local AI Assistant powered by Ollama",
    )
    parser.add_argument(
        "--config", "-c",
        type=str,
        default=None,
        help="Path to a custom settings.yaml",
    )
    parser.add_argument(
        "--model", "-m",
        type=str,
        default=None,
        help="Override the Ollama model to use",
    )
    parser.add_argument(
        "--voice", "-v",
        action="store_true",
        help="Enable text-to-speech output",
    )
    parser.add_argument(
        "--no-stream",
        action="store_true",
        help="Disable streaming (wait for full response)",
    )
    parser.add_argument(
        "--no-greeting",
        action="store_true",
        help="Skip the LLM-generated startup greeting",
    )
    parser.add_argument(
        "--diagnostics", "-d",
        action="store_true",
        help="Run comprehensive subsystem diagnostics scan and exit",
    )
    return parser.parse_args()


def print_jarvis(text: str, end: str = "\n"):
    """Print text styled as J.A.R.V.I.S. output."""
    sys.stdout.write(f"  {Colors.BCYAN}▎{Colors.RESET} {text}{end}")
    sys.stdout.flush()


def print_tool_output(text: str):
    """Print tool/command output in a distinct style."""
    for line in text.split("\n"):
        print(f"  {Colors.DIM}│{Colors.RESET} {Colors.WHITE}{line}{Colors.RESET}")


def print_error(text: str):
    """Print an error message."""
    print(f"  {Colors.RED}✖{Colors.RESET} {text}")


def print_info(text: str):
    """Print an info/status message."""
    print(f"  {Colors.DIM}ℹ {text}{Colors.RESET}")


def main():
    args = parse_args()

    # ── Load Config ─────────────────────────────────────
    from .core.config import Config

    config = Config(config_path=args.config)

    # Apply CLI overrides
    if args.model:
        config._data.setdefault("model", {})["name"] = args.model
    if args.voice:
        config._data.setdefault("voice", {})["enabled"] = True
    if args.no_stream:
        config._data.setdefault("ui", {})["streaming"] = False

    # ── Print Banner ────────────────────────────────────
    print(BANNER)
    print(DIVIDER)

    # ── Standalone Diagnostics Mode ─────────────────────
    if args.diagnostics:
        from .core.diagnostics import SystemDiagnostics
        diag_spinner = Spinner("Scanning subsystem telemetry")
        diag_spinner.start()
        diag = SystemDiagnostics(config)
        report = diag.run_all()
        diag_spinner.stop()
        print(diag.format_terminal_report(report))
        sys.exit(0 if report["fail_count"] == 0 else 1)

    # ── Initialize Engine ───────────────────────────────
    from .core.engine import JarvisEngine
    from .core.ollama_client import OllamaError

    spinner = Spinner("Initializing systems")
    spinner.start()

    try:
        engine = JarvisEngine(config)
        active_model = engine.startup()
        engine.enable_voice()
        spinner.stop()
    except OllamaError as e:
        spinner.stop()
        print_error(str(e))
        print_info("Make sure Ollama is running: ollama serve")
        sys.exit(1)
    except Exception as e:
        spinner.stop()
        print_error(f"Startup failed: {e}")
        sys.exit(1)

    # ── Status Line ─────────────────────────────────────
    print_info(f"Model: {Colors.BGREEN}{active_model}{Colors.RESET}")
    print_info(f"Memory: {config.memory_dir}")
    voice_status = "enabled" if engine.voice else "disabled"
    print_info(f"Voice: {voice_status}")
    print_info(f"Type {Colors.BOLD}/help{Colors.RESET}{Colors.DIM} for commands, "
               f"{Colors.BOLD}/exit{Colors.RESET}{Colors.DIM} to quit")
    print(DIVIDER)
    print()

    # ── Greeting ────────────────────────────────────────
    if not args.no_greeting and config.get("ui.startup_greeting", True):
        spinner = Spinner("Waking up")
        spinner.start()
        greeting = engine.greeting()
        spinner.stop()
        print_jarvis(greeting)
        print()

    # ── Signal handling ─────────────────────────────────
    def handle_sigint(sig, frame):
        print()
        print_info("Powering down subsystems...")
        engine.shutdown()
        print_jarvis(f"Until next time, {config.user_title}.")
        sys.exit(0)

    signal.signal(signal.SIGINT, handle_sigint)

    # ── Main Loop ───────────────────────────────────────
    streaming = config.streaming and not args.no_stream

    while True:
        try:
            # Prompt
            user_input = input(
                f"\n  {Colors.BBLUE}You ▸{Colors.RESET} "
            ).strip()

            if not user_input:
                continue

            print()

            # ── Streaming mode ──
            if streaming and not user_input.startswith("/"):
                try:
                    sys.stdout.write(f"  {Colors.BCYAN}▎{Colors.RESET} ")
                    for token in engine.process_input_stream(user_input):
                        sys.stdout.write(token)
                        sys.stdout.flush()
                    print()  # newline after stream
                except OllamaError as e:
                    print_error(str(e))
                except KeyboardInterrupt:
                    print()
                    print_info("Response interrupted.")

            # ── Slash commands or non-streaming ──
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
                    engine.shutdown()
                    print_jarvis(
                        f"Powering down. All session data has been archived. "
                        f"Until next time, {config.user_title}."
                    )
                    break

                if response:
                    # Tool output gets special formatting
                    if user_input.startswith("/"):
                        print_tool_output(response)
                    else:
                        print_jarvis(response)

        except EOFError:
            print()
            engine.shutdown()
            print_jarvis(f"Session concluded. Until next time, {config.user_title}.")
            break
        except KeyboardInterrupt:
            print()
            continue


if __name__ == "__main__":
    main()

