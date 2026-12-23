#!/usr/bin/env bash
# Stage 5: Bench hardware & EKF2 fusion verification (run AFTER connecting Mid-360, Pixhawk 6C, and optional D435i; PROPS OFF!).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
LIDAR_IP="${1:-$(python3 -c "import json; print(json.load(open('${REPO_DIR}/config/mid360/MID360_config.json'))['lidar_configs'][0]['ip'])")}"

set +u
source /opt/ros/jazzy/setup.bash
source "${REPO_DIR}/install/setup.bash"
set -u
export SUPERUAV_CONFIG_DIR="${REPO_DIR}/config"
export RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION:-rmw_cyclonedds_cpp}"
export ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-17}"
export ROS_AUTOMATIC_DISCOVERY_RANGE="${ROS_AUTOMATIC_DISCOVERY_RANGE:-LOCALHOST}"

echo "=== [1/4] Physical Interfaces Check (PROPS MUST BE OFF!) ==="
echo "--- Wired Ethernet interfaces ---"
ip -br addr show | grep -E "^(en|eth)" || true
echo "--- Ping Mid-360 (${LIDAR_IP}) ---"
ping -c 3 -W 1 "${LIDAR_IP}" || echo "WARN: Cannot ping Mid-360 (${LIDAR_IP}); check power, cable, NIC static IP, and MID360_config.json."
echo "--- PX4 USB Serial ---"
ls -la /dev/ttyACM* /dev/px4_fcu 2>/dev/null || echo "WARN: No /dev/ttyACM* found; check USB cable to Pixhawk 6C."
echo "--- RealSense D435i (RSUSB) ---"
rs-enumerate-devices -s 2>&1 || echo "INFO: No RealSense device attached."

echo ""
echo "=== [2/4] Live ROS 2 Topics Check (run while superuav_bringup is running) ==="
TOPICS="$(ros2 topic list --no-daemon 2>/dev/null || true)"
CORE_MISSING=0
for t in /mavros/state /mavros/imu/data /livox/lidar /livox/imu /aft_mapped_to_init /mavros/vision_pose/pose /mavros/local_position/odom; do
  if printf "%s\n" "${TOPICS}" | grep -Fxq "$t"; then
    echo "[CORE OK]      $t"
  else
    echo "[CORE MISSING] $t"
    CORE_MISSING=$((CORE_MISSING + 1))
  fi
done
for t in /camera/color/image_raw /camera/aligned_depth_to_color/image_raw; do
  if printf "%s\n" "${TOPICS}" | grep -Fxq "$t"; then
    echo "[OPT  OK]      $t"
  else
    echo "[OPT  OFF]     $t (pass enable_realsense:=true to enable)"
  fi
done

echo ""
echo "=== [3/4] Quick MAVROS state sample (3s timeout) ==="
timeout 3 ros2 topic echo --no-daemon --once /mavros/state 2>&1 || echo "INFO: /mavros/state not active yet."

echo ""
echo "=== [4/4] Quick vision_pose & local_position/odom sample (with sensor_data QoS) ==="
timeout 3 ros2 topic echo --no-daemon --once /mavros/vision_pose/pose 2>&1 || echo "INFO: /mavros/vision_pose/pose not active yet."
timeout 3 ros2 topic echo --no-daemon --qos-profile sensor_data --once /mavros/local_position/odom 2>&1 || echo "INFO: /mavros/local_position/odom not active yet."

exit "${CORE_MISSING}"
