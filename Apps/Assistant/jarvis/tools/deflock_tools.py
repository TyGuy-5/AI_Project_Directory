"""DeFlock / ALPR Surveillance Camera tool for J.A.R.V.I.S.

Provides `/deflock` CLI & chat directives backed by the local SQLite FTS5
`DeFlockStore` (`$JARVIS_HOME/deflock.db`) and live `DeFlockUpdater`.
"""

from __future__ import annotations

import json
import shlex
import subprocess
import sys
from pathlib import Path
from typing import Any

from ..deflock import (
    DEFAULT_GEOJSON_URL,
    DEFAULT_OVERPASS_URL,
    DeFlockStore,
    DeFlockUpdateError,
    DeFlockUpdater,
    geocode_place,
)
from .base import Tool, ToolResult

DEFAULT_MAP_URL = "http://127.0.0.1:5000/deflock"


def _resolve(ref: Any) -> Any:
    return ref() if callable(ref) else ref


def _parse_bbox(raw: str) -> tuple[float, float, float, float] | None:
    parts = [p.strip() for p in (raw or "").split(",")]
    if len(parts) != 4:
        return None
    try:
        vals = tuple(float(p) for p in parts)
    except ValueError:
        return None
    south, west, north, east = vals
    if not (-90.0 <= south <= 90.0 and -90.0 <= north <= 90.0 and -180.0 <= west <= 180.0 and -180.0 <= east <= 180.0):
        return None
    return (south, west, north, east)


def _format_camera_line(cam: dict[str, Any]) -> str:
    bits = [f"[{cam['id']}]", f"({cam['lat']:.5f}, {cam['lon']:.5f})"]
    if "distance_km" in cam:
        bits.append(f"{cam['distance_km']:.2f} km {cam.get('bearing_cardinal', '')}")
    if cam.get("manufacturer"):
        bits.append(cam["manufacturer"])
    if cam.get("operator"):
        bits.append(f"op={cam['operator']}")
    if cam.get("direction_deg") is not None:
        bits.append(f"facing {cam['direction_deg']:.0f}° {cam.get('direction_cardinal', '')}".strip())
    loc = ", ".join(p for p in (cam.get("street"), cam.get("city"), cam.get("state")) if p)
    if loc:
        bits.append(f"— {loc}")
    return " ".join(bits)


