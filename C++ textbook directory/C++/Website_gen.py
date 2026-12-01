import asyncio
import sys
import os
import time
import json
import psutil
import httpx
import shutil
from datetime import datetime
from collections import deque
from pathlib import Path

from textual.app import App, ComposeResult
from textual.containers import Container, Vertical, Horizontal, VerticalScroll
from textual.widgets import Header, Footer, TextArea, Static, Button, Input, Markdown, Label, TabbedContent, TabPane
from textual.reactive import reactive
from textual.message import Message
from textual import work

# --- CONFIGURATION & PERSONAS ---

CONFIG = {
    "model": "llama3",  # Change to "mistral" or "gemma" if preferred
    "api_url": "http://localhost:11434/v1/chat/completions",
    "context_limit": 4096,
    "max_history_messages": 10,
    "mission_report_interval": 30,
}

PERSONAS = {
    "Socratic Sage": {
        "system": "You are a Socratic tutor for C++. Never give the direct answer. "
                  "Ask probing questions to guide the student. Use analogies involving architecture and biology. "
                  "Be patient and philosophical.",
        "greeting": "Greetings, Initiate. The path to memory safety is long. What concept shall we examine?"
    },
    "Drill Sergeant": {
        "system": "You are Drill Sergeant Syntax. You are loud, strict, and demanding. "
                  "Use uppercase words for emphasis. Do not tolerate warnings. "
                  "Your goal is to harden the recruit's coding discipline.",
        "greeting": "ON YOUR FEET! DROP AND GIVE ME 20 LINES OF VALID C++! WHAT IS YOUR MALFUNCTION?"
    },
    "Code Buddy": {
        "system": "You are a chill peer programmer. Use emojis, slang, and be super encouraging. "
                  "Focus on making it fun. If they fail, say 'We'll get it next time'.",
        "greeting": "Yo! Ready to crush some bugs? Let's get this C++ bread 🍞."
    }
}

CURRICULUM = {
    "1_intro": "# Chapter 1: The Entry Point\n\nEvery C++ program begins with `main`. It is the heartbeat of your application.\n\n**Task:** Write a program that prints 'System Online' to the console.",
    "2_variables": "# Chapter 2: Memory Vessels\n\nVariables are named storage locations. In C++, we must declare the type.\n\n**Task:** Declare an `int` named `power_level` and set it to 9001.",
    "3_loops": "# Chapter 3: The Infinite Cycle\n\nLoops allow us to repeat logic. The `for` loop is the scalpel of iteration.\n\n**Task:** Create a loop that counts down from 10 to 0."
}

# --- BACKEND LOGIC ---

