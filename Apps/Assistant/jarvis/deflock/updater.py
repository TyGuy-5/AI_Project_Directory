"""Live updater, importer, and OSM/GeoJSON normalizer for the DeFlock database."""

from __future__ import annotations

import csv
import gzip
import io
import json
import math
import re
import time
from pathlib import Path
from typing import Any

import httpx

from ..security.ssrf import check_ssrf
from .store import DeFlockStore

# Primary community-maintained OpenStreetMap ALPR extract (ODbL 1.0)
DEFAULT_GEOJSON_URL = "https://data.dontgetflocked.com/cameras.geojson.gz"
DEFAULT_CA_GEOJSON_URL = "https://data.dontgetflocked.com/cameras-ca.geojson.gz"
DEFAULT_OVERPASS_URL = "https://overpass-api.de/api/interpreter"
DEFAULT_NOMINATIM_URL = "https://nominatim.openstreetmap.org/search"

_USER_AGENT = "JARVIS-DeFlock/0.2 (+https://deflock.me; local personal assistant)"
_MAX_DOWNLOAD_BYTES = 120 * 1024 * 1024  # 120 MiB guard for compressed/raw payloads

_COMPASS_DEGREES: dict[str, float] = {
    "N": 0.0, "NNE": 22.5, "NE": 45.0, "ENE": 67.5,
    "E": 90.0, "ESE": 112.5, "SE": 135.0, "SSE": 157.5,
    "S": 180.0, "SSW": 202.5, "SW": 225.0, "WSW": 247.5,
    "W": 270.0, "WNW": 292.5, "NW": 315.0, "NNW": 337.5,
}

_LATLON_RE = re.compile(r"^\s*(-?\d+(?:\.\d+)?)\s*[, ]\s*(-?\d+(?:\.\d+)?)\s*$")


class DeFlockUpdateError(RuntimeError):
    """Raised when syncing or importing DeFlock data fails."""


def _text(value: Any) -> str:
    if value is None:
        return ""
    s = str(value).strip()
    return s


def _parse_direction(value: Any) -> float | None:
    if value is None:
        return None
    raw = str(value).strip()
    if not raw:
        return None
    # Handle semicolon-separated multi-direction values by taking the first valid bearing
    for token in re.split(r"[;,]", raw):
        t = token.strip().upper().rstrip("°")
        if not t:
            continue
        if t in _COMPASS_DEGREES:
            return _COMPASS_DEGREES[t]
        try:
            num = float(t)
            if math.isfinite(num) and 0.0 <= num <= 360.0:
                return num % 360.0
        except ValueError:
            continue
    return None


def _parse_float(value: Any) -> float | None:
    if value is None or isinstance(value, bool):
        return None
    s = str(value).strip()
    if not s:
        return None
    try:
        n = float(s)
        return n if math.isfinite(n) else None
    except ValueError:
        return None


def is_alpr_surveillance_type(value: Any) -> bool:
    """Return True if an OSM `surveillance:type` value denotes an ALPR camera.

    Handles semicolon multi-values such as `camera;ALPR` and mixed case.
    """
    if value is None:
        return False
    return any(part.strip().upper() == "ALPR" for part in str(value).split(";"))


def _infer_region(lat: float, lon: float, fallback: str = "global") -> str:
    if 17.0 <= lat <= 72.0 and -179.0 <= lon <= -65.0:
        if lat >= 49.0 and -142.0 <= lon <= -52.0:
            return "ca"
        return "us"
    if 41.0 <= lat <= 84.0 and -142.0 <= lon <= -52.0:
        return "ca"
    return fallback


