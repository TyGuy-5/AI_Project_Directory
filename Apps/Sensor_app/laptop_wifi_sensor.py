#!/usr/bin/env python3
"""
Laptop Wi-Fi RSSI Sensor Server for Sensor Hub (Zero Dependencies, Python 3.8+)
Streams real-time Hampel-filtered RSSI, motion energy, Z-score, and room state over SSE.
"""

from __future__ import annotations

import argparse
import json
import math
import platform
import queue
import random
import re
import socket
import statistics
import subprocess
import threading
import time
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

# ---------------------------------------------------------------------------
# Platform Wi-Fi RSSI Readers (Zero external packages)
# ---------------------------------------------------------------------------


def get_local_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"


def read_rssi_macos() -> float | None:
    """Reads live Signal/Noise from system_profiler without sudo."""
    try:
        out = subprocess.check_output(
            ["system_profiler", "SPAirPortDataType"],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=3.5,
        )
        m = re.search(r"Signal\s*/\s*Noise:\s*(-?\d+)\s*dBm", out)
        if m:
            return float(m.group(1))
    except Exception:
        pass
    return None


def read_rssi_windows() -> float | None:
    """Reads live RSSI or Signal % via netsh wlan."""
    try:
        out = subprocess.check_output(
            ["netsh", "wlan", "show", "interfaces"],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=1.5,
        )
        # Windows 11 often exposes true dBm directly as 'Rssi'
        m_rssi = re.search(r"\bRssi\s*:\s*(-?\d+)", out, re.IGNORECASE)
        if m_rssi:
            return float(m_rssi.group(1))
        # Fallback: convert Signal percentage (0-100%) to approximate dBm
        m_sig = re.search(r"\bSignal\s*:\s*(\d+)\s*%", out, re.IGNORECASE)
        if m_sig:
            pct = float(m_sig.group(1))
            return (pct / 2.0) - 100.0
    except Exception:
        pass
    return None


def read_rssi_linux() -> float | None:
    """Reads live connected RSSI via /proc/net/wireless or iw."""
    try:
        with open("/proc/net/wireless", "r", encoding="utf-8") as f:
            for line in f.readlines()[2:]:
                parts = line.split()
                if len(parts) >= 4:
                    val = float(parts[3].rstrip("."))
                    return val if val < 0 else (val - 256.0)
    except Exception:
        pass
    try:
        out = subprocess.check_output(
            ["iw", "dev"], stderr=subprocess.DEVNULL, text=True, timeout=1.5
        )
        m_if = re.search(r"Interface\s+(\S+)", out)
        if m_if:
            link = subprocess.check_output(
                ["iw", "dev", m_if.group(1), "link"],
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=1.5,
            )
            m_sig = re.search(r"signal:\s*(-?\d+(?:\.\d+)?)\s*dBm", link)
            if m_sig:
                return float(m_sig.group(1))
    except Exception:
        pass
    return None


def read_ping_rtt_ms(target: str) -> float | None:
    """Universal fallback: returns router ping RTT in milliseconds (NOT Wi-Fi RSSI dBm)."""
    system = platform.system().lower()
    cmd = (
        ["ping", "-n", "1", "-w", "500", target]
        if system == "windows"
        else ["ping", "-c", "1", "-W", "1", target]
    )
    try:
        out = subprocess.check_output(
            cmd, stderr=subprocess.DEVNULL, text=True, timeout=1.5
        )
        m = re.search(r"time[=<]\s*(\d+(?:\.\d+)?)\s*ms", out, re.IGNORECASE)
        if m:
            return float(m.group(1))
    except Exception:
        pass
    return None


def detect_gateway() -> str:
    ip = get_local_ip()
    parts = ip.split(".")
    return f"{parts[0]}.{parts[1]}.{parts[2]}.1" if len(parts) == 4 else "192.168.1.1"


# ---------------------------------------------------------------------------
# RavenScope-Inspired DSP Engine
# ---------------------------------------------------------------------------