class DeFlockTool(Tool):
    """Search, inspect, update, import, export, and map DeFlock ALPR cameras."""

    name = "deflock"
    description = (
        "Search & map DeFlock ALPR cameras "
        "(status | search <q> | near <lat,lon> | show <id> | update | import <file> | export <file> | map)"
    )
    usage = (
        "/deflock [status | search <query> [--vendor V] [--operator O] [--state S] [--limit N] | "
        "near <lat,lon|place> [--radius km] [--limit N] | show <id> | "
        "update [geojson|overpass] [south,west,north,east] [--url URL] | "
        "import <path> | export <path> [query] | map [open]]"
    )

    def __init__(self, engine_ref: Any = None, store: DeFlockStore | None = None):
        self._engine_ref = engine_ref
        self._standalone_store = store

    def _store(self) -> DeFlockStore:
        if self._standalone_store is not None:
            return self._standalone_store
        eng = _resolve(self._engine_ref)
        if eng is not None and hasattr(eng, "deflock"):
            return eng.deflock
        self._standalone_store = DeFlockStore()
        return self._standalone_store

    def _updater(self) -> DeFlockUpdater:
        store = self._store()
        eng = _resolve(self._engine_ref)
        geojson_url = DEFAULT_GEOJSON_URL
        overpass_url = DEFAULT_OVERPASS_URL
        timeout = 45.0
        if eng is not None and hasattr(eng, "config"):
            geojson_url = str(eng.config.get("deflock.geojson_url", DEFAULT_GEOJSON_URL))
            overpass_url = str(eng.config.get("deflock.overpass_url", DEFAULT_OVERPASS_URL))
            timeout = float(eng.config.get("deflock.timeout_seconds", 45.0))
        return DeFlockUpdater(
            store,
            geojson_url=geojson_url,
            overpass_url=overpass_url,
            timeout=timeout,
        )

    def execute(self, args: str) -> ToolResult:
        raw = (args or "").strip()
        if not raw:
            return self._status()

        try:
            tokens = shlex.split(raw)
        except ValueError:
            tokens = raw.split()
        verb = tokens[0].lower()
        rest = tokens[1:]

        if verb in ("status", "stats"):
            return self._status()
        if verb == "search":
            return self._search(rest)
        if verb == "near":
            return self._near(rest)
        if verb in ("show", "get", "info"):
            return self._show(rest)
        if verb in ("update", "sync", "refresh"):
            return self._update(rest)
        if verb == "import":
            return self._import(rest)
        if verb == "export":
            return self._export(rest)
        if verb == "map":
            return self._map(rest)
        if verb == "clear":
            self._store().clear()
            return ToolResult(True, "DeFlock database cleared.")

        return ToolResult(
            success=False,
            output="",
            error=(
                f"Unknown /deflock subcommand '{verb}'. "
                "Use: status, search, near, show, update, import, export, map, clear."
            ),
        )

    def _status(self) -> ToolResult:
        st = self._store().stats()
        size_kb = st["db_size_bytes"] / 1024.0
        lines = [
            "DeFlock ALPR Database Status:",
            f"  Indexed cameras: {st['total_cameras']:,}",
            f"  Database path:   {st['db_path']} ({size_kb:.1f} KB)",
            f"  Last updated:    {st['last_synced_iso'] or 'never (run /deflock update)'}",
            f"  Source:          {st['source_name'] or 'none'}",
            f"  Map HUD URL:     {DEFAULT_MAP_URL}",
        ]
        if st["regions"]:
            reg_str = ", ".join(f"{k}={v:,}" for k, v in st["regions"].items())
            lines.append(f"  Regions:         {reg_str}")
        if st["top_manufacturers"]:
            mfr_str = ", ".join(f"{m['name']} ({m['count']})" for m in st["top_manufacturers"][:5])
            lines.append(f"  Top vendors:     {mfr_str}")
        if st["top_operators"]:
            op_str = ", ".join(f"{o['name']} ({o['count']})" for o in st["top_operators"][:5])
            lines.append(f"  Top operators:   {op_str}")
        if st["last_error"]:
            lines.append(f"  Last error:      {st['last_error']}")
        lines.append("  Attribution:     © OpenStreetMap contributors (ODbL 1.0) — crowdsourced locations only.")
        return ToolResult(True, "\n".join(lines))

    def _search(self, tokens: list[str]) -> ToolResult:
        q_parts: list[str] = []
        manufacturer = ""
        operator = ""
        state = ""
        city = ""
        limit = 20

        i = 0
        while i < len(tokens):
            tok = tokens[i]
            if tok in ("--vendor", "--manufacturer", "-m") and i + 1 < len(tokens):
                manufacturer = tokens[i + 1]
                i += 2
            elif tok in ("--operator", "-o") and i + 1 < len(tokens):
                operator = tokens[i + 1]
                i += 2
            elif tok in ("--state", "-s") and i + 1 < len(tokens):
                state = tokens[i + 1]
                i += 2
            elif tok in ("--city", "-c") and i + 1 < len(tokens):
                city = tokens[i + 1]
                i += 2
            elif tok in ("--limit", "-n") and i + 1 < len(tokens):
                try:
                    limit = max(1, min(200, int(tokens[i + 1])))
                except ValueError:
                    return ToolResult(False, "", error=f"Invalid --limit value: {tokens[i + 1]}")
                i += 2
            else:
                q_parts.append(tok)
                i += 1

        query = " ".join(q_parts).strip()
        res = self._store().search(
            query,
            manufacturer=manufacturer,
            operator=operator,
            state=state,
            city=city,
            limit=limit,
        )
        if not res["cameras"]:
            hint = ""
            if self._store().stats()["total_cameras"] == 0:
                hint = " Database is empty — run `/deflock update` or `/deflock import <file>` first."
            return ToolResult(True, f"No matching ALPR cameras found.{hint}")

        lines = [
            f"DeFlock Search ({len(res['cameras'])} of {res['total']:,} matching):"
        ]
        for cam in res["cameras"]:
            lines.append("  " + _format_camera_line(cam))
        return ToolResult(True, "\n".join(lines))

    def _near(self, tokens: list[str]) -> ToolResult:
        radius_km = 10.0
        limit = 20
        place_parts: list[str] = []

        i = 0
        while i < len(tokens):
            tok = tokens[i]
            if tok in ("--radius", "-r") and i + 1 < len(tokens):
                try:
                    radius_km = float(tokens[i + 1])
                except ValueError:
                    return ToolResult(False, "", error=f"Invalid --radius value: {tokens[i + 1]}")
                i += 2
            elif tok in ("--limit", "-n") and i + 1 < len(tokens):
                try:
                    limit = max(1, min(200, int(tokens[i + 1])))
                except ValueError:
                    return ToolResult(False, "", error=f"Invalid --limit value: {tokens[i + 1]}")
                i += 2
            else:
                place_parts.append(tok)
                i += 1

        target = " ".join(place_parts).strip()
        if not target:
            return ToolResult(False, "", error="Usage: /deflock near <lat,lon | place> [--radius km] [--limit N]")

        try:
            geo = geocode_place(target)
        except DeFlockUpdateError as exc:
            return ToolResult(False, "", error=str(exc))

        cams = self._store().nearby(geo["lat"], geo["lon"], radius_km=radius_km, limit=limit)
        if not cams:
            return ToolResult(
                True,
                f"No indexed ALPR cameras within {radius_km:.1f} km of {geo['display_name']}.",
            )
        lines = [
            f"ALPR Cameras near {geo['display_name']} (≤ {radius_km:.1f} km, showing {len(cams)}):"
        ]
        for cam in cams:
            lines.append("  " + _format_camera_line(cam))
        return ToolResult(True, "\n".join(lines))

    def _show(self, tokens: list[str]) -> ToolResult:
        if not tokens:
            return ToolResult(False, "", error="Usage: /deflock show <camera_id_or_osm_id>")
        cam = self._store().get_camera(tokens[0])
        if cam is None:
            return ToolResult(False, "", error=f"Camera '{tokens[0]}' not found in local DeFlock database.")
        direction_str = (
            f"{cam['direction_deg']:.1f}° {cam['direction_cardinal']}".strip()
            if cam["direction_deg"] is not None
            else "unknown"
        )
        lines = [
            f"Camera {cam['id']}:",
            f"  OSM ID:        {cam['osm_id'] or 'n/a'}",
            f"  Coordinates:   {cam['lat']:.6f}, {cam['lon']:.6f}",
            f"  Region:        {cam['region']}",
            f"  Manufacturer:  {cam['manufacturer'] or 'unknown'}",
            f"  Model:         {cam['model'] or 'unknown'}",
            f"  Operator:      {cam['operator'] or 'unknown'}",
            f"  Camera type:   {cam['camera_type'] or 'unknown'}",
            f"  Direction:     {direction_str}",
            f"  Zone:          {cam['zone'] or 'unknown'}",
            f"  Location:      {', '.join(p for p in (cam['street'], cam['city'], cam['state']) if p) or 'unknown'}",
            f"  Ref:           {cam['ref'] or 'n/a'}",
            f"  Last verified: {cam['last_verified'] or 'not recorded'}",
            f"  OSM timestamp: {cam['osm_timestamp'] or 'n/a'}",
            f"  Source:        {cam['source'] or 'n/a'}",
        ]
        if cam.get("tags"):
            lines.append("  Tags:          " + json.dumps(cam["tags"], ensure_ascii=False))
        return ToolResult(True, "\n".join(lines))

    def _update(self, tokens: list[str]) -> ToolResult:
        mode = "auto"
        custom_url: str | None = None
        bbox: tuple[float, float, float, float] | None = None

        i = 0
        while i < len(tokens):
            tok = tokens[i]
            low = tok.lower()
            if tok == "--url" and i + 1 < len(tokens):
                custom_url = tokens[i + 1]
                i += 2
            elif low in ("auto", "geojson", "bulk", "overpass"):
                mode = "geojson" if low == "bulk" else low
                i += 1
            else:
                parsed = _parse_bbox(tok)
                if parsed is not None:
                    bbox = parsed
                    i += 1
                else:
                    return ToolResult(
                        False,
                        "",
                        error=f"Unrecognized update argument '{tok}'. Pass mode (auto|geojson|overpass), bbox south,west,north,east, or --url <url>.",
                    )

        updater = self._updater()
        try:
            if mode == "overpass":
                if bbox is None:
                    return ToolResult(
                        False,
                        "",
                        error="Overpass update requires a bounding box: /deflock update overpass south,west,north,east",
                    )
                res = updater.sync_overpass(bbox)
            elif mode == "geojson":
                res = updater.sync_geojson(url=custom_url)
            else:
                res = updater.sync_auto(bbox=bbox, url=custom_url)
        except DeFlockUpdateError as exc:
            return ToolResult(False, "", error=f"DeFlock sync failed: {exc}")

        lines = [
            f"DeFlock database updated ({res['source_name']}):",
            f"  Fetched: {res['fetched_count']:,}",
            f"  Upserted: {res['upserted']:,} (skipped {res['skipped']:,})",
            f"  Total indexed: {res['total']:,}",
            f"  Synced at: {res['synced_at']}",
        ]
        if res.get("fallback_from"):
            lines.append(f"  Note: fell back from bulk feed ({res['fallback_from']})")
        return ToolResult(True, "\n".join(lines))

    def _import(self, tokens: list[str]) -> ToolResult:
        if not tokens:
            return ToolResult(False, "", error="Usage: /deflock import <path-to-geojson-json-or-csv>")
        path = tokens[0]
        try:
            res = self._updater().import_file(path)
        except DeFlockUpdateError as exc:
            return ToolResult(False, "", error=f"Import failed: {exc}")
        return ToolResult(
            True,
            f"Imported {res['upserted']:,} ALPR cameras from {path} (skipped {res['skipped']:,}, total indexed: {res['total']:,}).",
        )

    def _export(self, tokens: list[str]) -> ToolResult:
        if not tokens:
            return ToolResult(False, "", error="Usage: /deflock export <output.geojson> [query]")
        out_path = Path(tokens[0]).expanduser().resolve()
        query = " ".join(tokens[1:]).strip()
        store = self._store()
        res = store.search(query, limit=2000)
        fc = store.export_geojson(res["cameras"])
        try:
            out_path.parent.mkdir(parents=True, exist_ok=True)
            out_path.write_text(json.dumps(fc, indent=2, ensure_ascii=False), encoding="utf-8")
        except OSError as exc:
            return ToolResult(False, "", error=f"Export failed: {exc}")
        return ToolResult(
            True,
            f"Exported {len(fc['features']):,} camera features to {out_path}.",
        )

    def _map(self, tokens: list[str]) -> ToolResult:
        if tokens and tokens[0].lower() == "open":
            cmd = ["open", DEFAULT_MAP_URL] if sys.platform == "darwin" else ["xdg-open", DEFAULT_MAP_URL]
            try:
                proc = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
                if proc.returncode == 0:
                    return ToolResult(True, f"Opened DeFlock Map HUD: {DEFAULT_MAP_URL}")
            except Exception as exc:
                return ToolResult(False, "", error=f"Could not open browser ({exc}). Visit: {DEFAULT_MAP_URL}")
        return ToolResult(
            True,
            f"DeFlock Interactive Map HUD: {DEFAULT_MAP_URL}\n"
            f"(Run `python3 -m jarvis.web.app` if the Web HUD is not already running, or `/deflock map open`.)",
        )


__all__ = ["DEFAULT_MAP_URL", "DeFlockTool"]