def normalize_osm_node(el: dict[str, Any], *, region: str = "") -> dict[str, Any] | None:
    """Normalize an OpenStreetMap Overpass node/way-center element to a camera dict."""
    if not isinstance(el, dict):
        return None
    el_type = el.get("type", "node")
    if el_type not in ("node", "way", "relation"):
        return None

    lat = _parse_float(el.get("lat") if "lat" in el else (el.get("center") or {}).get("lat"))
    lon = _parse_float(el.get("lon") if "lon" in el else (el.get("center") or {}).get("lon"))
    if lat is None or lon is None or not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
        return None

    tags = el.get("tags") if isinstance(el.get("tags"), dict) else {}
    surv_type = tags.get("surveillance:type")
    if surv_type is not None and not is_alpr_surveillance_type(surv_type):
        return None

    osm_id_raw = el.get("id")
    osm_id: int | None = None
    if isinstance(osm_id_raw, int) and osm_id_raw > 0:
        osm_id = osm_id_raw
    elif isinstance(osm_id_raw, str) and osm_id_raw.isdigit():
        osm_id = int(osm_id_raw)

    cam_id = f"alpr:{osm_id}" if osm_id is not None else f"alpr:{lat:.6f}:{lon:.6f}"
    manufacturer = (
        _text(tags.get("manufacturer"))
        or _text(tags.get("brand"))
        or _text(tags.get("camera:brand"))
    )
    direction = _parse_direction(tags.get("camera:direction") or tags.get("direction"))

    return {
        "id": cam_id,
        "osm_id": osm_id,
        "lat": lat,
        "lon": lon,
        "region": region or _infer_region(lat, lon),
        "operator": _text(tags.get("operator")),
        "manufacturer": manufacturer,
        "model": _text(tags.get("model")) or _text(tags.get("camera:model")),
        "camera_type": _text(tags.get("camera:type")),
        "direction_deg": direction,
        "zone": _text(tags.get("surveillance:zone")),
        "ref": _text(tags.get("ref")),
        "city": _text(tags.get("addr:city") or tags.get("city")),
        "state": _text(tags.get("addr:state") or tags.get("state")),
        "street": _text(tags.get("addr:street") or tags.get("street") or tags.get("name")),
        "last_verified": _text(tags.get("check_date") or tags.get("survey:date")),
        "osm_timestamp": _text(el.get("timestamp") or tags.get("osmTimestamp")),
        "source": _text(tags.get("source") or "osm-overpass"),
        "tags": dict(tags),
    }


