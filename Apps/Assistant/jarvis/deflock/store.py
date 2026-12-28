"""SQLite FTS5 + spatial bounding-box store for DeFlock ALPR camera data."""

from __future__ import annotations

import json
import math
import re
import sqlite3
import threading
import time
from datetime import datetime, timezone
from functools import wraps
from pathlib import Path
from typing import Any, Iterable, Sequence

from ..core.paths import get_data_dir
from ..security.file_utils import secure_create

_EARTH_RADIUS_KM = 6371.0088

_CARDINAL_DIRS = (
    "N", "NNE", "NE", "ENE",
    "E", "ESE", "SE", "SSE",
    "S", "SSW", "SW", "WSW",
    "W", "WNW", "NW", "NNW",
)

_CREATE_CAMERAS = """\
CREATE TABLE IF NOT EXISTS cameras (
    id             TEXT    PRIMARY KEY,
    osm_id         INTEGER UNIQUE,
    lat            REAL    NOT NULL,
    lon            REAL    NOT NULL,
    region         TEXT    NOT NULL DEFAULT 'unknown',
    operator       TEXT    NOT NULL DEFAULT '',
    manufacturer   TEXT    NOT NULL DEFAULT '',
    model          TEXT    NOT NULL DEFAULT '',
    camera_type    TEXT    NOT NULL DEFAULT '',
    direction_deg  REAL,
    zone           TEXT    NOT NULL DEFAULT '',
    ref            TEXT    NOT NULL DEFAULT '',
    city           TEXT    NOT NULL DEFAULT '',
    state          TEXT    NOT NULL DEFAULT '',
    street         TEXT    NOT NULL DEFAULT '',
    last_verified  TEXT    NOT NULL DEFAULT '',
    osm_timestamp  TEXT    NOT NULL DEFAULT '',
    source         TEXT    NOT NULL DEFAULT '',
    tags_text      TEXT    NOT NULL DEFAULT '',
    tags_json      TEXT    NOT NULL DEFAULT '{}',
    updated_at     REAL    NOT NULL DEFAULT 0.0
);
"""

_CREATE_INDEXES = (
    "CREATE INDEX IF NOT EXISTS idx_cameras_lat_lon ON cameras(lat, lon);",
    "CREATE INDEX IF NOT EXISTS idx_cameras_manufacturer ON cameras(manufacturer);",
    "CREATE INDEX IF NOT EXISTS idx_cameras_operator ON cameras(operator);",
    "CREATE INDEX IF NOT EXISTS idx_cameras_state ON cameras(state);",
    "CREATE INDEX IF NOT EXISTS idx_cameras_city ON cameras(city);",
    "CREATE INDEX IF NOT EXISTS idx_cameras_region ON cameras(region);",
)

_CREATE_FTS = """\
CREATE VIRTUAL TABLE IF NOT EXISTS cameras_fts USING fts5(
    id, operator, manufacturer, model, zone, ref, city, state, street, source, tags_text,
    content='cameras',
    content_rowid='rowid',
    tokenize='unicode61'
);
"""

_FTS_SYNC_INSERT = """\
CREATE TRIGGER IF NOT EXISTS cameras_fts_ai AFTER INSERT ON cameras BEGIN
    INSERT INTO cameras_fts(rowid, id, operator, manufacturer, model, zone, ref, city, state, street, source, tags_text)
    VALUES (new.rowid, new.id, new.operator, new.manufacturer, new.model, new.zone, new.ref, new.city, new.state, new.street, new.source, new.tags_text);
END;
"""

_FTS_SYNC_DELETE = """\
CREATE TRIGGER IF NOT EXISTS cameras_fts_ad AFTER DELETE ON cameras BEGIN
    INSERT INTO cameras_fts(cameras_fts, rowid, id, operator, manufacturer, model, zone, ref, city, state, street, source, tags_text)
    VALUES ('delete', old.rowid, old.id, old.operator, old.manufacturer, old.model, old.zone, old.ref, old.city, old.state, old.street, old.source, old.tags_text);
END;
"""

_FTS_SYNC_UPDATE = """\
CREATE TRIGGER IF NOT EXISTS cameras_fts_au AFTER UPDATE ON cameras BEGIN
    INSERT INTO cameras_fts(cameras_fts, rowid, id, operator, manufacturer, model, zone, ref, city, state, street, source, tags_text)
    VALUES ('delete', old.rowid, old.id, old.operator, old.manufacturer, old.model, old.zone, old.ref, old.city, old.state, old.street, old.source, old.tags_text);
    INSERT INTO cameras_fts(rowid, id, operator, manufacturer, model, zone, ref, city, state, street, source, tags_text)
    VALUES (new.rowid, new.id, new.operator, new.manufacturer, new.model, new.zone, new.ref, new.city, new.state, new.street, new.source, new.tags_text);
END;
"""

