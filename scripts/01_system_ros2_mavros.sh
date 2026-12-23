#!/usr/bin/env bash
# Stage 1: System prep, Mid-360 Ethernet static IP, ROS 2 Jazzy, CycloneDDS, MAVROS, GeographicLib & udev rules.
# Idempotent; safe to re-run.
#
# Usage:
#   bash scripts/01_system_ros2_mavros.sh [WIRED_NIC_NAME] [NUC_LIDAR_IP_CIDR] [ROS_DOMAIN_ID]
# Optional environment flags:
#   ROS_APT_MIRROR=official|tuna   (default: official; use "tuna" in mainland China)
#   SKIP_UVCVIDEO_BLACKLIST=1      (set to 1 if host also uses a standard UVC webcam)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

WIRED_NIC="${1:-}"
LIDAR_HOST_CIDR="${2:-192.168.1.50/24}"
DOMAIN_ID="${3:-17}"
ROS_APT_MIRROR="${ROS_APT_MIRROR:-official}"
SKIP_UVCVIDEO_BLACKLIST="${SKIP_UVCVIDEO_BLACKLIST:-0}"

echo "=== [1/7] User groups (dialout, video, render) & mask ModemManager ==="
sudo usermod -aG dialout,video,render "$USER"
if systemctl list-unit-files ModemManager.service >/dev/null 2>&1; then
  sudo systemctl disable --now ModemManager || true
  sudo systemctl mask ModemManager || true
fi

echo "=== [2/7] Persistent static IP for Mid-360 (${LIDAR_HOST_CIDR}, never-default=yes) ==="
if command -v nmcli >/dev/null 2>&1 && systemctl is-active --quiet NetworkManager; then
  if [ -z "${WIRED_NIC}" ]; then
    WIRED_NIC="$(nmcli -t -f DEVICE,TYPE dev status | awk -F: '$2=="ethernet"{print $1; exit}' || true)"
  fi
  if [ -n "${WIRED_NIC}" ]; then
    CON_NAME="mid360-eth"
    if nmcli -t -f NAME con show | grep -Fxq "${CON_NAME}"; then
      sudo nmcli con modify "${CON_NAME}" \
        ifname "${WIRED_NIC}" \
        connection.autoconnect yes \
        connection.autoconnect-priority 100 \
        ipv4.method manual \
        ipv4.addresses "${LIDAR_HOST_CIDR}" \
        ipv4.gateway "" \
        ipv4.never-default yes \
        ipv6.method disabled
    else
      sudo nmcli con add type ethernet con-name "${CON_NAME}" \
        ifname "${WIRED_NIC}" \
        connection.autoconnect yes \
        connection.autoconnect-priority 100 \
        ipv4.method manual \
        ipv4.addresses "${LIDAR_HOST_CIDR}" \
        ipv4.gateway "" \
        ipv4.never-default yes \
        ipv6.method disabled
    fi
    nmcli -f connection.id,connection.interface-name,connection.autoconnect-priority,ipv4.method,ipv4.addresses,ipv4.never-default con show "${CON_NAME}"
  else
    echo "WARN: No ethernet interface detected; skip mid360-eth NetworkManager profile."
  fi
else
  echo "WARN: NetworkManager/nmcli not active (e.g. Ubuntu Server using netplan)."
  echo "      Manually configure a static ${LIDAR_HOST_CIDR} without default gateway in /etc/netplan/."
fi

if [ "${LIDAR_HOST_CIDR}" != "192.168.1.50/24" ]; then
  echo "NOTE: Custom NUC LiDAR IP (${LIDAR_HOST_CIDR}) selected; update host_net_info in config/mid360/MID360_config.json to match."
fi

echo "=== [3/7] Add ROS 2 Jazzy APT repository (mirror=${ROS_APT_MIRROR}) ==="
sudo apt-get update
sudo apt-get install -y software-properties-common curl gnupg lsb-release ca-certificates patch
sudo add-apt-repository -y universe

# Download key in userspace so user http_proxy/https_proxy env vars are respected!
TMP_KEY="/tmp/ros-archive-keyring.gpg"
rm -f "${TMP_KEY}"
if [ "${ROS_APT_MIRROR}" = "tuna" ]; then
  curl -fsSL --retry 3 "https://mirrors.tuna.tsinghua.edu.cn/rosdistro/ros.key" -o "${TMP_KEY}" \
    || curl -fsSL --retry 3 "https://raw.githubusercontent.com/ros/rosdistro/master/ros.key" -o "${TMP_KEY}"
else
  curl -fsSL --retry 3 "https://raw.githubusercontent.com/ros/rosdistro/master/ros.key" -o "${TMP_KEY}" \
    || curl -fsSL --retry 3 "https://mirrors.tuna.tsinghua.edu.cn/rosdistro/ros.key" -o "${TMP_KEY}"
fi
sudo mv "${TMP_KEY}" /usr/share/keyrings/ros-archive-keyring.gpg
sudo chmod 644 /usr/share/keyrings/ros-archive-keyring.gpg

ARCH="$(dpkg --print-architecture)"
CODENAME="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
if [ "${ROS_APT_MIRROR}" = "tuna" ]; then
  ROS_REPO="https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu"
else
  ROS_REPO="http://packages.ros.org/ros2/ubuntu"
fi
cat > /tmp/ros2.list << EOF
deb [arch=${ARCH} signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] ${ROS_REPO} ${CODENAME} main
EOF
sudo mv /tmp/ros2.list /etc/apt/sources.list.d/ros2.list