def normalize_geojson_feature(feature: dict[str, Any], *, region: str = "") -> dict[str, Any] | None:
    """Normalize a GeoJSON Point Feature (DeFlock/FlockHopper/custom) to a camera dict."""
    if not isinstance(feature, dict):
        return None
    geom = feature.get("geometry")
    if not isinstance(geom, dict) or geom.get("type") != "Point":
        return None
    coords = geom.get("coordinates")
    if not isinstance(coords, (list, tuple)) or len(coords) < 2:
        return None

    lon = _parse_float(coords[0])
    lat = _parse_float(coords[1])
    if lat is None or lon is None or not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
        return None

    props = feature.get("properties") if isinstance(feature.get("properties"), dict) else {}
    # Some GeoJSON exports nest raw OSM tags under properties.tags
    nested_tags = props.get("tags") if isinstance(props.get("tags"), dict) else {}
    tags: dict[str, Any] = {**nested_tags}
    for k, v in props.items():
        if k != "tags" and k not in tags and v is not None:
            tags[k] = v

    osm_id_raw = props.get("osmId") or props.get("osm_id") or feature.get("id")
    osm_id: int | None = None
    if isinstance(osm_id_raw, int) and osm_id_raw > 0:
        osm_id = osm_id_raw
    elif isinstance(osm_id_raw, str):
        digits = re.sub(r"^(?:node|way|relation|alpr)[/:]", "", osm_id_raw.strip())
        if digits.isdigit():
            osm_id = int(digits)

    cam_id = f"alpr:{osm_id}" if osm_id is not None else _text(props.get("id") or feature.get("id"))
    if not cam_id:
        cam_id = f"alpr:{lat:.6f}:{lon:.6f}"

    manufacturer = (
        _text(props.get("manufacturer"))
        or _text(props.get("brand"))
        or _text(tags.get("manufacturer"))
        or _text(tags.get("brand"))
    )
    direction = _parse_direction(
        props.get("direction_deg")
        if props.get("direction_deg") is not None
        else (
            props.get("direction")
            or props.get("camera:direction")
            or tags.get("camera:direction")
            or tags.get("direction")
        )
    )

    return {
        "id": cam_id,
        "osm_id": osm_id,
        "lat": lat,
        "lon": lon,
        "region": region or _text(props.get("region")) or _infer_region(lat, lon),
        "operator": _text(props.get("operator") or tags.get("operator")),
        "manufacturer": manufacturer,
        "model": _text(props.get("model") or tags.get("model")),
        "camera_type": _text(props.get("camera_type") or props.get("cameraType") or tags.get("camera:type")),
        "direction_deg": direction,
        "zone": _text(props.get("zone") or props.get("surveillanceZone") or tags.get("surveillance:zone")),
        "ref": _text(props.get("ref") or tags.get("ref")),
        "city": _text(props.get("city") or props.get("addr:city") or tags.get("addr:city")),
        "state": _text(props.get("state") or props.get("addr:state") or tags.get("addr:state")),
        "street": _text(props.get("street") or props.get("addr:street") or tags.get("addr:street") or props.get("name")),
        "last_verified": _text(props.get("last_verified") or props.get("check_date") or tags.get("check_date") or tags.get("survey:date")),
        "osm_timestamp": _text(props.get("osm_timestamp") or props.get("osmTimestamp") or tags.get("osmTimestamp")),
        "source": _text(props.get("source") or tags.get("source") or "deflock-geojson"),
        "tags": tags,
    }


def normalize_csv_row(row: dict[str, Any], *, region: str = "") -> dict[str, Any] | None:
    """Normalize a CSV camera record row (supports lat/lon or latitude/longitude)."""
    if not isinstance(row, dict):
        return None
    lower = {str(k).strip().lower(): v for k, v in row.items() if k is not None}
    lat = _parse_float(lower.get("lat") or lower.get("latitude"))
    lon = _parse_float(lower.get("lon") or lower.get("lng") or lower.get("longitude"))
    if lat is None or lon is None or not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
        return None

    osm_id_raw = lower.get("osm_id") or lower.get("osmid")
    osm_id: int | None = int(osm_id_raw) if osm_id_raw and str(osm_id_raw).strip().isdigit() else None
    cam_id = _text(lower.get("id")) or (f"alpr:{osm_id}" if osm_id else f"csv:{lat:.6f}:{lon:.6f}")

    return {
        "id": cam_id,
        "osm_id": osm_id,
        "lat": lat,
        "lon": lon,
        "region": region or _text(lower.get("region")) or _infer_region(lat, lon),
        "operator": _text(lower.get("operator")),
        "manufacturer": _text(lower.get("manufacturer") or lower.get("brand") or lower.get("vendor")),
        "model": _text(lower.get("model")),
        "camera_type": _text(lower.get("camera_type") or lower.get("cameratype")),
        "direction_deg": _parse_direction(lower.get("direction_deg") or lower.get("direction") or lower.get("camera:direction")),
        "zone": _text(lower.get("zone") or lower.get("surveillance:zone")),
        "ref": _text(lower.get("ref")),
        "city": _text(lower.get("city") or lower.get("addr:city")),
        "state": _text(lower.get("state") or lower.get("addr:state")),
        "street": _text(lower.get("street") or lower.get("addr:street") or lower.get("name")),
        "last_verified": _text(lower.get("last_verified") or lower.get("check_date")),
        "osm_timestamp": _text(lower.get("osm_timestamp") or lower.get("timestamp")),
        "source": _text(lower.get("source") or "csv-import"),
        "tags": {k: _text(v) for k, v in row.items() if k and _text(v)},
    }


