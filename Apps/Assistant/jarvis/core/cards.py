"""Pure-data visual card schema & validator for J.A.R.V.I.S.

Inspired by Roamies' ``draw.mjs`` card specs:
No model-generated HTML or JS ever executes — only validated structured JSON
objects are accepted, and the Web HUD renders them safely with DOM APIs/SVG.
Supported card kinds: ``card``, ``note``, ``list``, ``bars``, ``table``,
``timeline``, ``flow``, ``quiz``.
"""

from __future__ import annotations

import json
import re
from typing import Any

VALID_KINDS = frozenset({"card", "note", "list", "bars", "table", "timeline", "flow", "quiz"})
VALID_TONES = frozenset({"accent", "teal", "amber", "coral", "lilac", "sky", "lime", "red", "white"})

_CARD_FENCE_RE = re.compile(r"```jarvis-card\s*\n(.*?)\n```", re.S)


def _tone(v: Any) -> str:
    t = str(v or "accent").strip().lower()
    return t if t in VALID_TONES else "accent"


def _str(v: Any, limit: int) -> str:
    return str(v or "").strip()[:limit]


def _num(v: Any, default: float = 0.0) -> float:
    try:
        val = float(v)
        return val if val == val else default  # reject NaN
    except (TypeError, ValueError):
        return default


