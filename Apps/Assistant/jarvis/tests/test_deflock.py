"""Unit & integration tests for the J.A.R.V.I.S. DeFlock ALPR database, updater, tool, and Web HUD."""

from __future__ import annotations

import gzip
import io
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

import httpx

import jarvis.web.app as web_app
from jarvis.deflock import (
    DeFlockStore,
    DeFlockUpdateError,
    DeFlockUpdater,
    bearing_deg,
    build_overpass_query,
    cardinal_direction,
    geocode_place,
    haversine_km,
    is_alpr_surveillance_type,
    is_stale,
    normalize_csv_row,
    normalize_geojson_feature,
    normalize_osm_node,
    parse_payload,
)
from jarvis.tools.deflock_tools import DEFAULT_MAP_URL, DeFlockTool


def _sample_geojson() -> dict:
    return {
        "type": "FeatureCollection",
        "features": [
            {
                "type": "Feature",
                "id": "node/1001",
                "geometry": {"type": "Point", "coordinates": [-97.7431, 30.2672]},
                "properties": {
                    "osmId": 1001,
                    "brand": "Flock Safety",
                    "operator": "Austin PD",
                    "camera:direction": "90",
                    "surveillance:zone": "traffic",
                    "addr:street": "Congress Ave",
                    "addr:city": "Austin",
                    "addr:state": "TX",
                    "check_date": "2026-10-01",
                },
            },
            {
                "type": "Feature",
                "id": "node/1002",
                "geometry": {"type": "Point", "coordinates": [-97.7520, 30.2750]},
                "properties": {
                    "osmId": 1002,
                    "manufacturer": "Motorola Solutions",
                    "model": "L6Q",
                    "operator": "Travis County",
                    "direction": "NW",
                    "addr:street": "Lamar Blvd",
                    "addr:city": "Austin",
                    "addr:state": "TX",
                },
            },
            {
                "type": "Feature",
                "id": "node/1003",
                "geometry": {"type": "Point", "coordinates": [-122.4194, 37.7749]},
                "properties": {
                    "osmId": 1003,
                    "manufacturer": "Genetec",
                    "operator": "SFMTA",
                    "direction": 180,
                    "addr:city": "San Francisco",
                    "addr:state": "CA",
                },
            },
        ],
    }


def _sample_overpass() -> dict:
    return {
        "elements": [
            {
                "type": "node",
                "id": 2001,
                "lat": 30.2680,
                "lon": -97.7400,
                "timestamp": "2026-11-05T12:00:00Z",
                "tags": {
                    "man_made": "surveillance",
                    "surveillance:type": "camera;ALPR",
                    "manufacturer": "Axis",
                    "operator": "UT Austin",
                    "camera:direction": "270",
                    "addr:city": "Austin",
                    "addr:state": "TX",
                },
            },
            {
                "type": "node",
                "id": 2002,
                "lat": 30.2690,
                "lon": -97.7410,
                "tags": {
                    "surveillance:type": "camera",  # non-ALPR should be skipped
                },
            },
        ]
    }


