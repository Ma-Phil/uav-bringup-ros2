#!/usr/bin/env bash
# Stage 2: Fetch pinned upstream repositories (idempotent) and apply patches/*.patch via GNU patch.
# Works cleanly both with full Git checkouts and offline pre-staged source directories without .git.
#
# Usage: bash scripts/02_fetch_and_patch.sh [--skip-fetch]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
SKIP_FETCH=0
if [ "${1:-}" = "--skip-fetch" ]; then
  SKIP_FETCH=1
fi

mkdir -p "${REPO_DIR}/third_party" "${REPO_DIR}/src/external"

if [ "${SKIP_FETCH}" -eq 0 ]; then
  echo "=== [1/2] Importing pinned upstream repos ==="
  echo "TIP: If github.com is unreachable directly, export https_proxy/http_proxy first or pre-stage third_party/ & src/external/ and run with --skip-fetch."
  # sdk.repos uses exact tags -> --shallow --skip-existing is fast and idempotent
  vcs import --shallow --skip-existing "${REPO_DIR}/third_party" < "${REPO_DIR}/repos/sdk.repos"
  # ros2_ws.repos contains a raw commit SHA (point_lio_ros2) -> do NOT use --shallow with vcs!
  vcs import --skip-existing "${REPO_DIR}/src/external" < "${REPO_DIR}/repos/ros2_ws.repos"
else
  echo "=== [1/2] Skipping network fetch (--skip-fetch) ==="
fi

echo "=== [2/2] Applying patches and workspace markers ==="
# Prevent colcon from scanning third_party/ (especially third_party/librealsense/package.xml)
touch "${REPO_DIR}/third_party/COLCON_IGNORE"

# Skip optional Gazebo plugin inside realsense-ros
if [ -d "${REPO_DIR}/src/external/realsense-ros/realsense2_rgbd_plugin" ]; then
  touch "${REPO_DIR}/src/external/realsense-ros/realsense2_rgbd_plugin/COLCON_IGNORE"
fi

# Activate ROS 2 package.xml for livox_ros_driver2
if [ -f "${REPO_DIR}/src/external/livox_ros_driver2/package_ROS2.xml" ]; then
  cp -f "${REPO_DIR}/src/external/livox_ros_driver2/package_ROS2.xml" "${REPO_DIR}/src/external/livox_ros_driver2/package.xml"
fi

apply_patch_idempotent() {
  local target_dir="$1"
  local patch_file="$2"
  local label
  label="$(basename "${patch_file}")"
  if [ ! -d "${target_dir}" ]; then
    echo "ERROR: Missing target directory ${target_dir}" >&2
    exit 1
  fi
  if patch -d "${target_dir}" -p1 -R --dry-run -s --force < "${patch_file}" >/dev/null 2>&1; then
    echo "  [already applied] ${label}"
  elif patch -d "${target_dir}" -p1 --dry-run -s --force < "${patch_file}" >/dev/null 2>&1; then
    patch -d "${target_dir}" -p1 < "${patch_file}"
    echo "  [applied]         ${label}"
  else
    echo "ERROR: Patch ${label} failed dry-run against ${target_dir} (check pinned version or partial edits)." >&2
    exit 1
  fi
}

apply_patch_idempotent "${REPO_DIR}/third_party/Livox-SDK2"         "${REPO_DIR}/patches/livox_sdk2_gcc13.patch"
apply_patch_idempotent "${REPO_DIR}/third_party/librealsense"       "${REPO_DIR}/patches/librealsense_offline_yaml_cpp.patch"
apply_patch_idempotent "${REPO_DIR}/src/external/livox_ros_driver2" "${REPO_DIR}/patches/livox_driver2_jazzy.patch"
apply_patch_idempotent "${REPO_DIR}/src/external/point_lio_ros2"    "${REPO_DIR}/patches/point_lio_ros2_jazzy_mid360.patch"

echo "DONE: Stage 2 complete."