def parse_payload(raw_bytes: bytes, *, filename: str = "", region: str = "") -> list[dict[str, Any]]:
    """Auto-detect and parse gzipped/plain GeoJSON, Overpass JSON, or CSV bytes."""
    if not raw_bytes:
        raise DeFlockUpdateError("Empty payload")

    data = raw_bytes
    if raw_bytes[:2] == b"\x1f\x8b" or filename.lower().endswith(".gz"):
        try:
            data = gzip.decompress(raw_bytes)
        except OSError as exc:
            raise DeFlockUpdateError(f"Failed to decompress gzip payload: {exc}") from exc

    text = data.decode("utf-8", errors="replace").lstrip("\ufeff").strip()
    if not text:
        raise DeFlockUpdateError("Payload decoded to empty text")

    # Try JSON / GeoJSON / Overpass JSON first
    if text[0] in ("{", "["):
        try:
            obj = json.loads(text)
        except ValueError as exc:
            raise DeFlockUpdateError(f"Invalid JSON payload: {exc}") from exc

        records: list[dict[str, Any]] = []
        if isinstance(obj, dict):
            if obj.get("type") == "FeatureCollection" and isinstance(obj.get("features"), list):
                for feat in obj["features"]:
                    rec = normalize_geojson_feature(feat, region=region)
                    if rec is not None:
                        records.append(rec)
                return records
            if isinstance(obj.get("elements"), list):
                for el in obj["elements"]:
                    rec = normalize_osm_node(el, region=region)
                    if rec is not None:
                        records.append(rec)
                return records
            if obj.get("type") == "Feature":
                rec = normalize_geojson_feature(obj, region=region)
                return [rec] if rec is not None else []
        elif isinstance(obj, list):
            for item in obj:
                if not isinstance(item, dict):
                    continue
                if item.get("type") == "Feature":
                    rec = normalize_geojson_feature(item, region=region)
                elif "lat" in item and ("lon" in item or "lng" in item):
                    rec = normalize_osm_node(item, region=region) if "tags" in item else normalize_csv_row(item, region=region)
                else:
                    rec = None
                if rec is not None:
                    records.append(rec)
            return records
        raise DeFlockUpdateError("Unrecognized JSON structure (expected GeoJSON FeatureCollection or Overpass elements)")

    # Fallback: CSV
    reader = csv.DictReader(io.StringIO(text))
    if not reader.fieldnames:
        raise DeFlockUpdateError("CSV payload has no header row")
    records = []
    for row in reader:
        rec = normalize_csv_row(row, region=region)
        if rec is not None:
            records.append(rec)
    if not records:
        raise DeFlockUpdateError("No valid camera rows found in CSV (need lat/lon columns)")
    return records


def build_overpass_query(
    bbox: tuple[float, float, float, float],
    *,
    timeout: int = 30,
) -> str:
    """Build an Overpass QL query matching OSM `surveillance:type=ALPR` nodes.

    Uses a case-insensitive regex to catch semicolon multi-values such as
    `surveillance:type=camera;ALPR`.
    """
    south, west, north, east = bbox
    s, n = sorted((max(-90.0, float(south)), min(90.0, float(north))))
    w, e = sorted((max(-180.0, float(west)), min(180.0, float(east))))
    to = max(5, min(120, int(timeout)))
    return (
        f"[out:json][timeout:{to}];"
        f"("
        f'node["surveillance:type"~"(^|;)\\s*ALPR\\s*(;|$)",i]({s:.6f},{w:.6f},{n:.6f},{e:.6f});'
        f'node["man_made"="surveillance"]["surveillance:type"~"(^|;)\\s*ALPR\\s*(;|$)",i]({s:.6f},{w:.6f},{n:.6f},{e:.6f});'
        f");"
        f"out meta;"
    )