def validate_card(raw: Any) -> tuple[dict[str, Any] | None, list[str]]:
    """Validate and normalize a card spec into a clean JSON-serializable dict."""
    if not isinstance(raw, dict):
        return None, ["Card must be a JSON object."]

    kind = str(raw.get("kind") or "").strip().lower()
    if kind not in VALID_KINDS:
        return None, [f"Unsupported card kind '{kind}'. Allowed: {', '.join(sorted(VALID_KINDS))}."]

    out: dict[str, Any] = {"kind": kind, "tone": _tone(raw.get("tone"))}
    if raw.get("title"):
        out["title"] = _str(raw.get("title"), 80)
    if raw.get("heading"):
        out["heading"] = _str(raw.get("heading"), 80)

    errors: list[str] = []

    if kind in ("card", "note"):
        text = _str(raw.get("text"), 800)
        if not text and not out.get("heading") and not out.get("title"):
            errors.append(f"{kind} requires 'text' or 'heading'.")
        if text:
            out["text"] = text

    elif kind == "list":
        items = raw.get("items")
        if not isinstance(items, list) or not items:
            errors.append("list requires a non-empty 'items' array.")
        else:
            out["items"] = [_str(x.get("text") if isinstance(x, dict) else x, 160) for x in items[:16] if str(x).strip()]
            if not out["items"]:
                errors.append("list 'items' must contain at least one non-empty item.")

    elif kind == "bars":
        bars = raw.get("bars")
        if not isinstance(bars, list) or not bars:
            errors.append("bars requires a non-empty 'bars' array.")
        else:
            norm_bars = []
            for b in bars[:16]:
                if not isinstance(b, dict):
                    continue
                label = _str(b.get("label"), 40)
                if not label:
                    continue
                norm_bars.append({
                    "label": label,
                    "value": _num(b.get("value")),
                    "tone": _tone(b.get("tone") or out["tone"]),
                })
            if not norm_bars:
                errors.append("bars requires at least one valid {label, value} entry.")
            else:
                out["bars"] = norm_bars
        if raw.get("unit"):
            out["unit"] = _str(raw.get("unit"), 12)

    elif kind == "table":
        cols = raw.get("columns")
        rows = raw.get("rows")
        if not isinstance(cols, list) or not cols:
            errors.append("table requires a non-empty 'columns' array.")
        if not isinstance(rows, list):
            errors.append("table requires a 'rows' array.")
        if not errors:
            norm_cols = [_str(c, 40) for c in cols[:8]]
            norm_rows = []
            for r in rows[:20]:
                if isinstance(r, dict):
                    norm_rows.append([_str(r.get(c, ""), 120) for c in norm_cols])
                elif isinstance(r, list):
                    padded = [_str(r[i] if i < len(r) else "", 120) for i in range(len(norm_cols))]
                    norm_rows.append(padded)
            out["columns"] = norm_cols
            out["rows"] = norm_rows

    elif kind == "timeline":
        events = raw.get("events")
        if not isinstance(events, list) or len(events) < 2:
            errors.append("timeline requires at least 2 'events' ({when, text}).")
        else:
            norm_ev = []
            for ev in events[:12]:
                if not isinstance(ev, dict):
                    continue
                when = _str(ev.get("when"), 24)
                text = _str(ev.get("text"), 100)
                if when or text:
                    norm_ev.append({"when": when, "text": text})
            if len(norm_ev) < 2:
                errors.append("timeline requires at least 2 valid events.")
            else:
                out["events"] = norm_ev

    elif kind == "flow":
        nodes = raw.get("nodes")
        links = raw.get("links") or []
        if not isinstance(nodes, list) or not nodes:
            errors.append("flow requires a non-empty 'nodes' array ({id, text}).")
        else:
            norm_nodes = []
            node_ids = set()
            for n in nodes[:16]:
                if not isinstance(n, dict):
                    continue
                nid = _str(n.get("id"), 20)
                text = _str(n.get("text"), 60)
                if not nid or not text:
                    continue
                node_ids.add(nid)
                norm_nodes.append({
                    "id": nid,
                    "text": text,
                    "shape": n.get("shape") if n.get("shape") in ("box", "round", "diamond") else "box",
                    "tone": _tone(n.get("tone") or out["tone"]),
                })
            if not norm_nodes:
                errors.append("flow requires at least one valid node.")
            else:
                out["nodes"] = norm_nodes
                norm_links = []
                if isinstance(links, list):
                    for lk in links[:24]:
                        if not isinstance(lk, dict):
                            continue
                        frm, to = _str(lk.get("from"), 20), _str(lk.get("to"), 20)
                        if frm in node_ids and to in node_ids:
                            entry: dict[str, Any] = {"from": frm, "to": to}
                            if lk.get("label"):
                                entry["label"] = _str(lk.get("label"), 30)
                            norm_links.append(entry)
                out["links"] = norm_links

    elif kind == "quiz":
        questions = raw.get("questions")
        if not isinstance(questions, list) or not questions:
            errors.append("quiz requires a non-empty 'questions' array.")
        else:
            norm_q = []
            for q in questions[:20]:
                if not isinstance(q, dict):
                    continue
                qtext = _str(q.get("text"), 200)
                opts = q.get("options")
                ans = _str(q.get("answer"), 100)
                if not qtext or not isinstance(opts, list) or len(opts) < 2 or not ans:
                    continue
                norm_opts = [_str(o, 100) for o in opts[:4] if str(o).strip()]
                if len(norm_opts) < 2:
                    continue
                entry = {"text": qtext, "options": norm_opts, "answer": ans}
                if q.get("explain"):
                    entry["explain"] = _str(q.get("explain"), 240)
                norm_q.append(entry)
            if not norm_q:
                errors.append("quiz requires at least one valid question with options and answer.")
            else:
                out["questions"] = norm_q

    if errors:
        return None, errors
    return out, []


def format_card_fence(card: dict[str, Any]) -> str:
    """Wrap a validated card dict in a `````jarvis-card`` fenced block."""
    validated, errors = validate_card(card)
    if validated is None:
        raise ValueError("; ".join(errors))
    return f"```jarvis-card\n{json.dumps(validated, indent=2)}\n```"


def extract_cards(text: str) -> list[dict[str, Any]]:
    """Extract and validate all `````jarvis-card`` blocks from a response string."""
    cards: list[dict[str, Any]] = []
    for match in _CARD_FENCE_RE.finditer(text or ""):
        try:
            raw = json.loads(match.group(1))
        except json.JSONDecodeError:
            continue
        validated, _ = validate_card(raw)
        if validated is not None:
            cards.append(validated)
    return cards
