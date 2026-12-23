#!/usr/bin/env bash
# Stage 4: Zero-hardware end-to-end offline verification (system, libraries, RSUSB backend, QoS & loopback test).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

MPID=""
BPID=""
cleanup() {
  kill "${BPID}" "${MPID}" 2>/dev/null || true
  pkill -f "mavros_node|vision_pose_bridge_node|pointlio_mapping" 2>/dev/null || true
  rm -f /tmp/verify_step.out /tmp/verify_plio.log /tmp/verify_mavros.log /tmp/verify_bridge.log /tmp/verify_loopback.log
}
trap cleanup EXIT

PASS=0
FAIL=0
check() {
  local name="$1"; shift
  if "$@" >/tmp/verify_step.out 2>&1; then
    echo "[PASS] ${name}"
    PASS=$((PASS + 1))
  else
    echo "[FAIL] ${name}"
    sed 's/^/       /' /tmp/verify_step.out | tail -n 15
    FAIL=$((FAIL + 1))
  fi
}

set +u
source /opt/ros/jazzy/setup.bash
source "${REPO_DIR}/install/setup.bash"
set -u
export SUPERUAV_CONFIG_DIR="${REPO_DIR}/config"
export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp
export ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-17}"
export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST

EXPECTED_HOST_IP="$(python3 -c "import json; print(json.load(open('${REPO_DIR}/config/mid360/MID360_config.json'))['MID360']['host_net_info']['cmd_data_ip'])")"

echo "=== Offline Verification on $(hostname) ($(uname -r)) ==="

check "ModemManager is masked or absent" bash -c 'st="$(systemctl is-enabled ModemManager 2>&1 || true)"; [ "$st" = "masked" ] || ! systemctl list-unit-files ModemManager.service >/dev/null 2>&1'
check "User belongs to dialout, video, and render groups" bash -c '
  for g in dialout video render; do
    getent group "$g" | awk -F: "{print \$4}" | tr "," "\n" | grep -Fxq "$USER" || { echo "Missing group: $g"; exit 1; }
  done
'
check "Ethernet profile has static IP (${EXPECTED_HOST_IP}) & never-default=yes" bash -c "
  if ! command -v nmcli >/dev/null 2>&1 || ! systemctl is-active --quiet NetworkManager; then
    echo 'NetworkManager inactive (manual netplan assumed)'; exit 0
  fi
  OUT=\$(nmcli -t -f ipv4.addresses,ipv4.never-default con show mid360-eth 2>/dev/null || nmcli -t -f ipv4.addresses,ipv4.never-default con show mid360-usb-eth)
  echo \"\$OUT\"
  echo \"\$OUT\" | grep -q '${EXPECTED_HOST_IP}/'
  echo \"\$OUT\" | grep -qiE 'ipv4\.never-default:(yes|true|是)'
"
check "RealSense udev rule installed" test -f /etc/udev/rules.d/99-realsense-libusb.rules
check "PX4 udev rule installed" test -f /etc/udev/rules.d/99-px4-fcu.rules
check "uvcvideo blacklist installed for RSUSB" test -f /etc/modprobe.d/blacklist-uvcvideo-for-rsusb.conf
check "GeographicLib egm96-5 installed" test -f /usr/share/GeographicLib/geoids/egm96-5.pgm
check "Livox-SDK2 shared lib installed" test -f /usr/local/lib/liblivox_lidar_sdk_shared.so
check "librealsense2 v2.59.2 installed in /usr/local/lib" test -f /usr/local/lib/librealsense2.so.2.59.2
check "librealsense2 built with RSUSB (0 v4l_backend symbols)" bash -c 'test "$(nm -DC /usr/local/lib/librealsense2.so.2.59.2 | grep -c v4l_backend || true)" -eq 0'
check "realsense2_camera links against /usr/local/lib/librealsense2.so" bash -c "ldd '${REPO_DIR}/install/realsense2_camera/lib/librealsense2_camera.so' | grep -q '/usr/local/lib/librealsense2.so'"
check "livox_ros_driver2 CustomMsg interface registered" ros2 interface show livox_ros_driver2/msg/CustomMsg
check "point_lio executable exists" test -x "${REPO_DIR}/install/point_lio/lib/point_lio/pointlio_mapping"
check "vision_pose_bridge unit tests pass" python3 -m pytest -q "${REPO_DIR}/src/vision_pose_bridge/test"
check "superuav_bringup launch files installed" test -f "${REPO_DIR}/install/superuav_bringup/share/superuav_bringup/launch/bringup.launch.py"

echo "=== Live ROS 2 Loopback Test: Point-LIO config + MAVROS (namespace:=mavros) + vision_pose_bridge ==="
timeout 4 ros2 launch superuav_bringup point_lio.launch.py >/tmp/verify_plio.log 2>&1 || true
check "Point-LIO loads mid360_uav.yaml with lidar_type: 1" grep -q "lidar_type: 1" /tmp/verify_plio.log

ros2 launch superuav_bringup mavros.launch.py fcu_url:=udp://:14540@127.0.0.1:14557 >/tmp/verify_mavros.log 2>&1 &
MPID=$!
ros2 run vision_pose_bridge vision_pose_bridge_node >/tmp/verify_bridge.log 2>&1 &
BPID=$!
sleep 4

check "MAVROS + bridge connected on /mavros/vision_pose/pose (Pub>=1, Sub>=1)" bash -c '
  INFO=$(ros2 topic info --no-daemon -v /mavros/vision_pose/pose)
  echo "$INFO"
  echo "$INFO" | grep -q "Publisher count: 1"
  echo "$INFO" | grep -q "Subscription count: 1"
'

python3 - << "PY" >/tmp/verify_loopback.log 2>&1
import time, rclpy
from rclpy.qos import QoSProfile, ReliabilityPolicy, DurabilityPolicy, HistoryPolicy
from nav_msgs.msg import Odometry
from geometry_msgs.msg import PoseStamped

rclpy.init()
node = rclpy.create_node("verify_loopback")
qos = QoSProfile(reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.VOLATILE, history=HistoryPolicy.KEEP_LAST, depth=10)
got = []
node.create_subscription(PoseStamped, "/mavros/vision_pose/pose", lambda m: got.append(m), qos)
pub = node.create_publisher(Odometry, "/aft_mapped_to_init", qos)

t0 = time.time()
while time.time() - t0 < 5.0 and not got:
    msg = Odometry()
    msg.pose.pose.position.x = 1.23
    msg.pose.pose.position.y = -0.45
    msg.pose.pose.position.z = 0.67
    msg.pose.pose.orientation.w = 1.0
    pub.publish(msg)
    rclpy.spin_once(node, timeout_sec=0.1)

node.destroy_node()
rclpy.shutdown()
if not got:
    raise SystemExit("No PoseStamped received on /mavros/vision_pose/pose")
p = got[0].pose.position
assert abs(p.x - 1.23) < 1e-6 and abs(p.y + 0.45) < 1e-6 and abs(p.z - 0.67) < 1e-6, f"Unexpected pose {p}"
print(f"Loopback OK: received ({p.x}, {p.y}, {p.z}) frame={got[0].header.frame_id}")
PY
LB_OK=$?
check "End-to-end synthetic Odometry -> vision_pose_bridge -> /mavros/vision_pose/pose" bash -c "cat /tmp/verify_loopback.log && exit ${LB_OK}"

echo "=== Summary: PASS=${PASS}, FAIL=${FAIL} ==="
exit "${FAIL}"