def is_stale(store: DeFlockStore, max_age_hours: float = 24.0) -> bool:
    """Return True if the store is empty or older than *max_age_hours*."""
    st = store.stats()
    if st["total_cameras"] == 0 or not st["last_synced_at"]:
        return True
    age_hours = (time.time() - float(st["last_synced_at"])) / 3600.0
    return age_hours >= max_age_hours


def geocode_place(
    query: str,
    *,
    nominatim_url: str = DEFAULT_NOMINATIM_URL,
    timeout: float = 10.0,
) -> dict[str, Any]:
    """Resolve a place name via Nominatim, or parse direct `lat,lon` coordinates."""
    raw = str(query or "").strip()
    if not raw:
        raise DeFlockUpdateError("Empty place query")

    m = _LATLON_RE.match(raw)
    if m:
        lat = float(m.group(1))
        lon = float(m.group(2))
        if -90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0:
            return {
                "query": raw,
                "lat": lat,
                "lon": lon,
                "display_name": f"{lat:.5f}, {lon:.5f}",
                "bbox": [lat - 0.08, lon - 0.08, lat + 0.08, lon + 0.08],
                "source": "coordinates",
            }

    ssrf_err = check_ssrf(nominatim_url)
    if ssrf_err:
        raise DeFlockUpdateError(f"Blocked geocoder URL: {ssrf_err}")

    try:
        resp = httpx.get(
            nominatim_url,
            params={"q": raw, "format": "jsonv2", "limit": 1},
            headers={"User-Agent": _USER_AGENT, "Accept": "application/json"},
            timeout=timeout,
            follow_redirects=True,
        )
        resp.raise_for_status()
        items = resp.json()
    except Exception as exc:
        raise DeFlockUpdateError(f"Geocoding failed for '{raw}': {exc}") from exc

    if not items:
        raise DeFlockUpdateError(f"No matching place found for '{raw}'")

    top = items[0]
    lat = float(top["lat"])
    lon = float(top["lon"])
    bb_raw = top.get("boundingbox")
    if isinstance(bb_raw, list) and len(bb_raw) == 4:
        # Nominatim returns [south, north, west, east]
        bbox = [float(bb_raw[0]), float(bb_raw[2]), float(bb_raw[1]), float(bb_raw[3])]
    else:
        bbox = [lat - 0.08, lon - 0.08, lat + 0.08, lon + 0.08]

    return {
        "query": raw,
        "lat": lat,
        "lon": lon,
        "display_name": str(top.get("display_name") or raw),
        "bbox": bbox,
        "source": "nominatim",
    }