class RSSISignalEngine:
    def __init__(self, calibration_samples: int = 25):
        self.calibration_samples = calibration_samples
        self.lock = threading.Lock()
        self.reset()

    def reset(self) -> None:
        with self.lock:
            self.hampel_buf: deque[float] = deque(maxlen=9)
            self.residual_buf: deque[float] = deque(maxlen=10)
            self.cal_energies: list[float] = []
            self.baseline_rssi: float | None = None
            self.cal_median = 0.25
            self.cal_mad = 0.15
            self.is_calibrating = True
            self.state = "EMPTY"
            self.smoothed_energy = 0.0
            self.z_score = 0.0
            self.anomaly = False
            self.anomaly_until = 0.0

    def _hampel_filter(self, val: float) -> float:
        self.hampel_buf.append(val)
        if len(self.hampel_buf) < 5:
            return val
        med = statistics.median(self.hampel_buf)
        mad = statistics.median(abs(x - med) for x in self.hampel_buf)
        sigma = max(1.4826 * mad, 0.25)
        return med if abs(val - med) > 3.0 * sigma else val

    def update(self, raw_value: float, backend_name: str, metric_unit: str = "dBm") -> dict:
        now = time.time()
        with self.lock:
            clean_val = self._hampel_filter(raw_value)
            # Freeze baseline unless calibrating or room reads EMPTY so a still person is never absorbed!
            if self.baseline_rssi is None:
                self.baseline_rssi = clean_val
            elif self.is_calibrating:
                alpha = 0.12
                self.baseline_rssi = (alpha * clean_val) + ((1.0 - alpha) * self.baseline_rssi)
            elif self.state == "EMPTY":
                alpha = 0.01  # Ultra-slow thermal/router drift tracking only when unoccupied
                self.baseline_rssi = (alpha * clean_val) + ((1.0 - alpha) * self.baseline_rssi)

            residual = abs(clean_val - self.baseline_rssi)
            self.residual_buf.append(residual)
            rms_energy = math.sqrt(
                sum(r * r for r in self.residual_buf) / len(self.residual_buf)
            )

            # Calibration phase (quiet room baseline)
            cal_progress = 1.0
            if self.is_calibrating:
                self.cal_energies.append(rms_energy)
                cal_progress = min(
                    1.0, len(self.cal_energies) / self.calibration_samples
                )
                if len(self.cal_energies) >= self.calibration_samples:
                    self.cal_median = statistics.median(self.cal_energies)
                    mad = statistics.median(
                        abs(x - self.cal_median) for x in self.cal_energies
                    )
                    self.cal_mad = max(1.4826 * mad, 0.12)
                    self.is_calibrating = False

            # Robust Z-score & normalized energy [0..1]
            raw_z = max(0.0, (rms_energy - self.cal_median) / self.cal_mad)
            self.z_score = (self.z_score * 0.65) + (raw_z * 0.35)
            norm_energy = min(1.0, self.z_score / 8.0)
            self.smoothed_energy = (self.smoothed_energy * 0.65) + (norm_energy * 0.35)

            # Anomaly alarm with cooldown
            if not self.is_calibrating and self.z_score >= 5.5:
                self.anomaly_until = now + 3.0
            self.anomaly = now < self.anomaly_until

            # Hysteretic room state machine (EMPTY / STILL / MOTION / ACTIVE)
            if not self.is_calibrating:
                e = self.smoothed_energy
                if self.state == "EMPTY":
                    if e > 0.50:
                        self.state = "ACTIVE"
                    elif e > 0.22:
                        self.state = "MOTION"
                    elif e > 0.10:
                        self.state = "STILL"
                elif self.state == "STILL":
                    if e > 0.50:
                        self.state = "ACTIVE"
                    elif e > 0.20:
                        self.state = "MOTION"
                    elif e < 0.06:
                        self.state = "EMPTY"
                elif self.state == "MOTION":
                    if e > 0.55:
                        self.state = "ACTIVE"
                    elif e < 0.12:
                        self.state = "STILL"
                elif self.state == "ACTIVE":
                    if e < 0.32:
                        self.state = "MOTION"

            return {
                "timestamp": now,
                "backend": backend_name,
                "metric_unit": metric_unit,
                "rssi": round(clean_val, 2) if metric_unit == "dBm" else None,
                "rtt_ms": round(clean_val, 2) if metric_unit == "ms" else None,
                "baseline_rssi": round(self.baseline_rssi, 2),
                "motion_energy": round(self.smoothed_energy, 4),
                "z_score": round(self.z_score, 2),
                "state": "CALIBRATING" if self.is_calibrating else self.state,
                "anomaly": self.anomaly,
                "calibrating": self.is_calibrating,
                "calibration_progress": round(cal_progress, 2),
            }


