#!/usr/bin/env bash
# Stage 3: Build Livox-SDK2 -> librealsense (RSUSB backend) -> full ROS 2 Jazzy workspace.
# Optional env vars:
#   JOBS=<n>                           override parallel compile jobs (default: RAM-safe cap)
#   BUILD_REALSENSE_GUI=ON|OFF         build realsense-viewer GUI tool (default: ON)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Guard against OOM on 8-16 GiB NUCs: cap jobs at floor(RAM_GiB / 2) and nproc
MEM_GIB="$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)"
MAX_SAFE_JOBS=$(( MEM_GIB / 2 ))
[ "${MAX_SAFE_JOBS}" -lt 2 ] && MAX_SAFE_JOBS=2
CPU_JOBS="$(nproc)"
DEFAULT_JOBS=$(( CPU_JOBS < MAX_SAFE_JOBS ? CPU_JOBS : MAX_SAFE_JOBS ))
JOBS="${JOBS:-${DEFAULT_JOBS}}"
BUILD_REALSENSE_GUI="${BUILD_REALSENSE_GUI:-ON}"

echo "=== Build settings: JOBS=${JOBS} (CPU=${CPU_JOBS}, RAM=${MEM_GIB} GiB), BUILD_REALSENSE_GUI=${BUILD_REALSENSE_GUI} ==="

for req in   "${REPO_DIR}/third_party/Livox-SDK2/CMakeLists.txt"   "${REPO_DIR}/third_party/librealsense/CMakeLists.txt"   "${REPO_DIR}/third_party/libdeflate/libdeflate.h"   "${REPO_DIR}/third_party/fastcdr/CMakeLists.txt"   "${REPO_DIR}/third_party/yaml-cpp/include"   "${REPO_DIR}/src/external/livox_ros_driver2/package.xml"   "${REPO_DIR}/src/external/point_lio_ros2/package.xml"   "${REPO_DIR}/src/external/realsense-ros/realsense2_camera/package.xml"; do
  if [ ! -e "${req}" ]; then
    echo "ERROR: Missing required source path: ${req} (run scripts/02_fetch_and_patch.sh first)." >&2
    exit 1
  fi
done

echo "=== [1/3] Build & install Livox-SDK2 v1.3.1 ==="
mkdir -p "${REPO_DIR}/third_party/Livox-SDK2/build"
cd "${REPO_DIR}/third_party/Livox-SDK2/build"
cmake .. -DCMAKE_BUILD_TYPE=Release
make -j"${JOBS}"
sudo make install
sudo ldconfig

echo "=== [2/3] Build & install librealsense v2.59.2 (FORCE_RSUSB_BACKEND=ON) ==="
RS_BUILD="${REPO_DIR}/third_party/librealsense/build"
mkdir -p "${RS_BUILD}/third-party"
# Pre-stage libdeflate & fastcdr cleanly so CMake never needs github.com during configure
rm -rf "${RS_BUILD}/third-party/libdeflate" "${RS_BUILD}/third-party/fastcdr"
cp -a "${REPO_DIR}/third_party/libdeflate" "${RS_BUILD}/third-party/libdeflate"
cp -a "${REPO_DIR}/third_party/fastcdr" "${RS_BUILD}/third-party/fastcdr"
cd "${RS_BUILD}"
cmake ..   -DCMAKE_BUILD_TYPE=Release   -DFORCE_RSUSB_BACKEND=ON   -DUSE_EXTERNAL_NLOHMANN_JSON=ON   -DYAML_CPP_LOCAL_DIR="${REPO_DIR}/third_party/yaml-cpp"   -DCHECK_FOR_UPDATES=OFF   -DENABLE_AI_ASSISTANT=OFF   -DENABLE_STATS=OFF   -DBUILD_WITH_DDS=OFF   -DBUILD_EXAMPLES=ON   -DBUILD_GRAPHICAL_EXAMPLES="${BUILD_REALSENSE_GUI}"   -DBUILD_UNIT_TESTS=OFF   -DBUILD_PYTHON_BINDINGS=OFF
make -j"${JOBS}"
sudo make install
sudo ldconfig

echo "=== [3/3] Build full ROS 2 Jazzy workspace via colcon ==="
touch "${REPO_DIR}/third_party/COLCON_IGNORE"
cd "${REPO_DIR}"
set +u
source /opt/ros/jazzy/setup.bash
set -u
colcon build --base-paths src   --parallel-workers "${JOBS}"   --packages-select     livox_ros_driver2     point_lio     realsense2_camera_msgs     realsense2_description     realsense2_camera     vision_pose_bridge     superuav_bringup   --symlink-install   --cmake-args -DCMAKE_BUILD_TYPE=Release -DROS_EDITION=ROS2 -DDISTRO_ROS=jazzy

echo "DONE: Stage 3 complete. Run: bash scripts/04_verify_offline.sh"