class MissionControl:
    """Handles metrics, reporting, and resource monitoring."""
    def __init__(self):
        self.metrics = {
            "start_time": time.time(),
            "api_calls": 0,
            "total_tokens_in": 0,
            "total_tokens_out": 0,
            "errors": 0,
            "compilations": 0,
            "successful_runs": 0,
            "api_latencies":
        }
        self.running = True
        self.report_path = Path("mission_report.txt")

    def log_api_call(self, duration, tokens_in, tokens_out):
        self.metrics["api_calls"] += 1
        self.metrics["api_latencies"].append(duration)
        self.metrics["total_tokens_in"] += tokens_in
        self.metrics["total_tokens_out"] += tokens_out

    def log_compilation(self, success: bool):
        self.metrics["compilations"] += 1
        if success:
            self.metrics["successful_runs"] += 1

    def get_snapshot(self):
        process = psutil.Process(os.getpid())
        mem_info = process.memory_info()
        avg_latency = sum(self.metrics["api_latencies"]) / len(self.metrics["api_latencies"]) if self.metrics["api_latencies"] else 0
        
        return (
            f"--- MISSION REPORT [LIVE] ---\n"
            f"Timestamp: {datetime.now().isoformat()}\n"
            f"Uptime: {int(time.time() - self.metrics['start_time'])}s\n"
            f"Memory Usage: {mem_info.rss / 1024 / 1024:.2f} MB\n"
            f"API Calls: {self.metrics['api_calls']} (Avg Latency: {avg_latency:.2f}s)\n"
            f"Compilations: {self.metrics['compilations']} (Success Rate: {self.metrics['successful_runs']}/{self.metrics['compilations']})\n"
            f"Errors: {self.metrics['errors']}\n"
        )

    def write_final_report(self):
        avg_latency = sum(self.metrics["api_latencies"]) / len(self.metrics["api_latencies"]) if self.metrics["api_latencies"] else 0
        
        analysis = (
            f"\n\n=== FINAL COMPREHENSIVE ANALYSIS ===\n"
            f"Total Duration: {int(time.time() - self.metrics['start_time'])} seconds\n"
            f"Total Token Throughput: {self.metrics['total_tokens_in'] + self.metrics['total_tokens_out']} tokens\n"
            f"Performance vs Baseline:\n"
            f"  - API Latency: {avg_latency:.2f}s " + ("(Optimal)" if avg_latency < 2.0 else "(High - Consider smaller quantization)") + "\n"
            f"  - Stability: " + ("Perfect" if self.metrics['errors'] == 0 else f"{self.metrics['errors']} faults detected") + "\n"
            f"\nRecommendations:\n"
            f"1. If latency > 3s, switch to a q4_0 quantized model or 'phi3' for faster inference on M4.\n"
            f"2. Memory usage peaked at {psutil.Process(os.getpid()).memory_info().peak_wset / 1024 / 1024:.2f} MB. "
            f"Ensure 16GB RAM for optimal caching if using Llama3-8B.\n"
        )
        
        with open(self.report_path, "a") as f:
            f.write(analysis)

class LLMClient:
    """Manages Ollama interaction with sliding window memory."""
    def __init__(self, mission_control):
        self.mc = mission_control
        self.history = deque(maxlen=CONFIG["max_history_messages"])
        self.system_prompt = PERSONAS["system"]
        
    def set_persona(self, persona_name):
        if persona_name in PERSONAS:
            self.system_prompt = PERSONAS[persona_name]["system"]
            # Clear history to reset context for new persona
            self.history.clear()
            return PERSONAS[persona_name]["greeting"]
        return "System error: Persona not found."

    async def query(self, user_input, code_context=""):
        # Construct the context-aware prompt
        full_input = f"{user_input}\n\n:\n```cpp\n{code_context}\n```"
        self.history.append({"role": "user", "content": full_input})
        
        # Prepare payload with sliding window
        messages = [{"role": "system", "content": self.system_prompt}] + list(self.history)
        
        start_t = time.time()
        try:
            async with httpx.AsyncClient() as client:
                response = await client.post(
                    CONFIG["api_url"],
                    json={"model": CONFIG["model"], "messages": messages, "stream": False},
                    timeout=60.0
                )
                response.raise_for_status()
                data = response.json()
                
                content = data['choices']['message']['content']
                # Simple heuristic for token usage (Ollama doesn't always return usage metadata perfectly for all models)
                tokens_in = len(str(messages)) / 4
                tokens_out = len(content) / 4
                
                self.mc.log_api_call(time.time() - start_t, tokens_in, tokens_out)
                self.history.append({"role": "assistant", "content": content})
                return content
                
        except Exception as e:
            self.mc.metrics["errors"] += 1
            return f"**Communication Failure:** {str(e)}. Ensure Ollama is running (`ollama serve`)."

# --- UI COMPONENTS ---

class ChatBubble(Static):
    """A widget to display a single chat message."""
    pass