# ---------------------------------------------------------------------------
# SSE Broadcast Hub & HTTP Server
# ---------------------------------------------------------------------------

clients: list[queue.Queue] = []
clients_lock = threading.Lock()
engine = RSSISignalEngine()
latest_frame: dict = {}


def broadcast(payload: dict) -> None:
    global latest_frame
    latest_frame = payload
    msg = f"data: {json.dumps(payload)}\n\n".encode("utf-8")
    with clients_lock:
        dead = []
        for q in clients:
            try:
                q.put_nowait(msg)
            except queue.Full:
                dead.append(q)
        for q in dead:
            clients.remove(q)


class SensorHTTPHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        return  # Keep terminal clean

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Accept")
        self.end_headers()

    def do_GET(self):
        path = urlparse(self.path).path
        if path == "/events":
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "keep-alive")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()

            q: queue.Queue = queue.Queue(maxsize=32)
            with clients_lock:
                clients.append(q)
            try:
                if latest_frame:
                    initial = f"data: {json.dumps(latest_frame)}\n\n".encode("utf-8")
                    self.wfile.write(initial)
                    self.wfile.flush()
                while True:
                    chunk = q.get()
                    self.wfile.write(chunk)
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError, OSError):
                pass
            finally:
                with clients_lock:
                    if q in clients:
                        clients.remove(q)
        elif path == "/status":
            body = json.dumps(latest_frame).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        path = urlparse(self.path).path
        if path == "/recalibrate":
            engine.reset()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(b'{"ok":true}')
        else:
            self.send_response(404)
            self.end_headers()


def sampler_loop(backend: str, interval: float, ping_host: str) -> None:
    system = platform.system().lower()
    phase = 0.0
    while True:
        t0 = time.time()
        rssi = None
        label = backend

        if backend == "simulate":
            phase += interval
            walk = max(0.0, math.sin(phase * 0.45)) * (3.5 * math.sin(phase * 3.8))
            val = -54.0 + walk + random.uniform(-0.35, 0.35)
            label = "SIMULATOR"
            unit = "dBm"
        elif backend == "ping":
            val = read_ping_rtt_ms(ping_host)
            label = f"PING RTT ({ping_host})"
            unit = "ms"
        else:
            unit = "dBm"
            if system == "darwin":
                val = read_rssi_macos()
                label = "macOS Wi-Fi"
            elif system == "windows":
                val = read_rssi_windows()
                label = "Windows Wi-Fi"
            else:
                val = read_rssi_linux()
                label = "Linux Wi-Fi"
            if val is None:
                val = read_ping_rtt_ms(ping_host)
                label = f"PING RTT FALLBACK ({ping_host})"
                unit = "ms"

        if val is not None:
            frame = engine.update(val, label, metric_unit=unit)
            broadcast(frame)

        elapsed = time.time() - t0
        time.sleep(max(0.05, interval - elapsed))


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Laptop Wi-Fi RSSI Sensor Server for Sensor Hub"
    )
    parser.add_argument("--port", type=int, default=8731)
    parser.add_argument(
        "--interval", type=float, default=0.25, help="Sample interval in seconds"
    )
    parser.add_argument(
        "--backend", choices=["auto", "ping", "simulate"], default="auto"
    )
    parser.add_argument("--ping-host", default=detect_gateway())
    args = parser.parse_args()

    t = threading.Thread(
        target=sampler_loop,
        args=(args.backend, args.interval, args.ping_host),
        daemon=True,
    )
    t.start()

    ip = get_local_ip()
    print(f"Wi-Fi Sensor running [{args.backend}]")
    print(f"Enter this address in Sensor Hub (Wi-Fi RSSI Radar): {ip}:{args.port}")

    server = ThreadingHTTPServer(("0.0.0.0", args.port), SensorHTTPHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        server.shutdown()


if __name__ == "__main__":
    main()
