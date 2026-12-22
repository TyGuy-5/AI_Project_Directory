#!/usr/bin/env bash
set -euo pipefail

repomix_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$repomix_dir/.." && pwd)"

usage() {
  cat <<'EOF'
Usage: ./repomix/pack-apps.sh [--all | --list | app ...]

Pack each app with its own Repomix configuration. With no arguments, all apps
are packed. Repomix is run via npx and requires Node.js/npm.

Apps:
  app-library          Apps/AppLibraryWorkspace
  jarvis               Apps/Assistant/jarvis
  jarvis-ios           Apps/Assistant/jarvis-ios
  gamesim              Apps/GameSim
  offline-maps         Apps/OfflineMapProject
  omnisuite            Apps/OmniSuite_Lite
  rocket-sim           Apps/Rocket Sim
  sensor-hub           Apps/Sensor_app
  cookbook             CookBook
  local-media-viewer   Local Media Viewer
  personal-website     Personal website
  recipies             Recipies
  portfolio            TyGuy-5.github.io
EOF
}

all_apps=(
  app-library jarvis jarvis-ios gamesim offline-maps omnisuite rocket-sim
  sensor-hub cookbook local-media-viewer personal-website recipies portfolio
)

if (($# == 0)); then
  selected_apps=("${all_apps[@]}")
elif [[ "$1" == "--list" ]]; then
  usage
  exit 0
elif [[ "$1" == "--all" ]]; then
  if (($# != 1)); then
    usage >&2
    exit 2
  fi
  selected_apps=("${all_apps[@]}")
else
  selected_apps=("$@")
fi

for app in "${selected_apps[@]}"; do
  case "$app" in
    app-library) app_dir="Apps/AppLibraryWorkspace" ;;
    jarvis) app_dir="Apps/Assistant/jarvis" ;;
    jarvis-ios) app_dir="Apps/Assistant/jarvis-ios" ;;
    gamesim) app_dir="Apps/GameSim" ;;
    offline-maps) app_dir="Apps/OfflineMapProject" ;;
    omnisuite) app_dir="Apps/OmniSuite_Lite" ;;
    rocket-sim) app_dir="Apps/Rocket Sim" ;;
    sensor-hub) app_dir="Apps/Sensor_app" ;;
    cookbook) app_dir="CookBook" ;;
    local-media-viewer) app_dir="Local Media Viewer" ;;
    personal-website) app_dir="Personal website" ;;
    recipies) app_dir="Recipies" ;;
    portfolio) app_dir="TyGuy-5.github.io" ;;
    *)
      printf 'Unknown app: %s\n\n' "$app" >&2
      usage >&2
      exit 2
      ;;
  esac

  printf '\nPacking %s (%s)\n' "$app" "$app_dir"
  (
    cd "$repo_root/$app_dir"
    npx --yes repomix@latest --config "$repomix_dir/configs/$app.json"
  )
done