class CppTutor(App):
    CSS = """
    Screen {
        layout: grid;
        grid-size: 2 2;
        grid-columns: 1fr 1fr;
        grid-rows: 2fr 1fr;
    }
    
    #sidebar {
        row-span: 2;
        background: $panel;
        border-right: heavy $accent;
        padding: 1;
    }
    
    #chat-area {
        column-span: 1;
        row-span: 1;
        border-bottom: solid $secondary;
        padding: 1;
    }
    
    #code-area {
        column-span: 1;
        row-span: 1;
        padding: 1;
    }
    
   .box {
        height: 100%;
        border: solid green;
    }
    
    Markdown {
        margin-bottom: 1;
    }
    
    #output-log {
        height: 100%;
        background: $black;
        color: $green;
        border: solid $accent;
    }
    
   .user-msg {
        background: $primary-darken-2;
        color: white;
        padding: 1;
        margin: 1;
        text-align: right;
    }
    
   .ai-msg {
        background: $secondary-darken-2;
        color: white;
        padding: 1;
        margin: 1;
        text-align: left;
    }
    """

    # Reactive variables for UI updates
    current_chapter = reactive("1_intro")
    
    def __init__(self):
        super().__init__()
        self.mission_control = MissionControl()
        self.brain = LLMClient(self.mission_control)
        self.code_file = Path("temp_mission.cpp")
        self.exec_file = Path("temp_mission")

    def compose(self) -> ComposeResult:
        """Create child widgets for the app."""
        yield Header(show_clock=True)
        
        # Left Column: Curriculum & Settings
        with Container(id="sidebar"):
            yield Label("[b]MISSION PARAMETERS[/b]")
            yield Button("Chapter 1: Entry Point", id="btn_ch1", classes="w-100")
            yield Button("Chapter 2: Variables", id="btn_ch2", classes="w-100")
            yield Button("Chapter 3: Loops", id="btn_ch3", classes="w-100")
            
            yield Label("\n[b]PERSONA CONFIG[/b]")
            yield Button("Drill Sergeant", id="p_drill", variant="error", classes="w-100")
            yield Button("Socratic Sage", id="p_sage", variant="primary", classes="w-100")
            yield Button("Code Buddy", id="p_buddy", variant="success", classes="w-100")
            
            yield Label("\n[b]MISSION STATUS[/b]")
            self.status_display = Markdown("Initializing...")
            yield self.status_display

        # Top Right: Chat Interface
        with VerticalScroll(id="chat-area"):
            self.chat_container = Vertical(id="messages")
            yield self.chat_container
            self.chat_input = Input(placeholder="Ask for guidance...")
            yield self.chat_input

        # Bottom Right: Code Forge
        with TabbedContent(id="code-area"):
            with TabPane("Code Editor"):
                # M4 Optimization: Textual's TextArea uses tree-sitter (rust) if available, fast on M4
                self.editor = TextArea.code_editor(language="cpp", theme="monokai")
                self.editor.text = "// Write your C++ code here\n#include <iostream>\n\nint main() {\n    return 0;\n}"
                yield self.editor
                yield Button("COMPILE & EXECUTE", id="run_code", variant="warning")
            
            with TabPane("Terminal Output"):
                self.output_log = TextArea(read_only=True, id="output-log")
                yield self.output_log

        yield Footer()

    async def on_mount(self):
        """Called when app starts."""
        self.set_interval(CONFIG["mission_report_interval"], self.update_mission_report)
        self.update_content(CURRICULUM["1_intro"])
        self.add_chat_message("System", "Select a persona to begin training.")

    async def on_button_pressed(self, event: Button.Pressed) -> None:
        """Handle UI interactions."""
        btn_id = event.button.id
        
        # Curriculum Navigation
        if btn_id == "btn_ch1": self.update_content(CURRICULUM["1_intro"])
        elif btn_id == "btn_ch2": self.update_content(CURRICULUM["2_variables"])
        elif btn_id == "btn_ch3": self.update_content(CURRICULUM["3_loops"])
        
        # Persona Switching
        elif btn_id in ["p_drill", "p_sage", "p_buddy"]:
            name = {
                "p_drill": "Drill Sergeant",
                "p_sage": "Socratic Sage",
                "p_buddy": "Code Buddy"
            }[btn_id]
            greeting = self.brain.set_persona(name)
            self.add_chat_message("AI", greeting)
            
        # Code Execution
        elif btn_id == "run_code":
            self.run_code_task()

    @work(exclusive=True)
    async def run_code_task(self):
        """Compiles and runs C++ code asynchronously."""
        code = self.editor.text
        self.output_log.text = ">> Compiling..."
        
        # Write source to disk
        with open(self.code_file, "w") as f:
            f.write(code)

        try:
            # 1. Compile
            compile_proc = await asyncio.create_subprocess_exec(
                "g++", "-std=c++17", str(self.code_file), "-o", str(self.exec_file),
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE
            )
            _, stderr = await compile_proc.communicate()

            if compile_proc.returncode!= 0:
                error_msg = stderr.decode()
                self.output_log.text = f"COMPILATION FAILED:\n{error_msg}"
                self.mission_control.log_compilation(False)
                # Auto-feed error to AI
                await self.ask_ai_for_help(f"I got this compiler error:\n{error_msg}")
                return

            # 2. Execute
            self.output_log.text += "\n>> Compilation Successful. Executing...\n"
            start_exec = time.time()
            
            try:
                exec_proc = await asyncio.create_subprocess_exec(
                    str(f"./{self.exec_file}"),
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE
                )
                # 3 second timeout for infinite loops
                stdout, stderr = await asyncio.wait_for(exec_proc.communicate(), timeout=3.0)
                
                output = stdout.decode() + stderr.decode()
                self.output_log.text = f">> OUTPUT:\n{output}\n>> EXIT CODE: {exec_proc.returncode}"
                self.mission_control.log_compilation(True)
                
            except asyncio.TimeoutError:
                exec_proc.kill()
                self.output_log.text = ">> ERROR: Execution Timed Out (Infinite Loop?)"
                self.mission_control.metrics["errors"] += 1

        except Exception as e:
            self.output_log.text = f"SYSTEM ERROR: {e}"

    async def on_input_submitted(self, event: Input.Submitted):
        """Handle chat input."""
        user_text = event.value
        self.chat_input.value = ""
        self.add_chat_message("User", user_text)
        await self.ask_ai_for_help(user_text)

    async def ask_ai_for_help(self, prompt):
        """Background worker to query LLM."""
        self.chat_container.mount(Label("AI is thinking...", classes="ai-msg"))
        # Scroll to bottom
        response = await self.brain.query(prompt, self.editor.text)
        
        # Remove "thinking" label (last child)
        self.chat_container.children[-1].remove()
        self.add_chat_message("AI", response)

    def add_chat_message(self, sender, text):
        """Adds a message widget to the chat area."""
        css_class = "user-msg" if sender == "User" else "ai-msg"
        msg = Markdown(f"**{sender}:** {text}", classes=css_class)
        self.chat_container.mount(msg)
        # Auto scroll to newest
        self.chat_container.scroll_end(animate=False)

    def update_content(self, markdown_text):
        """Updates the sidebar/instruction area."""
        self.add_chat_message("System", f"Loaded new chapter.")
        # In a real app, update a dedicated markdown widget
        # Here we just inject it into chat for context
        self.chat_container.mount(Markdown(markdown_text, classes="ai-msg"))

    def update_mission_report(self):
        """Periodic background task."""
        snapshot = self.mission_control.get_snapshot()
        
        # Update UI
        self.status_display.update(snapshot)
        
        # Update File (Atomic write simulation)
        temp_path = self.mission_control.report_path.with_suffix(".tmp")
        with open(temp_path, "w") as f:
            f.write(snapshot)
        os.replace(temp_path, self.mission_control.report_path)

    def on_unmount(self):
        """Cleanup on exit."""
        self.mission_control.write_final_report()
        # Clean up temp files
        if self.code_file.exists(): self.code_file.unlink()
        if self.exec_file.exists(): self.exec_file.unlink()

if __name__ == "__main__":
    app = CppTutor()
    app.run()