_CREATE_SYNC_META = """\
CREATE TABLE IF NOT EXISTS sync_meta (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"""

_UPSERT_CAMERA = """\
INSERT INTO cameras (
    id, osm_id, lat, lon, region, operator, manufacturer, model,
    camera_type, direction_deg, zone, ref, city, state, street,
    last_verified, osm_timestamp, source, tags_text, tags_json, updated_at
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET
    osm_id        = excluded.osm_id,
    lat           = excluded.lat,
    lon           = excluded.lon,
    region        = excluded.region,
    operator      = excluded.operator,
    manufacturer  = excluded.manufacturer,
    model         = excluded.model,
    camera_type   = excluded.camera_type,
    direction_deg = excluded.direction_deg,
    zone          = excluded.zone,
    ref           = excluded.ref,
    city          = excluded.city,
    state         = excluded.state,
    street        = excluded.street,
    last_verified = excluded.last_verified,
    osm_timestamp = excluded.osm_timestamp,
    source        = excluded.source,
    tags_text     = excluded.tags_text,
    tags_json     = excluded.tags_json,
    updated_at    = excluded.updated_at;
"""

_TOKEN_RE = re.compile(r"[A-Za-z0-9_]+")


def _db_locked(func):
    @wraps(func)
    def wrapped(self, *args, **kwargs):
        with self._db_lock:
            return func(self, *args, **kwargs)

    return wrapped


def _build_fts_query(raw: str) -> str:
    """Turn arbitrary user text into a safe FTS5 prefix-AND query."""
    tokens = _TOKEN_RE.findall(raw or "")
    if not tokens:
        return ""
    return " AND ".join(f'"{tok}"*' for tok in tokens[:12])


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Great-circle distance in kilometers between two WGS84 points."""
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = (
        math.sin(dphi / 2.0) ** 2
        + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2.0) ** 2
    )
    return 2.0 * _EARTH_RADIUS_KM * math.asin(min(1.0, math.sqrt(a)))


def bearing_deg(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Initial compass bearing in degrees [0, 360) from point 1 to point 2."""
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    dlambda = math.radians(lon2 - lon1)
    y = math.sin(dlambda) * math.cos(phi2)
    x = math.cos(phi1) * math.sin(phi2) - math.sin(phi1) * math.cos(phi2) * math.cos(dlambda)
    return (math.degrees(math.atan2(y, x)) + 360.0) % 360.0