class TestDeFlockNormalizationAndGeo(unittest.TestCase):
    def test_surveillance_type_multivalue(self) -> None:
        self.assertTrue(is_alpr_surveillance_type("ALPR"))
        self.assertTrue(is_alpr_surveillance_type("camera;ALPR"))
        self.assertTrue(is_alpr_surveillance_type("outdoor; alpr ; speed"))
        self.assertFalse(is_alpr_surveillance_type("camera"))
        self.assertFalse(is_alpr_surveillance_type(None))

    def test_overpass_and_geojson_and_csv_parsing(self) -> None:
        ov_bytes = json.dumps(_sample_overpass()).encode("utf-8")
        ov_recs = parse_payload(ov_bytes, filename="overpass.json")
        self.assertEqual(len(ov_recs), 1)
        self.assertEqual(ov_recs[0]["id"], "alpr:2001")
        self.assertEqual(ov_recs[0]["manufacturer"], "Axis")
        self.assertEqual(ov_recs[0]["direction_deg"], 270.0)

        gz_bytes = gzip.compress(json.dumps(_sample_geojson()).encode("utf-8"))
        gz_recs = parse_payload(gz_bytes, filename="cameras.geojson.gz")
        self.assertEqual(len(gz_recs), 3)
        self.assertEqual(gz_recs[0]["manufacturer"], "Flock Safety")
        self.assertEqual(gz_recs[1]["direction_deg"], 315.0)  # NW

        csv_bytes = (
            "id,lat,lon,vendor,operator,city,state,direction\n"
            "csv:1,30.25,-97.75,Verkada,City Hall,Austin,TX,45\n"
        ).encode("utf-8")
        csv_recs = parse_payload(csv_bytes, filename="sample.csv")
        self.assertEqual(len(csv_recs), 1)
        self.assertEqual(csv_recs[0]["manufacturer"], "Verkada")
        self.assertEqual(csv_recs[0]["direction_deg"], 45.0)

    def test_geo_math_and_overpass_query(self) -> None:
        d = haversine_km(30.2672, -97.7431, 30.2750, -97.7520)
        self.assertGreater(d, 1.0)
        self.assertLess(d, 1.5)
        brg = bearing_deg(30.0, -97.0, 31.0, -97.0)
        self.assertAlmostEqual(brg, 0.0, places=1)
        self.assertEqual(cardinal_direction(brg), "N")
        self.assertEqual(cardinal_direction(90.0), "E")

        q = build_overpass_query((30.1, -97.9, 30.4, -97.6))
        self.assertIn("ALPR", q)
        self.assertIn("30.100000,-97.900000,30.400000,-97.600000", q)


