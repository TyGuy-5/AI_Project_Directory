/**
 * J.A.R.V.I.S. // DeFlock ALPR Map & Searchable Database Client
 * Works with Leaflet + MarkerCluster when online, and gracefully keeps
 * search, filtering, import, and export operational offline.
 */

document.addEventListener("DOMContentLoaded", () => {
  // DOM elements
  const statTotal = document.getElementById("statTotal");
  const statVisible = document.getElementById("statVisible");
  const statSynced = document.getElementById("statSynced");
  const dbSourceLabel = document.getElementById("dbSourceLabel");
  const vendorChips = document.getElementById("vendorChips");
  const resultsList = document.getElementById("resultsList");
  const resultsCount = document.getElementById("resultsCount");
  const prevPageBtn = document.getElementById("prevPageBtn");
  const nextPageBtn = document.getElementById("nextPageBtn");
  const pageLabel = document.getElementById("pageLabel");

  const searchForm = document.getElementById("searchForm");
  const searchInput = document.getElementById("searchInput");
  const jumpForm = document.getElementById("jumpForm");
  const jumpInput = document.getElementById("jumpInput");
  const locateBtn = document.getElementById("locateBtn");
  const filterVendor = document.getElementById("filterVendor");
  const filterOperator = document.getElementById("filterOperator");
  const filterState = document.getElementById("filterState");
  const filterRegion = document.getElementById("filterRegion");
  const radiusToggle = document.getElementById("radiusToggle");
  const radiusRange = document.getElementById("radiusRange");
  const radiusLabel = document.getElementById("radiusLabel");
  const clearFiltersBtn = document.getElementById("clearFiltersBtn");

  const syncBulkBtn = document.getElementById("syncBulkBtn");
  const syncViewportBtn = document.getElementById("syncViewportBtn");
  const importFileInput = document.getElementById("importFileInput");
  const exportLink = document.getElementById("exportLink");
  const godseyeBtn = document.getElementById("godseyeBtn");

  const statusBanner = document.getElementById("statusBanner");
  const statusBannerText = document.getElementById("statusBannerText");
  const statusBannerClose = document.getElementById("statusBannerClose");
  const mapOfflineNotice = document.getElementById("mapOfflineNotice");

  const inspector = document.getElementById("inspector");
  const inspTitle = document.getElementById("inspTitle");
  const inspSubtitle = document.getElementById("inspSubtitle");
  const inspBody = document.getElementById("inspBody");
  const inspCloseBtn = document.getElementById("inspCloseBtn");
  const inspOsmLink = document.getElementById("inspOsmLink");
  const inspMapsLink = document.getElementById("inspMapsLink");

  // State
  const PAGE_SIZE = 30;
  let currentOffset = 0;
  let totalMatches = 0;
  let radiusMode = false;
  let radiusCenter = null; // { lat, lon }
  let map = null;
  let markerLayer = null;
  let fovLayer = null;
  let radiusOverlay = null;
  let bboxTimer = null;
  let godseyeInfo = null;

  function showBanner(text, isError = false) {
    statusBannerText.textContent = text;
    statusBanner.classList.toggle("error", isError);
    statusBanner.classList.remove("hidden");
  }
  statusBannerClose.addEventListener("click", () => statusBanner.classList.add("hidden"));

  function vendorColor(manufacturer) {
    const m = String(manufacturer || "").toLowerCase();
    if (m.includes("flock")) return "#ff4757";
    if (m.includes("motorola") || m.includes("vigilant")) return "#00f7ff";
    if (m.includes("genetec") || m.includes("autovu")) return "#ffb700";
    if (m.includes("axis")) return "#2ed573";
    if (m.includes("verkada")) return "#a55eea";
    return "#74b9ff";
  }

  function escapeHtml(value) {
    return String(value ?? "")
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;")
      .replaceAll('"', "&quot;");
  }

  function buildFilterParams(extra = {}) {
    const params = new URLSearchParams();
    const q = searchInput.value.trim();
    const mfr = filterVendor.value.trim();
    const op = filterOperator.value.trim();
    const st = filterState.value.trim();
    const reg = filterRegion.value.trim();
    if (q) params.set("q", q);
    if (mfr) params.set("manufacturer", mfr);
    if (op) params.set("operator", op);
    if (st) params.set("state", st);
    if (reg) params.set("region", reg);
    Object.entries(extra).forEach(([k, v]) => {
      if (v !== undefined && v !== null && String(v) !== "") params.set(k, String(v));
    });
    return params;
  }

  function updateExportHref() {
    exportLink.href = `/api/deflock/export?${buildFilterParams().toString()}`;
  }

  // ── Map Initialization (Leaflet + Dark Tiles) ─────────────
  function initMap() {
    if (typeof window.L === "undefined") {
      mapOfflineNotice.classList.remove("hidden");
      return;
    }

    map = L.map("map", {
      center: [39.5, -98.35],
      zoom: 4,
      zoomControl: true,
      preferCanvas: true,
    });

    const tiles = L.tileLayer(
      "https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png",
      {
        maxZoom: 20,
        subdomains: "abcd",
        attribution: "&copy; OpenStreetMap &copy; CARTO",
      }
    );
    tiles.addTo(map);

    if (typeof L.markerClusterGroup === "function") {
      markerLayer = L.markerClusterGroup({
        maxClusterRadius: 42,
        disableClusteringAtZoom: 16,
        chunkedLoading: true,
      });
    } else {
      markerLayer = L.layerGroup();
    }
    fovLayer = L.layerGroup();
    fovLayer.addTo(map);
    markerLayer.addTo(map);

    map.on("moveend", () => {
      clearTimeout(bboxTimer);
      bboxTimer = setTimeout(loadViewportCameras, 220);
    });

    map.on("click", (e) => {
      if (radiusMode) {
        radiusCenter = { lat: e.latlng.lat, lon: e.latlng.lng };
        renderRadiusOverlay();
        runSearch(true);
      }
    });
  }

  function destPoint(lat, lon, bearingDeg, distanceKm) {
    const R = 6371.0088;
    const brng = (bearingDeg * Math.PI) / 180;
    const phi1 = (lat * Math.PI) / 180;
    const lam1 = (lon * Math.PI) / 180;
    const d = distanceKm / R;
    const phi2 = Math.asin(
      Math.sin(phi1) * Math.cos(d) + Math.cos(phi1) * Math.sin(d) * Math.cos(brng)
    );
    const lam2 =
      lam1 +
      Math.atan2(
        Math.sin(brng) * Math.sin(d) * Math.cos(phi1),
        Math.cos(d) - Math.sin(phi1) * Math.sin(phi2)
      );
    return [(phi2 * 180) / Math.PI, (lam2 * 180) / Math.PI];
  }

  function renderRadiusOverlay() {
    if (!map) return;
    if (radiusOverlay) {
      map.removeLayer(radiusOverlay);
      radiusOverlay = null;
    }
    if (!radiusMode || !radiusCenter) return;
    const km = Number(radiusRange.value || 15);
    radiusOverlay = L.circle([radiusCenter.lat, radiusCenter.lon], {
      radius: km * 1000,
      color: "#00f7ff",
      weight: 1.5,
      fillColor: "#00f7ff",
      fillOpacity: 0.08,
      dashArray: "5, 6",
    }).addTo(map);
  }

  function renderCameraMarkers(cameras, drawFov = true) {
    if (!map || !markerLayer) return;
    markerLayer.clearLayers();
    fovLayer.clearLayers();

    const showWedges = drawFov && map.getZoom() >= 13;
    cameras.forEach((cam) => {
      const color = vendorColor(cam.manufacturer);
      const marker = L.circleMarker([cam.lat, cam.lon], {
        radius: 6,
        color: "#050911",
        weight: 1.2,
        fillColor: color,
        fillOpacity: 0.92,
      });

      const title = cam.manufacturer || "ALPR Camera";
      const op = cam.operator ? `<br>Operator: ${escapeHtml(cam.operator)}` : "";
      const dir =
        cam.direction_deg !== null && cam.direction_deg !== undefined
          ? `<br>Facing: ${Math.round(cam.direction_deg)}° ${escapeHtml(cam.direction_cardinal || "")}`
          : "";
      const loc = [cam.street, cam.city, cam.state].filter(Boolean).join(", ");
      const locLine = loc ? `<br>${escapeHtml(loc)}` : "";
      marker.bindTooltip(
        `<strong>${escapeHtml(title)}</strong>${op}${dir}${locLine}`,
        { direction: "top", offset: [0, -6] }
      );
      marker.on("click", () => inspectCamera(cam.id));
      markerLayer.addLayer(marker);

      if (showWedges && cam.direction_deg !== null && cam.direction_deg !== undefined) {
        const rangeKm = 0.075;
        const left = destPoint(cam.lat, cam.lon, cam.direction_deg - 24, rangeKm);
        const mid = destPoint(cam.lat, cam.lon, cam.direction_deg, rangeKm * 1.05);
        const right = destPoint(cam.lat, cam.lon, cam.direction_deg + 24, rangeKm);
        const wedge = L.polygon([[cam.lat, cam.lon], left, mid, right], {
          color: color,
          weight: 1,
          opacity: 0.55,
          fillColor: color,
          fillOpacity: 0.16,
          interactive: false,
        });
        fovLayer.addLayer(wedge);
      }
    });
  }

  // ── API Calls ─────────────────────────────────────────────
  async function loadStats() {
    try {
      const res = await fetch("/api/deflock/stats");
      if (!res.ok) return;
      const data = await res.json();
      statTotal.textContent = Number(data.total_cameras || 0).toLocaleString();
      dbSourceLabel.textContent = data.source_name || "no source";
      if (data.last_synced_iso) {
        statSynced.textContent = data.last_synced_iso.slice(0, 16).replace("T", " ") + "Z";
      } else {
        statSynced.textContent = "NEVER";
      }

      const mfrs = data.top_manufacturers || [];
      if (!mfrs.length) {
        vendorChips.innerHTML = `<span class="df-muted">No vendor data yet.</span>`;
      } else {
        vendorChips.innerHTML = "";
        mfrs.slice(0, 8).forEach((m) => {
          const chip = document.createElement("button");
          chip.type = "button";
          chip.className = "df-chip";
          if (filterVendor.value.trim().toLowerCase() === m.name.toLowerCase()) {
            chip.classList.add("active");
          }
          chip.textContent = `${m.name} (${m.count})`;
          chip.addEventListener("click", () => {
            if (filterVendor.value.trim().toLowerCase() === m.name.toLowerCase()) {
              filterVendor.value = "";
            } else {
              filterVendor.value = m.name;
            }
            loadStats();
            runSearch(true);
            loadViewportCameras();
          });
          vendorChips.appendChild(chip);
        });
      }
    } catch (err) {}
  }

  async function loadViewportCameras() {
    if (!map) return;
    const b = map.getBounds();
    const params = buildFilterParams({
      south: b.getSouth().toFixed(6),
      west: b.getWest().toFixed(6),
      north: b.getNorth().toFixed(6),
      east: b.getEast().toFixed(6),
      limit: 1800,
    });
    try {
      const res = await fetch(`/api/deflock/bbox?${params.toString()}`);
      if (!res.ok) return;
      const data = await res.json();
      const cams = data.cameras || [];
      renderCameraMarkers(cams, true);
      statVisible.textContent = data.truncated
        ? `${cams.length}/${Number(data.total_in_bbox).toLocaleString()}`
        : cams.length.toLocaleString();
    } catch (err) {}
  }

  async function runSearch(resetPage = false) {
    if (resetPage) currentOffset = 0;
    updateExportHref();

    if (radiusMode && radiusCenter) {
      const params = new URLSearchParams({
        lat: String(radiusCenter.lat),
        lon: String(radiusCenter.lon),
        radius_km: String(radiusRange.value || 15),
        limit: String(PAGE_SIZE),
      });
      if (filterVendor.value.trim()) params.set("manufacturer", filterVendor.value.trim());
      if (filterOperator.value.trim()) params.set("operator", filterOperator.value.trim());
      try {
        const res = await fetch(`/api/deflock/nearby?${params.toString()}`);
        const data = await res.json();
        const cams = data.cameras || [];
        totalMatches = cams.length;
        resultsCount.textContent = `${cams.length} within ${radiusRange.value} km`;
        renderResults(cams);
        prevPageBtn.disabled = true;
        nextPageBtn.disabled = true;
        pageLabel.textContent = "Radius";
      } catch (err) {
        showBanner("Nearby search failed.", true);
      }
      return;
    }

    const params = buildFilterParams({ limit: PAGE_SIZE, offset: currentOffset });
    try {
      const res = await fetch(`/api/deflock/search?${params.toString()}`);
      if (!res.ok) return;
      const data = await res.json();
      const cams = data.cameras || [];
      totalMatches = Number(data.total || 0);
      resultsCount.textContent = `${totalMatches.toLocaleString()} matching`;
      renderResults(cams);
      const pageNum = Math.floor(currentOffset / PAGE_SIZE) + 1;
      const totalPages = Math.max(1, Math.ceil(totalMatches / PAGE_SIZE));
      pageLabel.textContent = `Page ${pageNum} / ${totalPages}`;
      prevPageBtn.disabled = currentOffset <= 0;
      nextPageBtn.disabled = currentOffset + PAGE_SIZE >= totalMatches;
    } catch (err) {
      showBanner("Search request failed.", true);
    }
  }

  function renderResults(cameras) {
    if (!cameras.length) {
      if (Number(statTotal.textContent.replaceAll(",", "")) === 0) {
        resultsList.innerHTML = `<div class="df-empty">Database is empty.<br>Click <strong>SYNC FEED</strong> to pull the latest community DeFlock extract, zoom to a city and click <strong>FETCH VIEW</strong> (Overpass API), or <strong>IMPORT</strong> a local GeoJSON/CSV file.</div>`;
      } else {
        resultsList.innerHTML = `<div class="df-empty">No cameras match your current search/filters.</div>`;
      }
      return;
    }

    resultsList.innerHTML = "";
    cameras.forEach((cam) => {
      const card = document.createElement("div");
      card.className = "df-result-card";
      const title = cam.manufacturer || "ALPR Camera";
      const badge =
        cam.distance_km !== undefined
          ? `${Number(cam.distance_km).toFixed(2)} km ${cam.bearing_cardinal || ""}`
          : cam.region || "osm";
      const loc = [cam.street, cam.city, cam.state].filter(Boolean).join(", ");
      const metaParts = [];
      if (cam.operator) metaParts.push(`Op: ${cam.operator}`);
      if (cam.direction_deg !== null && cam.direction_deg !== undefined) {
        metaParts.push(`${Math.round(cam.direction_deg)}° ${cam.direction_cardinal || ""}`);
      }
      if (loc) metaParts.push(loc);
      metaParts.push(`${Number(cam.lat).toFixed(5)}, ${Number(cam.lon).toFixed(5)}`);

      card.innerHTML = `
        <div class="df-result-top">
          <span class="df-result-title">${escapeHtml(title)}</span>
          <span class="df-result-badge">${escapeHtml(badge)}</span>
        </div>
        <div class="df-result-meta">${escapeHtml(metaParts.join(" · "))}</div>
      `;
      card.addEventListener("click", () => {
        if (map) {
          map.flyTo([cam.lat, cam.lon], Math.max(map.getZoom(), 16), { duration: 0.6 });
        }
        inspectCamera(cam.id);
      });
      resultsList.appendChild(card);
    });
  }

  async function inspectCamera(cameraId) {
    try {
      const res = await fetch(`/api/deflock/camera/${encodeURIComponent(cameraId)}`);
      if (!res.ok) return;
      const cam = await res.json();
      inspTitle.textContent = cam.manufacturer || "ALPR Camera";
      inspSubtitle.textContent = cam.id;

      const fields = [
        ["Coordinates", `${Number(cam.lat).toFixed(6)}, ${Number(cam.lon).toFixed(6)}`],
        ["Operator", cam.operator || "—"],
        ["Model", cam.model || "—"],
        ["Camera Type", cam.camera_type || "—"],
        [
          "Direction",
          cam.direction_deg !== null && cam.direction_deg !== undefined
            ? `${Number(cam.direction_deg).toFixed(1)}° ${cam.direction_cardinal || ""}`
            : "—",
        ],
        ["Zone", cam.zone || "—"],
        ["Location", [cam.street, cam.city, cam.state].filter(Boolean).join(", ") || "—"],
        ["Ref", cam.ref || "—"],
        ["Last Verified", cam.last_verified || "Not recorded"],
        ["OSM Timestamp", cam.osm_timestamp || "—"],
        ["Source", cam.source || "—"],
      ];

      inspBody.innerHTML = fields
        .map(
          ([k, v]) =>
            `<div class="df-kv"><span class="df-k">${escapeHtml(k)}</span><span class="df-v">${escapeHtml(v)}</span></div>`
        )
        .join("");

      if (cam.tags && Object.keys(cam.tags).length) {
        const pre = document.createElement("pre");
        pre.className = "df-tags-pre";
        pre.textContent = JSON.stringify(cam.tags, null, 2);
        inspBody.appendChild(pre);
      }

      if (cam.osm_id) {
        inspOsmLink.href = `https://www.openstreetmap.org/node/${encodeURIComponent(cam.osm_id)}`;
        inspOsmLink.classList.remove("hidden");
      } else {
        inspOsmLink.classList.add("hidden");
      }
      inspMapsLink.href = `https://www.google.com/maps?q=${encodeURIComponent(`${cam.lat},${cam.lon}`)}`;
      inspector.classList.remove("hidden");
    } catch (err) {}
  }

  inspCloseBtn.addEventListener("click", () => inspector.classList.add("hidden"));

  // ── Actions ───────────────────────────────────────────────
  searchForm.addEventListener("submit", (e) => {
    e.preventDefault();
    runSearch(true);
    loadViewportCameras();
  });

  [filterVendor, filterOperator, filterState].forEach((el) => {
    el.addEventListener("change", () => {
      runSearch(true);
      loadViewportCameras();
    });
  });
  filterRegion.addEventListener("change", () => {
    runSearch(true);
    loadViewportCameras();
  });

  radiusToggle.addEventListener("change", () => {
    radiusMode = radiusToggle.checked;
    radiusRange.disabled = !radiusMode;
    if (radiusMode && map && !radiusCenter) {
      const c = map.getCenter();
      radiusCenter = { lat: c.lat, lon: c.lng };
      showBanner("Radius mode active — click anywhere on the map to reposition search center.");
    }
    renderRadiusOverlay();
    runSearch(true);
  });

  radiusRange.addEventListener("input", () => {
    radiusLabel.textContent = `${radiusRange.value} km`;
    renderRadiusOverlay();
  });
  radiusRange.addEventListener("change", () => runSearch(true));

  clearFiltersBtn.addEventListener("click", () => {
    searchInput.value = "";
    filterVendor.value = "";
    filterOperator.value = "";
    filterState.value = "";
    filterRegion.value = "";
    radiusMode = false;
    radiusToggle.checked = false;
    radiusRange.disabled = true;
    radiusCenter = null;
    renderRadiusOverlay();
    loadStats();
    runSearch(true);
    loadViewportCameras();
  });

  prevPageBtn.addEventListener("click", () => {
    currentOffset = Math.max(0, currentOffset - PAGE_SIZE);
    runSearch(false);
  });
  nextPageBtn.addEventListener("click", () => {
    currentOffset += PAGE_SIZE;
    runSearch(false);
  });

  jumpForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    const q = jumpInput.value.trim();
    if (!q) return;
    showBanner(`Resolving "${q}"...`);
    try {
      const res = await fetch(`/api/deflock/geocode?q=${encodeURIComponent(q)}`);
      const data = await res.json();
      if (!res.ok) {
        showBanner(data.error || "Place not found.", true);
        return;
      }
      if (map) {
        const bb = data.bbox;
        if (Array.isArray(bb) && bb.length === 4) {
          map.fitBounds([
            [bb[0], bb[1]],
            [bb[2], bb[3]],
          ]);
        } else {
          map.setView([data.lat, data.lon], 13);
        }
      }
      if (radiusMode) {
        radiusCenter = { lat: data.lat, lon: data.lon };
        renderRadiusOverlay();
        runSearch(true);
      }
      showBanner(`Centered on ${data.display_name}`);
    } catch (err) {
      showBanner("Geocoding failed (offline?). Try entering lat,lon directly.", true);
    }
  });

  locateBtn.addEventListener("click", () => {
    if (!navigator.geolocation) {
      showBanner("Browser geolocation unavailable.", true);
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const { latitude, longitude } = pos.coords;
        if (map) map.setView([latitude, longitude], 13);
        radiusCenter = { lat: latitude, lon: longitude };
        if (radiusMode) {
          renderRadiusOverlay();
          runSearch(true);
        }
        showBanner(`Locked onto ${latitude.toFixed(4)}, ${longitude.toFixed(4)}`);
      },
      () => showBanner("Location permission denied or unavailable.", true)
    );
  });

  syncBulkBtn.addEventListener("click", async () => {
    syncBulkBtn.disabled = true;
    showBanner("Syncing latest DeFlock GeoJSON feed (this can take ~10–30s)...");
    try {
      const body = { source: "geojson" };
      const res = await fetch("/api/deflock/update", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const data = await res.json();
      if (!res.ok || !data.success) {
        showBanner(data.error || "Bulk sync failed. Try FETCH VIEW on a city or IMPORT a file.", true);
      } else {
        showBanner(
          `Synced ${Number(data.upserted).toLocaleString()} cameras (${Number(data.total).toLocaleString()} total indexed).`
        );
        await loadStats();
        runSearch(true);
        loadViewportCameras();
      }
    } catch (err) {
      showBanner(`Bulk sync error: ${err.message}`, true);
    } finally {
      syncBulkBtn.disabled = false;
    }
  });

  syncViewportBtn.addEventListener("click", async () => {
    if (!map) {
      showBanner("Map unavailable offline; use SYNC FEED or IMPORT.", true);
      return;
    }
    const b = map.getBounds();
    const spanLat = Math.abs(b.getNorth() - b.getSouth());
    const spanLon = Math.abs(b.getEast() - b.getWest());
    if (spanLat > 2.5 || spanLon > 3.5) {
      showBanner("Zoom in to a city or metro area before running Overpass FETCH VIEW.", true);
      return;
    }
    syncViewportBtn.disabled = true;
    showBanner("Querying OpenStreetMap Overpass API for visible ALPR cameras...");
    try {
      const res = await fetch("/api/deflock/update", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          source: "overpass",
          bbox: [b.getSouth(), b.getWest(), b.getNorth(), b.getEast()],
        }),
      });
      const data = await res.json();
      if (!res.ok || !data.success) {
        showBanner(data.error || "Overpass fetch failed.", true);
      } else {
        showBanner(
          `Fetched ${Number(data.fetched_count).toLocaleString()} ALPR nodes in view (${Number(data.total).toLocaleString()} total indexed).`
        );
        await loadStats();
        runSearch(true);
        loadViewportCameras();
      }
    } catch (err) {
      showBanner(`Overpass error: ${err.message}`, true);
    } finally {
      syncViewportBtn.disabled = false;
    }
  });

  importFileInput.addEventListener("change", async () => {
    const file = importFileInput.files && importFileInput.files[0];
    if (!file) return;
    showBanner(`Importing ${file.name}...`);
    const form = new FormData();
    form.append("file", file);
    try {
      const res = await fetch("/api/deflock/import", { method: "POST", body: form });
      const data = await res.json();
      if (!res.ok || !data.success) {
        showBanner(data.error || "Import failed.", true);
      } else {
        showBanner(
          `Imported ${Number(data.upserted).toLocaleString()} cameras from ${file.name} (${Number(data.total).toLocaleString()} total).`
        );
        await loadStats();
        runSearch(true);
        loadViewportCameras();
      }
    } catch (err) {
      showBanner(`Import error: ${err.message}`, true);
    } finally {
      importFileInput.value = "";
    }
  });

  async function checkGodsEye() {
    try {
      const res = await fetch("/api/godseye");
      if (!res.ok) return;
      const data = await res.json();
      if (data.installed) {
        godseyeInfo = data;
        godseyeBtn.classList.remove("hidden");
      }
    } catch (err) {}
  }

  godseyeBtn.addEventListener("click", async () => {
    if (!godseyeInfo) return;
    if (godseyeInfo.running) {
      window.open(godseyeInfo.url, "_blank", "noopener,noreferrer");
      return;
    }
    showBanner("Launching God's Eye View 3D globe...");
    try {
      const res = await fetch("/api/godseye/start", { method: "POST" });
      const data = await res.json();
      if (res.ok && data.success) {
        godseyeInfo.running = true;
        showBanner("God's Eye View started — opening 3D globe.");
        window.open(godseyeInfo.url, "_blank", "noopener,noreferrer");
      } else {
        showBanner(data.error || "Could not start God's Eye View.", true);
      }
    } catch (err) {
      showBanner(`God's Eye View error: ${err.message}`, true);
    }
  });

  // Boot
  initMap();
  loadStats();
  runSearch(true);
  loadViewportCameras();
  checkGodsEye();
});