def cardinal_direction(deg: float | None) -> str:
    """Convert a bearing in degrees to a 16-wind compass abbreviation."""
    if deg is None or not math.isfinite(deg):
        return ""
    idx = int(((deg % 360.0) + 11.25) // 22.5) % 16
    return _CARDINAL_DIRS[idx]


def _row_to_camera(row: sqlite3.Row, *, include_tags: bool = True) -> dict[str, Any]:
    tags: dict[str, Any] = {}
    if include_tags:
        try:
            tags = json.loads(row["tags_json"] or "{}")
            if not isinstance(tags, dict):
                tags = {}
        except (ValueError, TypeError):
            tags = {}
    direction = row["direction_deg"]
    return {
        "id": row["id"],
        "osm_id": row["osm_id"],
        "lat": float(row["lat"]),
        "lon": float(row["lon"]),
        "region": row["region"],
        "operator": row["operator"],
        "manufacturer": row["manufacturer"],
        "model": row["model"],
        "camera_type": row["camera_type"],
        "direction_deg": float(direction) if direction is not None else None,
        "direction_cardinal": cardinal_direction(float(direction)) if direction is not None else "",
        "zone": row["zone"],
        "ref": row["ref"],
        "city": row["city"],
        "state": row["state"],
        "street": row["street"],
        "last_verified": row["last_verified"],
        "osm_timestamp": row["osm_timestamp"],
        "source": row["source"],
        "tags": tags,
        "updated_at": float(row["updated_at"]),
    }


def _tags_to_text(tags: dict[str, Any]) -> str:
    if not tags:
        return ""
    parts: list[str] = []
    for k, v in tags.items():
        if v is None:
            continue
        vs = str(v).strip()
        if vs:
            parts.append(f"{k}={vs}")
    return " ".join(parts)[:1200]


def _utc_iso(ts: float | None = None) -> str:
    if not ts:
        return ""
    return datetime.fromtimestamp(ts, tz=timezone.utc).isoformat().replace("+00:00", "Z")


class DeFlockStore:
    """Thread-safe SQLite FTS5 store for searchable DeFlock / ALPR cameras."""

    def __init__(self, db_path: str | Path | None = None) -> None:
        if db_path is None:
            resolved = get_data_dir() / "deflock.db"
            self._db_path = str(resolved)
        elif str(db_path) == ":memory:":
            self._db_path = ":memory:"
            resolved = None
        else:
            resolved = Path(db_path)
            self._db_path = str(resolved)

        self._db_lock = threading.Lock()
        if resolved is not None:
            resolved.parent.mkdir(parents=True, exist_ok=True)
            secure_create(resolved)

        self._conn = sqlite3.connect(self._db_path, check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        self._init_schema()

    @property
    def db_path(self) -> str:
        return self._db_path

    def _init_schema(self) -> None:
        with self._conn:
            if self._db_path != ":memory:":
                self._conn.execute("PRAGMA journal_mode=WAL;")
            self._conn.execute("PRAGMA synchronous=NORMAL;")
            self._conn.execute(_CREATE_CAMERAS)
            for idx_sql in _CREATE_INDEXES:
                self._conn.execute(idx_sql)
            self._conn.execute(_CREATE_FTS)
            self._conn.execute(_FTS_SYNC_INSERT)
            self._conn.execute(_FTS_SYNC_DELETE)
            self._conn.execute(_FTS_SYNC_UPDATE)
            self._conn.execute(_CREATE_SYNC_META)

    @_db_locked
    def upsert_cameras(
        self,
        records: Iterable[dict[str, Any]],
        *,
        source_name: str = "manual",
        source_url: str = "",
        region_override: str | None = None,
        replace_region: str | None = None,
        replace_all: bool = False,
        batch_size: int = 2000,
    ) -> dict[str, Any]:
        """Insert or update normalized camera records atomically."""
        now = time.time()
        inserted_or_updated = 0
        skipped = 0
        params: list[tuple[Any, ...]] = []

        def _flush(cur: sqlite3.Cursor) -> None:
            if params:
                cur.executemany(_UPSERT_CAMERA, params)
                params.clear()

        with self._conn:
            cur = self._conn.cursor()
            if replace_all:
                cur.execute("DELETE FROM cameras;")
            elif replace_region:
                cur.execute("DELETE FROM cameras WHERE region = ?;", (replace_region,))

            for rec in records:
                try:
                    lat = float(rec["lat"])
                    lon = float(rec["lon"])
                except (KeyError, TypeError, ValueError):
                    skipped += 1
                    continue
                if not (math.isfinite(lat) and math.isfinite(lon) and -90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
                    skipped += 1
                    continue

                cam_id = str(rec.get("id") or "").strip()
                osm_id_raw = rec.get("osm_id")
                osm_id: int | None = None
                if osm_id_raw is not None and str(osm_id_raw).strip() != "":
                    try:
                        osm_id = int(osm_id_raw)
                    except (TypeError, ValueError):
                        osm_id = None
                if not cam_id:
                    if osm_id is not None:
                        cam_id = f"alpr:{osm_id}"
                    else:
                        cam_id = f"custom:{lat:.6f}:{lon:.6f}"

                raw_tags = rec.get("tags") if isinstance(rec.get("tags"), dict) else {}
                tags_json = json.dumps(raw_tags, ensure_ascii=False, separators=(",", ":"))
                tags_text = _tags_to_text(raw_tags)

                dir_raw = rec.get("direction_deg")
                dir_val: float | None = None
                if dir_raw is not None and str(dir_raw).strip() != "":
                    try:
                        dv = float(dir_raw)
                        if math.isfinite(dv) and 0.0 <= dv <= 360.0:
                            dir_val = dv % 360.0
                    except (TypeError, ValueError):
                        dir_val = None

                region = (region_override or str(rec.get("region") or "unknown")).strip().lower() or "unknown"
                params.append((
                    cam_id,
                    osm_id,
                    lat,
                    lon,
                    region,
                    str(rec.get("operator") or "").strip(),
                    str(rec.get("manufacturer") or "").strip(),
                    str(rec.get("model") or "").strip(),
                    str(rec.get("camera_type") or "").strip(),
                    dir_val,
                    str(rec.get("zone") or "").strip(),
                    str(rec.get("ref") or "").strip(),
                    str(rec.get("city") or "").strip(),
                    str(rec.get("state") or "").strip(),
                    str(rec.get("street") or "").strip(),
                    str(rec.get("last_verified") or "").strip(),
                    str(rec.get("osm_timestamp") or "").strip(),
                    str(rec.get("source") or source_name).strip(),
                    tags_text,
                    tags_json,
                    now,
                ))
                inserted_or_updated += 1
                if len(params) >= batch_size:
                    _flush(cur)

            _flush(cur)
            total = int(cur.execute("SELECT COUNT(*) FROM cameras;").fetchone()[0])
            meta_updates = {
                "last_synced_at": str(now),
                "last_synced_iso": _utc_iso(now),
                "source_name": source_name,
                "source_url": source_url,
                "camera_count": str(total),
                "last_error": "",
            }
            cur.executemany(
                "INSERT INTO sync_meta(key, value) VALUES (?, ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
                list(meta_updates.items()),
            )

        return {
            "upserted": inserted_or_updated,
            "skipped": skipped,
            "total": total,
            "source_name": source_name,
            "source_url": source_url,
            "synced_at": _utc_iso(now),
        }

    @_db_locked
    def record_error(self, message: str) -> None:
        """Persist last sync error message without clearing existing cameras."""
        with self._conn:
            self._conn.execute(
                "INSERT INTO sync_meta(key, value) VALUES ('last_error', ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
                (str(message)[:500],),
            )

    @_db_locked
    def get_camera(self, camera_id: str) -> dict[str, Any] | None:
        """Lookup a single camera by ID (e.g. `alpr:12345` or raw `12345`)."""
        raw = str(camera_id or "").strip()
        if not raw:
            return None
        row = self._conn.execute("SELECT * FROM cameras WHERE id = ?;", (raw,)).fetchone()
        if row is None and raw.isdigit():
            row = self._conn.execute("SELECT * FROM cameras WHERE osm_id = ?;", (int(raw),)).fetchone()
        if row is None and not raw.startswith("alpr:") and raw.replace(":", "").isdigit():
            row = self._conn.execute("SELECT * FROM cameras WHERE id = ?;", (f"alpr:{raw}",)).fetchone()
        return _row_to_camera(row, include_tags=True) if row is not None else None

    def _filter_clauses(
        self,
        *,
        query: str = "",
        manufacturer: str = "",
        operator: str = "",
        state: str = "",
        city: str = "",
        region: str = "",
        bbox: tuple[float, float, float, float] | None = None,
    ) -> tuple[str, list[str], list[Any]]:
        from_clause = "FROM cameras c"
        where_parts: list[str] = []
        args: list[Any] = []

        fts_q = _build_fts_query(query)
        if fts_q:
            from_clause = "FROM cameras_fts f JOIN cameras c ON c.rowid = f.rowid"
            where_parts.append("cameras_fts MATCH ?")
            args.append(fts_q)

        if manufacturer and manufacturer.strip():
            where_parts.append("LOWER(c.manufacturer) LIKE ?")
            args.append(f"%{manufacturer.strip().lower()}%")
        if operator and operator.strip():
            where_parts.append("LOWER(c.operator) LIKE ?")
            args.append(f"%{operator.strip().lower()}%")
        if state and state.strip():
            where_parts.append("LOWER(c.state) = ?")
            args.append(state.strip().lower())
        if city and city.strip():
            where_parts.append("LOWER(c.city) LIKE ?")
            args.append(f"%{city.strip().lower()}%")
        if region and region.strip():
            where_parts.append("LOWER(c.region) = ?")
            args.append(region.strip().lower())
        if bbox is not None:
            south, west, north, east = bbox
            where_parts.append("c.lat >= ? AND c.lat <= ? AND c.lon >= ? AND c.lon <= ?")
            args.extend([float(south), float(north), float(west), float(east)])

        return from_clause, where_parts, args

    @_db_locked
    def search(
        self,
        query: str = "",
        *,
        manufacturer: str = "",
        operator: str = "",
        state: str = "",
        city: str = "",
        region: str = "",
        bbox: tuple[float, float, float, float] | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> dict[str, Any]:
        """Full-text and filtered search across the indexed DeFlock database."""
        safe_limit = max(1, min(2000, int(limit)))
        safe_offset = max(0, int(offset))
        from_clause, where_parts, args = self._filter_clauses(
            query=query,
            manufacturer=manufacturer,
            operator=operator,
            state=state,
            city=city,
            region=region,
            bbox=bbox,
        )
        where_sql = f"WHERE {' AND '.join(where_parts)}" if where_parts else ""
        order_sql = "ORDER BY bm25(cameras_fts), c.id" if "cameras_fts" in from_clause else "ORDER BY c.id"

        total = int(
            self._conn.execute(f"SELECT COUNT(*) {from_clause} {where_sql};", args).fetchone()[0]
        )
        rows = self._conn.execute(
            f"SELECT c.* {from_clause} {where_sql} {order_sql} LIMIT ? OFFSET ?;",
            [*args, safe_limit, safe_offset],
        ).fetchall()
        return {
            "total": total,
            "limit": safe_limit,
            "offset": safe_offset,
            "cameras": [_row_to_camera(r) for r in rows],
        }

    @_db_locked
    def in_bbox(
        self,
        south: float,
        west: float,
        north: float,
        east: float,
        *,
        query: str = "",
        manufacturer: str = "",
        operator: str = "",
        state: str = "",
        city: str = "",
        region: str = "",
        limit: int = 1500,
    ) -> dict[str, Any]:
        """Viewport-bounded query for map rendering with truncation metadata."""
        s, n = sorted((max(-90.0, float(south)), min(90.0, float(north))))
        w, e = sorted((max(-180.0, float(west)), min(180.0, float(east))))
        safe_limit = max(1, min(5000, int(limit)))

        from_clause, where_parts, args = self._filter_clauses(
            query=query,
            manufacturer=manufacturer,
            operator=operator,
            state=state,
            city=city,
            region=region,
            bbox=(s, w, n, e),
        )
        where_sql = f"WHERE {' AND '.join(where_parts)}"
        total = int(
            self._conn.execute(f"SELECT COUNT(*) {from_clause} {where_sql};", args).fetchone()[0]
        )
        rows = self._conn.execute(
            f"SELECT c.* {from_clause} {where_sql} LIMIT ?;",
            [*args, safe_limit],
        ).fetchall()
        cameras = [_row_to_camera(r, include_tags=False) for r in rows]
        return {
            "bbox": {"south": s, "west": w, "north": n, "east": e},
            "total_in_bbox": total,
            "returned": len(cameras),
            "truncated": total > len(cameras),
            "cameras": cameras,
        }

    @_db_locked
    def nearby(
        self,
        lat: float,
        lon: float,
        *,
        radius_km: float = 10.0,
        limit: int = 50,
        manufacturer: str = "",
        operator: str = "",
    ) -> list[dict[str, Any]]:
        """Find cameras within *radius_km* sorted by Haversine distance."""
        lat_f = max(-90.0, min(90.0, float(lat)))
        lon_f = max(-180.0, min(180.0, float(lon)))
        rad = max(0.05, min(2500.0, float(radius_km)))
        safe_limit = max(1, min(500, int(limit)))

        lat_delta = rad / 111.0
        cos_lat = max(0.01, abs(math.cos(math.radians(lat_f))))
        lon_delta = min(180.0, rad / (111.0 * cos_lat))

        south = max(-90.0, lat_f - lat_delta)
        north = min(90.0, lat_f + lat_delta)
        west = max(-180.0, lon_f - lon_delta)
        east = min(180.0, lon_f + lon_delta)

        _from, where_parts, args = self._filter_clauses(
            manufacturer=manufacturer,
            operator=operator,
            bbox=(south, west, north, east),
        )
        where_sql = f"WHERE {' AND '.join(where_parts)}"
        rows = self._conn.execute(
            f"SELECT c.* FROM cameras c {where_sql};",
            args,
        ).fetchall()

        results: list[dict[str, Any]] = []
        for row in rows:
            dist = haversine_km(lat_f, lon_f, float(row["lat"]), float(row["lon"]))
            if dist <= rad:
                cam = _row_to_camera(row)
                brg = bearing_deg(lat_f, lon_f, cam["lat"], cam["lon"])
                cam["distance_km"] = round(dist, 3)
                cam["bearing_deg"] = round(brg, 1)
                cam["bearing_cardinal"] = cardinal_direction(brg)
                results.append(cam)

        results.sort(key=lambda c: c["distance_km"])
        return results[:safe_limit]

    @_db_locked
    def stats(self) -> dict[str, Any]:
        """Return summary statistics and sync metadata for the database."""
        total = int(self._conn.execute("SELECT COUNT(*) FROM cameras;").fetchone()[0])

        region_rows = self._conn.execute(
            "SELECT region, COUNT(*) AS cnt FROM cameras GROUP BY region ORDER BY cnt DESC;"
        ).fetchall()
        mfr_rows = self._conn.execute(
            "SELECT manufacturer, COUNT(*) AS cnt FROM cameras "
            "WHERE manufacturer != '' GROUP BY manufacturer ORDER BY cnt DESC LIMIT 12;"
        ).fetchall()
        op_rows = self._conn.execute(
            "SELECT operator, COUNT(*) AS cnt FROM cameras "
            "WHERE operator != '' GROUP BY operator ORDER BY cnt DESC LIMIT 12;"
        ).fetchall()
        state_rows = self._conn.execute(
            "SELECT state, COUNT(*) AS cnt FROM cameras "
            "WHERE state != '' GROUP BY state ORDER BY cnt DESC LIMIT 15;"
        ).fetchall()
        meta_rows = self._conn.execute("SELECT key, value FROM sync_meta;").fetchall()
        meta = {r["key"]: r["value"] for r in meta_rows}

        db_size_bytes = 0
        if self._db_path != ":memory:":
            p = Path(self._db_path)
            if p.exists():
                try:
                    db_size_bytes = p.stat().st_size
                except OSError:
                    db_size_bytes = 0

        last_synced_raw = meta.get("last_synced_at", "")
        try:
            last_synced_ts = float(last_synced_raw) if last_synced_raw else 0.0
        except ValueError:
            last_synced_ts = 0.0

        return {
            "total_cameras": total,
            "db_path": self._db_path,
            "db_size_bytes": db_size_bytes,
            "last_synced_at": last_synced_ts,
            "last_synced_iso": meta.get("last_synced_iso", ""),
            "source_name": meta.get("source_name", ""),
            "source_url": meta.get("source_url", ""),
            "last_error": meta.get("last_error", ""),
            "regions": {r["region"]: int(r["cnt"]) for r in region_rows},
            "top_manufacturers": [
                {"name": r["manufacturer"], "count": int(r["cnt"])} for r in mfr_rows
            ],
            "top_operators": [
                {"name": r["operator"], "count": int(r["cnt"])} for r in op_rows
            ],
            "top_states": [
                {"name": r["state"], "count": int(r["cnt"])} for r in state_rows
            ],
        }

    def export_geojson(self, cameras: Sequence[dict[str, Any]]) -> dict[str, Any]:
        """Serialize camera dicts to a standard GeoJSON FeatureCollection."""
        features: list[dict[str, Any]] = []
        for cam in cameras:
            props = {
                "id": cam.get("id"),
                "osm_id": cam.get("osm_id"),
                "region": cam.get("region"),
                "operator": cam.get("operator") or None,
                "manufacturer": cam.get("manufacturer") or None,
                "model": cam.get("model") or None,
                "camera_type": cam.get("camera_type") or None,
                "direction_deg": cam.get("direction_deg"),
                "direction_cardinal": cam.get("direction_cardinal") or None,
                "zone": cam.get("zone") or None,
                "ref": cam.get("ref") or None,
                "city": cam.get("city") or None,
                "state": cam.get("state") or None,
                "street": cam.get("street") or None,
                "last_verified": cam.get("last_verified") or None,
                "osm_timestamp": cam.get("osm_timestamp") or None,
                "source": cam.get("source") or None,
            }
            if "distance_km" in cam:
                props["distance_km"] = cam["distance_km"]
                props["bearing_deg"] = cam.get("bearing_deg")
                props["bearing_cardinal"] = cam.get("bearing_cardinal")
            if cam.get("tags"):
                props["tags"] = cam["tags"]
            features.append({
                "type": "Feature",
                "id": cam.get("id"),
                "geometry": {
                    "type": "Point",
                    "coordinates": [float(cam["lon"]), float(cam["lat"])],
                },
                "properties": {k: v for k, v in props.items() if v is not None},
            })
        return {
            "type": "FeatureCollection",
            "features": features,
        }

    @_db_locked
    def clear(self) -> None:
        """Delete all indexed cameras and sync metadata."""
        with self._conn:
            self._conn.execute("DELETE FROM cameras;")
            self._conn.execute("DELETE FROM sync_meta;")

    @_db_locked
    def close(self) -> None:
        try:
            self._conn.close()
        except Exception:
            pass