class TestDeFlockStoreAndUpdater(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.db_path = Path(self._tmp.name) / "deflock.db"
        self.store = DeFlockStore(self.db_path)

    def tearDown(self) -> None:
        self.store.close()
        self._tmp.cleanup()

    def test_fts_search_filters_nearby_bbox_and_export(self) -> None:
        self.assertTrue(is_stale(self.store))
        recs = parse_payload(json.dumps(_sample_geojson()).encode("utf-8"))
        summary = self.store.upsert_cameras(recs, source_name="test-seed", source_url="memory")
        self.assertEqual(summary["upserted"], 3)
        self.assertEqual(summary["total"], 3)
        self.assertFalse(is_stale(self.store))

        # FTS prefix search
        res = self.store.search("flock congress")
        self.assertEqual(res["total"], 1)
        self.assertEqual(res["cameras"][0]["id"], "alpr:1001")

        # Filter by state & vendor
        res_tx = self.store.search("", state="TX", manufacturer="motorola")
        self.assertEqual(res_tx["total"], 1)
        self.assertEqual(res_tx["cameras"][0]["model"], "L6Q")

        # Nearby Haversine search
        near = self.store.nearby(30.2672, -97.7431, radius_km=5.0)
        self.assertEqual(len(near), 2)
        self.assertEqual(near[0]["id"], "alpr:1001")
        self.assertEqual(near[0]["distance_km"], 0.0)

        # BBox viewport query
        bb = self.store.in_bbox(30.0, -98.0, 30.5, -97.5, limit=1)
        self.assertEqual(bb["total_in_bbox"], 2)
        self.assertEqual(bb["returned"], 1)
        self.assertTrue(bb["truncated"])

        # Detail lookup by raw numeric OSM ID
        cam = self.store.get_camera("1001")
        self.assertIsNotNone(cam)
        self.assertEqual(cam["operator"], "Austin PD")

        # Stats & GeoJSON export
        st = self.store.stats()
        self.assertEqual(st["total_cameras"], 3)
        self.assertEqual(st["regions"]["us"], 3)
        fc = self.store.export_geojson(res["cameras"])
        self.assertEqual(fc["type"], "FeatureCollection")
        self.assertEqual(len(fc["features"]), 1)

        # Persistence across reopen
        self.store.close()
        reopened = DeFlockStore(self.db_path)
        self.assertEqual(reopened.stats()["total_cameras"], 3)
        reopened.close()

    def test_updater_geojson_overpass_ssrf_and_import_file(self) -> None:
        updater = DeFlockUpdater(self.store)

        # SSRF blocks loopback URL
        with self.assertRaises(DeFlockUpdateError):
            updater.sync_geojson(url="http://127.0.0.1:8080/cameras.geojson")

        # Mock bulk gzipped GeoJSON download (bypass DNS inside offline sandbox)
        gz_payload = gzip.compress(json.dumps(_sample_geojson()).encode("utf-8"))
        mock_get = MagicMock()
        mock_get.content = gz_payload
        mock_get.raise_for_status = MagicMock()
        with patch("jarvis.deflock.updater.check_ssrf", return_value=None), \
             patch("jarvis.deflock.updater.httpx.get", return_value=mock_get):
            res = updater.sync_geojson(url="https://data.dontgetflocked.com/cameras.geojson.gz")
        self.assertEqual(res["total"], 3)
        self.assertEqual(res["source_name"], "deflock-geojson")

        # Mock Overpass fallback when bulk fails
        mock_post = MagicMock()
        mock_post.json.return_value = _sample_overpass()
        mock_post.raise_for_status = MagicMock()
        with patch("jarvis.deflock.updater.check_ssrf", return_value=None), \
             patch("jarvis.deflock.updater.httpx.get", side_effect=httpx.ConnectError("offline")), \
             patch("jarvis.deflock.updater.httpx.post", return_value=mock_post):
            res_fb = updater.sync_auto(bbox=(30.2, -97.8, 30.3, -97.7))
        self.assertEqual(res_fb["source_name"], "osm-overpass")
        self.assertEqual(res_fb["total"], 4)
        self.assertIn("fallback_from", res_fb)

        # Direct lat,lon geocoding works offline without HTTP
        geo = geocode_place("30.2672, -97.7431")
        self.assertEqual(geo["source"], "coordinates")
        self.assertAlmostEqual(geo["lat"], 30.2672)

        # Local file import
        snap = Path(self._tmp.name) / "extra.csv"
        snap.write_text("id,lat,lon,manufacturer\nextra:1,40.7128,-74.0060,Flock Safety\n", encoding="utf-8")
        res_imp = updater.import_file(snap)
        self.assertEqual(res_imp["upserted"], 1)
        self.assertEqual(res_imp["total"], 5)


class TestDeFlockToolAndWebHUD(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.jarvis_home = (Path(self._tmp.name) / "jh").resolve()
        self.jarvis_home.mkdir(parents=True, exist_ok=True)
        self._env_patch = patch.dict(os.environ, {"JARVIS_HOME": str(self.jarvis_home)}, clear=False)
        self._env_patch.start()
        self._audio_patch = patch("jarvis.voice.audio_manager.AudioManager.play", return_value=False)
        self._audio_patch.start()
        self._ollama_patch = patch("jarvis.core.ollama_client.httpx.get", side_effect=httpx.ConnectError("offline"))
        self._ollama_patch.start()
        web_app.engine_state["engine"] = None
        self.client = web_app.app.test_client()

    def tearDown(self) -> None:
        eng = web_app.engine_state.get("engine")
        if eng is not None:
            eng.shutdown()
            web_app.engine_state["engine"] = None
        self._ollama_patch.stop()
        self._audio_patch.stop()
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_deflock_tool_commands(self) -> None:
        store = DeFlockStore(":memory:")
        tool = DeFlockTool(store=store)

        self.assertIn("0", tool.execute("status").output)
        self.assertIn(DEFAULT_MAP_URL, tool.execute("map").output)
        self.assertFalse(tool.execute("bogus").success)

        geojson_path = Path(self._tmp.name) / "seed.geojson"
        geojson_path.write_text(json.dumps(_sample_geojson()), encoding="utf-8")
        self.assertTrue(tool.execute(f"import {geojson_path}").success)

        search_res = tool.execute("search flock --state TX")
        self.assertTrue(search_res.success)
        self.assertIn("alpr:1001", search_res.output)

        near_res = tool.execute("near 30.2672,-97.7431 --radius 5")
        self.assertTrue(near_res.success)
        self.assertIn("Austin PD", near_res.output)

        show_res = tool.execute("show 1001")
        self.assertTrue(show_res.success)
        self.assertIn("Congress Ave", show_res.output)

        export_path = Path(self._tmp.name) / "out.geojson"
        exp_res = tool.execute(f"export {export_path} motorola")
        self.assertTrue(exp_res.success)
        exported = json.loads(export_path.read_text(encoding="utf-8"))
        self.assertEqual(len(exported["features"]), 1)
        store.close()

    def test_web_hud_deflock_endpoints(self) -> None:
        # Dedicated map page loads
        page = self.client.get("/deflock")
        self.assertEqual(page.status_code, 200)
        self.assertIn(b"DEFLOCK", page.data)

        # Import via raw GeoJSON body
        r_imp = self.client.post(
            "/api/deflock/import",
            data=json.dumps(_sample_geojson()),
            content_type="application/geo+json",
        )
        self.assertEqual(r_imp.status_code, 200)
        self.assertEqual(r_imp.get_json()["total"], 3)

        # Stats
        r_stats = self.client.get("/api/deflock/stats")
        self.assertEqual(r_stats.status_code, 200)
        self.assertEqual(r_stats.get_json()["total_cameras"], 3)

        # Search
        r_search = self.client.get("/api/deflock/search?q=flock&state=TX")
        self.assertEqual(r_search.status_code, 200)
        self.assertEqual(r_search.get_json()["total"], 1)

        # Nearby
        r_near = self.client.get("/api/deflock/nearby?lat=30.2672&lon=-97.7431&radius_km=5")
        self.assertEqual(r_near.status_code, 200)
        self.assertEqual(r_near.get_json()["count"], 2)

        # BBox GeoJSON
        r_bb = self.client.get("/api/deflock/bbox?south=30&west=-98&north=30.5&east=-97.5&format=geojson")
        self.assertEqual(r_bb.status_code, 200)
        bb_json = r_bb.get_json()
        self.assertEqual(bb_json["type"], "FeatureCollection")
        self.assertEqual(len(bb_json["features"]), 2)

        # Camera detail
        r_cam = self.client.get("/api/deflock/camera/alpr:1001")
        self.assertEqual(r_cam.status_code, 200)
        self.assertEqual(r_cam.get_json()["manufacturer"], "Flock Safety")
        self.assertEqual(self.client.get("/api/deflock/camera/alpr:999999").status_code, 404)

        # Export
        r_exp = self.client.get("/api/deflock/export?manufacturer=Genetec")
        self.assertEqual(r_exp.status_code, 200)
        exp_data = json.loads(r_exp.data.decode("utf-8"))
        self.assertEqual(len(exp_data["features"]), 1)

        # Update endpoint with mocked Overpass
        mock_post = MagicMock()
        mock_post.json.return_value = _sample_overpass()
        mock_post.raise_for_status = MagicMock()
        with patch("jarvis.deflock.updater.check_ssrf", return_value=None), \
             patch("jarvis.deflock.updater.httpx.post", return_value=mock_post):
            r_upd = self.client.post(
                "/api/deflock/update",
                json={"source": "overpass", "bbox": [30.2, -97.8, 30.3, -97.7]},
            )
        self.assertEqual(r_upd.status_code, 200)
        self.assertEqual(r_upd.get_json()["total"], 4)

    def test_deflock_js_syntax(self) -> None:
        node = shutil.which("node")
        if not node:
            self.skipTest("node not available")
        js_dir = Path(__file__).resolve().parent.parent / "web" / "static" / "js"
        for fname in ("deflock.js", "app.js"):
            proc = subprocess.run([node, "--check", str(js_dir / fname)], capture_output=True, text=True)
            self.assertEqual(proc.returncode, 0, msg=f"{fname}: {proc.stderr}")


if __name__ == "__main__":
    unittest.main()