class DeFlockUpdater:
    """Syncs the local DeFlockStore from live community feeds, Overpass, or local files."""

    def __init__(
        self,
        store: DeFlockStore,
        *,
        geojson_url: str = DEFAULT_GEOJSON_URL,
        overpass_url: str = DEFAULT_OVERPASS_URL,
        timeout: float = 45.0,
    ) -> None:
        self.store = store
        self.geojson_url = geojson_url
        self.overpass_url = overpass_url
        self.timeout = timeout

    def _validate_url(self, url: str) -> None:
        err = check_ssrf(url)
        if err:
            raise DeFlockUpdateError(f"URL rejected by SSRF policy: {err}")

    def sync_geojson(
        self,
        url: str | None = None,
        *,
        region: str = "",
        replace_region: str | None = None,
        replace_all: bool = False,
    ) -> dict[str, Any]:
        """Download and index a GeoJSON (or `.geojson.gz`) ALPR dataset."""
        target_url = (url or self.geojson_url).strip()
        self._validate_url(target_url)

        try:
            resp = httpx.get(
                target_url,
                headers={"User-Agent": _USER_AGENT, "Accept": "application/json,application/geo+json,*/*"},
                timeout=self.timeout,
                follow_redirects=True,
            )
            resp.raise_for_status()
            raw = resp.content
        except Exception as exc:
            msg = f"Failed to fetch GeoJSON from {target_url}: {exc}"
            self.store.record_error(msg)
            raise DeFlockUpdateError(msg) from exc

        if len(raw) > _MAX_DOWNLOAD_BYTES:
            msg = f"Payload exceeded size limit ({len(raw)} bytes)"
            self.store.record_error(msg)
            raise DeFlockUpdateError(msg)

        try:
            records = parse_payload(raw, filename=target_url, region=region)
        except DeFlockUpdateError as exc:
            self.store.record_error(str(exc))
            raise

        result = self.store.upsert_cameras(
            records,
            source_name="deflock-geojson",
            source_url=target_url,
            region_override=region or None,
            replace_region=replace_region,
            replace_all=replace_all,
        )
        result["fetched_count"] = len(records)
        return result

    def sync_overpass(
        self,
        bbox: tuple[float, float, float, float],
        *,
        region: str = "",
        overpass_url: str | None = None,
        timeout: int = 30,
    ) -> dict[str, Any]:
        """Query the OpenStreetMap Overpass API directly for ALPR cameras in *bbox*."""
        target_url = (overpass_url or self.overpass_url).strip()
        self._validate_url(target_url)
        query = build_overpass_query(bbox, timeout=timeout)

        try:
            resp = httpx.post(
                target_url,
                data={"data": query},
                headers={"User-Agent": _USER_AGENT, "Accept": "application/json"},
                timeout=max(self.timeout, float(timeout) + 10.0),
                follow_redirects=True,
            )
            resp.raise_for_status()
            payload = resp.json()
        except Exception as exc:
            msg = f"Overpass API query failed: {exc}"
            self.store.record_error(msg)
            raise DeFlockUpdateError(msg) from exc

        elements = payload.get("elements") if isinstance(payload, dict) else None
        if not isinstance(elements, list):
            msg = "Overpass response missing 'elements' list"
            self.store.record_error(msg)
            raise DeFlockUpdateError(msg)

        records: list[dict[str, Any]] = []
        for el in elements:
            rec = normalize_osm_node(el, region=region)
            if rec is not None:
                records.append(rec)

        result = self.store.upsert_cameras(
            records,
            source_name="osm-overpass",
            source_url=target_url,
            region_override=region or None,
        )
        result["fetched_count"] = len(records)
        result["bbox"] = {
            "south": bbox[0],
            "west": bbox[1],
            "north": bbox[2],
            "east": bbox[3],
        }
        return result

    def sync_auto(
        self,
        *,
        bbox: tuple[float, float, float, float] | None = None,
        url: str | None = None,
    ) -> dict[str, Any]:
        """Try the bulk DeFlock GeoJSON feed first; fall back to Overpass if *bbox* is set."""
        try:
            return self.sync_geojson(url=url)
        except DeFlockUpdateError as bulk_err:
            if bbox is None:
                raise
            try:
                res = self.sync_overpass(bbox)
                res["fallback_from"] = str(bulk_err)
                return res
            except DeFlockUpdateError as ov_err:
                raise DeFlockUpdateError(f"Bulk sync failed ({bulk_err}); Overpass fallback failed ({ov_err})") from ov_err

    def import_file(
        self,
        path: str | Path,
        *,
        region: str = "",
        replace_all: bool = False,
    ) -> dict[str, Any]:
        """Import a local `.geojson`, `.geojson.gz`, `.json`, or `.csv` snapshot."""
        p = Path(path).expanduser().resolve()
        if not p.is_file():
            raise DeFlockUpdateError(f"File not found: {p}")
        raw = p.read_bytes()
        if len(raw) > _MAX_DOWNLOAD_BYTES:
            raise DeFlockUpdateError(f"File exceeds size limit ({len(raw)} bytes)")
        records = parse_payload(raw, filename=p.name, region=region)
        result = self.store.upsert_cameras(
            records,
            source_name="local-import",
            source_url=str(p),
            region_override=region or None,
            replace_all=replace_all,
        )
        result["fetched_count"] = len(records)
        return result