echo "=== [4/7] Install ROS 2 Jazzy, CycloneDDS, MAVROS & build dependencies ==="
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  ros-jazzy-desktop \
  ros-dev-tools \
  ros-jazzy-rmw-cyclonedds-cpp \
  ros-jazzy-pcl-conversions \
  ros-jazzy-pcl-msgs \
  ros-jazzy-pcl-ros \
  ros-jazzy-tf2-eigen \
  ros-jazzy-mavros \
  ros-jazzy-mavros-extras \
  ros-jazzy-diagnostic-updater \
  ros-jazzy-xacro \
  ros-jazzy-cv-bridge \
  ros-jazzy-image-transport \
  ros-jazzy-image-transport-plugins \
  git patch build-essential cmake pkg-config \
  libeigen3-dev libpcl-dev libusb-1.0-0-dev libudev-dev \
  libglfw3-dev libgtk-3-dev libssl-dev libgl1-mesa-dev libglu1-mesa-dev \
  nlohmann-json3-dev python3-colcon-common-extensions python3-rosdep python3-vcstool python3-pytest

# Remove apt V4L2 librealsense2 if present (conflicts with RSUSB source build in /usr/local)
sudo DEBIAN_FRONTEND=noninteractive apt-get remove -y \
  ros-jazzy-realsense2-camera ros-jazzy-realsense2-camera-msgs \
  ros-jazzy-realsense2-description ros-jazzy-librealsense2 2>/dev/null || true

echo "=== [5/7] rosdep (best-effort) & MAVROS GeographicLib datasets ==="
if [ ! -f /etc/ros/rosdep/sources.list.d/20-default.list ]; then
  sudo -E rosdep init || echo "WARN: rosdep init skipped (network/proxy); continuing."
fi
rosdep update || echo "WARN: rosdep update skipped; continuing."

if [ ! -f /usr/share/GeographicLib/geoids/egm96-5.pgm ]; then
  if [ -x /opt/ros/jazzy/lib/mavros/install_geographiclib_datasets.sh ]; then
    sudo -E bash /opt/ros/jazzy/lib/mavros/install_geographiclib_datasets.sh
  else
    curl -fsSL --retry 3 "https://raw.githubusercontent.com/mavlink/mavros/ros2/mavros/scripts/install_geographiclib_datasets.sh" -o /tmp/install_geolib.sh
    sudo -E bash /tmp/install_geolib.sh
    rm -f /tmp/install_geolib.sh
  fi
fi

echo "=== [6/7] Install udev rules (RealSense RSUSB + PX4 FCU) & optional uvcvideo blacklist ==="
if [ -f "${REPO_DIR}/config/udev/99-realsense-libusb.rules" ]; then
  sudo cp "${REPO_DIR}/config/udev/99-realsense-libusb.rules" /etc/udev/rules.d/
fi
if [ -f "${REPO_DIR}/config/udev/99-px4-fcu.rules" ]; then
  sudo cp "${REPO_DIR}/config/udev/99-px4-fcu.rules" /etc/udev/rules.d/
fi
if [ "${SKIP_UVCVIDEO_BLACKLIST}" = "0" ] && [ -f "${REPO_DIR}/config/udev/blacklist-uvcvideo-for-rsusb.conf" ]; then
  echo "INFO: Blacklisting kernel uvcvideo so RSUSB libusb owns RealSense exclusively (set SKIP_UVCVIDEO_BLACKLIST=1 to keep standard webcams)."
  sudo cp "${REPO_DIR}/config/udev/blacklist-uvcvideo-for-rsusb.conf" /etc/modprobe.d/
  sudo modprobe -r uvcvideo 2>/dev/null || true
fi
sudo udevadm control --reload-rules
sudo udevadm trigger

echo "=== [7/7] Configure ~/.bashrc ROS 2 Jazzy + CycloneDDS + localhost isolation ==="
python3 - "${HOME}/.bashrc" "${REPO_DIR}" "${DOMAIN_ID}" << "PY"
import pathlib, re, sys

bashrc = pathlib.Path(sys.argv[1])
repo = sys.argv[2]
domain = sys.argv[3]
block = (
    "# >>> SUPERUAV_ROS2_JAZZY >>>\n"
    "source /opt/ros/jazzy/setup.bash\n"
    f'if [ -f "{repo}/install/setup.bash" ]; then\n'
    f'  source "{repo}/install/setup.bash"\n'
    "fi\n"
    f'export SUPERUAV_CONFIG_DIR="{repo}/config"\n'
    "export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp\n"
    f"export ROS_DOMAIN_ID={domain}\n"
    "# Lock discovery to localhost for single-drone onboard safety (prevents lab Wi-Fi cross-talk & LiDAR NIC multicast)\n"
    "export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST\n"
    "# <<< SUPERUAV_ROS2_JAZZY <<<"
)
text = bashrc.read_text(encoding="utf-8") if bashrc.exists() else ""
pattern = re.compile(r"# >>> SUPERUAV_ROS2_JAZZY >>>.*?# <<< SUPERUAV_ROS2_JAZZY <<<", re.S)
if pattern.search(text):
    text = pattern.sub(block, text)
else:
    text = text.rstrip() + "\n\n" + block + "\n"
bashrc.write_text(text, encoding="utf-8")
PY

echo "DONE: Stage 1 complete. Log out & back in (or reboot) for dialout/video/render group membership to take effect."
