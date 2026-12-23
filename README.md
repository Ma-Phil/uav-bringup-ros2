# SuperUAV NUC — Ubuntu 24.04 + ROS 2 Jazzy Onboard Stack

**English** | [简体中文](README_zh.md) | [AI Agent Runbook (`AGENTS.md`)](AGENTS.md) | [Third-Party Notices](THIRD_PARTY_NOTICES.md)

[![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04%20LTS-E95420?logo=ubuntu)](https://releases.ubuntu.com/24.04/)
[![ROS 2](https://img.shields.io/badge/ROS%202-Jazzy%20Jalisco-22314E?logo=ros)](https://docs.ros.org/en/jazzy/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

A clean, reproducible onboard software stack and bringup repository for an Intel NUC quadrotor running **Ubuntu 24.04 LTS + ROS 2 Jazzy Jalisco**, pairing a **Livox Mid-360 LiDAR**, **Point-LIO**, **Pixhawk 6C (PX4 v1.13.3 + MAVROS)**, and **Intel RealSense D435i (RSUSB backend)**.

This repository is the **ROS 2 Jazzy** onboard companion stack corresponding to the hardware wiring and PX4 tuning documented in [Ma-Phil/SuperUAV-tutorial](https://ma-phil.github.io/SuperUAV-tutorial/) (which originally targeted Ubuntu 20.04 + ROS 1 Noetic).

> **Looking for an automated step-by-step runbook for an AI coding agent on a brand-new Ubuntu 24.04 NUC?** See [`AGENTS.md`](AGENTS.md).

---

## Features & Design Highlights

- **Light, Auditable Repository Pattern**: Third-party upstream repositories are never vendored into Git. Instead, exact tags/commits are pinned via `repos/*.repos` (`vcstool`), and every single modification to upstream code lives as an auditable unified diff under `patches/`.
- **Kernel-Agnostic RealSense D435i (`RSUSB`)**: Compiles `librealsense v2.59.2` with `-DFORCE_RSUSB_BACKEND=ON` (pure user-space `libusb`), completely immune to Ubuntu 24.04 HWE rolling kernels (tested on Linux `7.0.0-56-generic`), paired with a `uvcvideo` blacklist and `initial_reset: true` to prevent kernel/libusb endpoint races.
- **Zero-Regression PX4 `v1.13.3` Integration**: Retains `ros-jazzy-mavros` (PX4 `v1.13.3` predates `uXRCE-DDS`), forces `namespace:=mavros` to preserve `/mavros/*` topic parity, and includes a dedicated `vision_pose_bridge` with empirically matched QoS, NaN/Inf guards, and rigid-body mounting yaw conjugation.
- **20 Hz Real-Time LiDAR Odometry**: Drives Livox Mid-360 at `publish_freq:=20.0 Hz` (`~10,000 pts/scan`, 50 ms buffering latency) → **20 Hz Point-LIO** → **20 Hz `/mavros/vision_pose/pose`** → **30 Hz PX4 EKF2 `/mavros/local_position/odom`**.
- **Onboard-Safe DDS Isolation**: Defaults to **CycloneDDS** (`rmw_cyclonedds_cpp`), dedicated `ROS_DOMAIN_ID`, and `ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` to prevent multi-robot lab cross-talk and UDP multicast interference on the LiDAR Ethernet port.

---

## System Architecture

```mermaid
flowchart LR
    subgraph HW["Onboard Hardware"]
        Lidar["Livox Mid-360<br/>Ethernet 192.168.1.1xx"]
        Cam["Intel RealSense D435i<br/>USB 3.0 (5000M)"]
        FC["Pixhawk 6C (PX4 v1.13.3)<br/>USB /dev/ttyACM0 @ 921600"]
    end

    subgraph DRV["Drivers & SDKs (Ubuntu 24.04)"]
        LSDK["Livox-SDK2 v1.3.1<br/>+ livox_ros_driver2 1.2.6 (Jazzy)"]
        RSDK["librealsense v2.59.2 (RSUSB)<br/>+ realsense-ros 4.59.2 (Jazzy)"]
        Mavros["ros-jazzy-mavros (namespace:=mavros)<br/>+ GeographicLib egm96-5"]
    end

    subgraph LOC["Localization & Fusion (ROS 2 Jazzy + CycloneDDS)"]
        PLIO["point_lio (Point-LIO ROS 2)<br/>CustomMsg + blind=0.5 m"]
        Bridge["vision_pose_bridge<br/>QoS match / NaN guard / SE(3) yaw align"]
    end

    Lidar -->|"Static NIC 192.168.1.50<br/>never-default=yes"| LSDK
    LSDK -->|"/livox/lidar (CustomMsg, 20 Hz)<br/>/livox/imu (~200 Hz)"| PLIO
    PLIO -->|"/aft_mapped_to_init<br/>(Odometry, 20 Hz)"| Bridge
    Bridge -->|"/mavros/vision_pose/pose<br/>(PoseStamped, RELIABLE, 20 Hz)"| Mavros
    Mavros <-->|"MAVLink v2 / EKF2 Vision Fusion"| FC
    Cam -->|"libusb (no kernel DKMS)"| RSDK
    RSDK -->|"/camera/color/image_raw<br/>/camera/aligned_depth_to_color/image_raw"| App["Downstream Autonomy / Perception"]
```

---

## Verified Hardware & Software Baseline

| Layer | Tested Hardware / Software |
| --- | --- |
| **Onboard Computer** | Intel NUC 12 (Core i7-1260P, 12C/16T, x86_64) |
| **OS & Kernel** | Ubuntu 24.04.5 LTS (Noble Numbat), Linux `7.0.0-56-generic` HWE, GCC 13.3, Python 3.12 |
| **ROS 2 & DDS** | ROS 2 Jazzy Jalisco + Eclipse CycloneDDS (`rmw_cyclonedds_cpp`) |
| **Flight Controller** | Pixhawk 6C (Auterion PX4 FMU v6C.x, USB `3185:0038`), PX4 `v1.13.3`, `ros-jazzy-mavros` |
| **LiDAR & Odometry** | Livox Mid-360 (`Livox-SDK2 v1.3.1` + `livox_ros_driver2 1.2.6` + `dfloreaa/point_lio_ros2`) |
| **Depth Camera** | Intel RealSense D435i (`librealsense v2.59.2` RSUSB + `realsense-ros 4.59.2`) |

---

## Repository Structure

```text
uav-bringup-ros2/
├── README.md                                  # English overview (this file)
├── README_zh.md                               # Chinese overview
├── AGENTS.md                                  # Deterministic setup runbook for AI Agents
├── LICENSE                                    # MIT License (for original repo files)
├── THIRD_PARTY_NOTICES.md                     # Upstream repository links & licenses
├── repos/
│   ├── sdk.repos                              # Pinned C++ SDKs & offline build sub-deps
│   └── ros2_ws.repos                          # Pinned external ROS 2 packages
├── patches/
│   ├── livox_sdk2_gcc13.patch                 # Missing <cstdint> headers for GCC 13/14
│   ├── livox_driver2_jazzy.patch              # Default ROS_EDITION=ROS2, DISTRO_ROS=jazzy, C++17
│   ├── point_lio_ros2_jazzy_mid360.patch      # Enable Livox CustomMsg, C++17, drop PythonLibs, fix blind filter
│   └── librealsense_offline_yaml_cpp.patch    # Support pre-staged yaml-cpp without GitHub access
├── config/
│   ├── mid360/MID360_config.json              # NUC static IP (192.168.1.50) & LiDAR IP template
│   ├── point_lio/mid360_uav.yaml              # Mid-360 indoor UAV Point-LIO config
│   ├── realsense/d435i.yaml                   # Flat YAML config for rs_launch.py (640x480@30, align_depth)
│   └── udev/
│       ├── 99-realsense-libusb.rules          # RealSense RSUSB permissions + disable USB autosuspend
│       ├── 99-px4-fcu.rules                   # /dev/px4_fcu symlink (3185:0038, 26ac, 3162)
│       └── blacklist-uvcvideo-for-rsusb.conf  # Prevents kernel uvcvideo vs libusb race
├── src/
│   ├── vision_pose_bridge/                    # Point-LIO -> /mavros/vision_pose/pose node + pytest tests
│   ├── superuav_bringup/                      # Modular & unified ROS 2 launch files
│   └── external/                              # (.gitignore) fetched ROS 2 packages
├── third_party/                               # (.gitignore) fetched C++ SDKs (with COLCON_IGNORE)
└── scripts/
    ├── 01_system_ros2_mavros.sh               # Stage 1: OS prep, NIC static IP, ROS 2, MAVROS, udev
    ├── 02_fetch_and_patch.sh                  # Stage 2: Fetch pinned upstream repos & apply patches
    ├── 03_build_all.sh                        # Stage 3: Build SDKs & colcon workspace
    ├── 04_verify_offline.sh                   # Stage 4: Zero-hardware 18-point verification & loopback test
    └── 05_verify_hardware.sh                  # Stage 5: Bench hardware & EKF2 topic verification
```

---

## Quick Start (Fresh Ubuntu 24.04 NUC)

```bash
git clone https://github.com/Ma-Phil/uav-bringup-ros2.git
cd uav-bringup-ros2

# Stage 1: System prep, ROS 2 Jazzy, CycloneDDS, MAVROS, GeographicLib & udev rules
# (In mainland China, prepend ROS_APT_MIRROR=tuna for faster APT downloads)
bash scripts/01_system_ros2_mavros.sh

# Log out and back in (or reboot) so dialout/video/render groups take effect

# Stage 2: Fetch pinned upstream sources and apply patches
# (If GitHub is blocked on the NUC, pre-stage third_party/ & src/external/ and pass --skip-fetch)
bash scripts/02_fetch_and_patch.sh

# Stage 3: Build Livox-SDK2, librealsense (RSUSB), and the ROS 2 workspace
bash scripts/03_build_all.sh

# Stage 4: Zero-hardware full-stack verification (libs, RSUSB symbols, unit tests, MAVROS+bridge loopback)
bash scripts/04_verify_offline.sh
```

> **Note on `uvcvideo` blacklist**: Stage 1 installs `/etc/modprobe.d/blacklist-uvcvideo-for-rsusb.conf` so `RSUSB` exclusively owns RealSense without kernel `uvcvideo` interference. If the host also uses a standard UVC webcam, set `SKIP_UVCVIDEO_BLACKLIST=1` before running Stage 1.

---

## Running on Hardware (Bench Check — PROPS OFF!)

### 1. Configure Your Mid-360 IP
Locate the 15-digit broadcast code under the QR code on the Mid-360. Its default static IP is `192.168.1.1xx` where `xx` is the last two digits of the serial number. Edit `config/mid360/MID360_config.json`:
```json
"lidar_configs": [{ "ip": "192.168.1.1xx", ... }]
```
*(If you changed the NUC Ethernet static IP from `192.168.1.50`, update the four IP entries under `host_net_info` in the same file.)*

### 2. Launch the Stack

```bash
# Option A: Unified launch (MAVROS + Mid-360 @ 20 Hz + Point-LIO + vision_pose_bridge)
ros2 launch superuav_bringup bringup.launch.py

# Include RealSense D435i (color + aligned depth)
ros2 launch superuav_bringup bringup.launch.py enable_realsense:=true

# Optional: apply LiDAR mounting yaw relative to aircraft nose (deg, CCW around +Z)
ros2 launch superuav_bringup bringup.launch.py bridge_yaw_offset_deg:=90.0

# Option B: Individual modules (recommended for first-time bench debugging)
ros2 launch superuav_bringup mavros.launch.py fcu_url:=/dev/ttyACM0:921600
ros2 launch superuav_bringup mid360.launch.py
ros2 launch superuav_bringup point_lio.launch.py
ros2 run vision_pose_bridge vision_pose_bridge_node --ros-args -p yaw_offset_deg:=0.0
ros2 launch superuav_bringup realsense.launch.py
```

### 3. Run Hardware Verification & EKF2 Check
With propellers **removed**, run:
```bash
bash scripts/05_verify_hardware.sh
```

---

## Verified ROS 2 Topics & QoS Contract

Empirically measured on ROS 2 Jazzy (`ros-jazzy-mavros` + CycloneDDS). Downstream ROS 2 subscribers **must** match these QoS profiles to avoid silent zero-message drops:

| Topic | Type | Rate | Reliability | Durability | Notes |
| --- | --- | --- | --- | --- | --- |
| `/livox/lidar` | `livox_ros_driver2/msg/CustomMsg` | `20.0 Hz` | `RELIABLE` | `VOLATILE` | `xfer_format=1` (`~10k pts/scan`) |
| `/livox/imu` | `sensor_msgs/msg/Imu` | `~200 Hz` | `RELIABLE` | `VOLATILE` | Accel unit is `g` (`acc_norm: 1.0`) |
| `/aft_mapped_to_init` | `nav_msgs/msg/Odometry` | `20.0 Hz` | `RELIABLE` | `VOLATILE` | Point-LIO odometry |
| `/mavros/vision_pose/pose` | `geometry_msgs/msg/PoseStamped` | `20.0 Hz` | **`RELIABLE`** | **`VOLATILE`** | Publisher MUST be `RELIABLE` |
| `/mavros/local_position/odom` | `nav_msgs/msg/Odometry` | `30.0 Hz` | **`BEST_EFFORT`** | `VOLATILE` | Downstream MUST use `BEST_EFFORT` / `SensorDataQoS` |
| `/mavros/state` | `mavros_msgs/msg/State` | `~3 Hz` | `RELIABLE` | **`TRANSIENT_LOCAL`** | Latched FCU connection/mode state |
| `/mavros/setpoint_raw/local` | `mavros_msgs/msg/PositionTarget` | `30+ Hz` | **`BEST_EFFORT`** | `VOLATILE` | Offboard setpoint input |
| `/camera/color/image_raw` | `sensor_msgs/msg/Image` | `30.0 Hz` | `RELIABLE` | `VOLATILE` | Clean `/camera/...` namespace |
| `/camera/aligned_depth_to_color/image_raw` | `sensor_msgs/msg/Image` | `30.0 Hz` | `RELIABLE` | `VOLATILE` | Requires USB 3.0 (`5000M`) for full 30 Hz |

> **Why 20 Hz via `publish_freq:=20.0` instead of `publish_odometry_without_downsample: true`?**
> In `point_lio_ros2`, enabling `publish_odometry_without_downsample: true` emits hundreds of messages in a 2–5 ms CPU burst at the end of each 100 ms scan rather than evenly spaced updates. Increasing `livox_ros_driver2`'s `publish_freq` to `20.0 Hz` halves LiDAR scan buffering latency (100 ms → 50 ms) and yields smooth, evenly spaced **20.0 Hz** Point-LIO + `/mavros/vision_pose/pose` updates (`2.5 mm` 4 s static EKF2 drift, ~40% of 1 CPU core).

---

## PX4 `v1.13.3` External Vision EKF2 Parameter Reference

Configure the following parameters in QGroundControl before bench EKF2 validation (see [SuperUAV-tutorial EKF Gate](https://ma-phil.github.io/SuperUAV-tutorial/flight-debug/ekf-gate.html) for detailed tuning workflow):

| Parameter | Reference Value | Purpose / Airframe Note |
| --- | --- | --- |
| `EKF2_AID_MASK` | `24` | Enable external vision position (bit 3) + external vision yaw (bit 4) |
| `EKF2_HGT_MODE` | `3` (Vision) | Use external vision Z as primary altitude reference |
| `EKF2_EV_DELAY` | `5.0 ms` | Initial external vision timestamp delay estimate |
| `EKF2_EVP_NOISE` | `0.01 m` | External vision position observation noise |
| `EKF2_EVA_NOISE` | `2.86 deg` | External vision orientation observation noise |
| `EKF2_EVP_GATE` | `5.0`–`15.0 SD` | Position innovation gate (start looser only during initial bench diagnosis, tighten after verifying frame/lever-arm) |
| `EKF2_HDG_GATE` | `2.6`–`6.0 SD` | Heading innovation gate |
| `EKF2_EV_POS_X/Y/Z` | *Airframe-specific* | LiDAR-to-FCU lever-arm offset in FRD body frame (e.g. `Z = -0.080 m` on SuperUAV reference frame) |
| `SENS_BOARD_ROT` | *Airframe-specific* | Flight controller mounting orientation (verify on your frame; do **not** assume inverted mount) |

> **LiDAR Mounting Note**: If the Mid-360 is mounted inverted or tilted (non-upright), update `extrinsic_R` and `gravity` in `config/point_lio/mid360_uav.yaml` in addition to `bridge_yaw_offset_deg`.

---

## Key Ubuntu 24.04 + ROS 2 Jazzy Pitfalls Solved in This Repo

1. **Linux HWE Kernels (`6.14` / `7.0+`) Break RealSense DKMS**: Official `ros-jazzy-librealsense2` APT binaries are compiled with `v4l_backend`, not `RSUSB`. This stack removes the APT binary and compiles `librealsense v2.59.2` with `-DFORCE_RSUSB_BACKEND=ON` (verified `0` `v4l_backend` symbols via `nm -DC`).
2. **`uvcvideo` vs `RSUSB` Race & USB Controller Wiring**: On Intel NUC 12, letting kernel `uvcvideo` re-bind on node exit can race with `libusb` and hang the Thunderbolt 4 xHCI controller (`00:0d.0`). Blacklisting `uvcvideo`, disabling USB autosuspend, setting `initial_reset: true`, and plugging D435i into a **USB 3.0 Type-A (`5000M`)** port resolves both controller hangs and USB 2.0 (`480M`) `USB CAM overflow`.
3. **MAVROS Empty Namespace in ROS 2 Jazzy**: Upstream `mavros/launch/px4.launch` defaults `namespace` to `""`, exposing `/vision_pose/pose` instead of `/mavros/vision_pose/pose`. `mavros.launch.py` explicitly sets `namespace:=mavros`.
4. **Upstream `dfloreaa/point_lio_ros2` Mid-360 Gaps**: Upstream commented out `livox_ros_driver2::msg::CustomMsg` support, used C++14 + deprecated `PythonLibs`, and contained an `&&`/`||` precedence bug breaking `blind: 0.5`. All four are fixed in `patches/point_lio_ros2_jazzy_mid360.patch`.
5. **Do Not Run `livox_ros_driver2/build.sh` in a Shared Workspace**: Its script executes `rm -rf ../../build ../../install`, wiping sibling packages. Use `patches/livox_driver2_jazzy.patch` + `colcon build --base-paths src` instead.
6. **Multi-NIC Routing & DDS Multicast**: Never set a default gateway on the Mid-360 Ethernet profile (`ipv4.never-default yes`) so Wi-Fi stays reachable, and keep `ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` unless temporarily viewing RViz2 over subnet (`export ROS_AUTOMATIC_DISCOVERY_RANGE=SUBNET`).

---

## Upstream Acknowledgements & Licenses

This project integrates and builds upon the following open-source projects (see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) for full details and exact commit pins):

- [ROS 2 Jazzy Jalisco](https://github.com/ros2/ros2) (Apache-2.0) & [Eclipse Cyclone DDS](https://github.com/eclipse-cyclonedds/cyclonedds) (EPL-2.0 / EDL-1.0)
- [MAVROS](https://github.com/mavlink/mavros) (GPL-3.0 / LGPL-3.0 / BSD-3-Clause)
- [Livox-SDK2](https://github.com/Livox-SDK/Livox-SDK2) & [livox_ros_driver2](https://github.com/Livox-SDK/livox_ros_driver2) (MIT)
- [Point-LIO](https://github.com/hku-mars/Point-LIO) & [dfloreaa/point_lio_ros2](https://github.com/dfloreaa/point_lio_ros2) (GPL-2.0)
- [IntelRealSense/librealsense](https://github.com/IntelRealSense/librealsense) & [IntelRealSense/realsense-ros](https://github.com/IntelRealSense/realsense-ros) (Apache-2.0)
- [ebiggers/libdeflate](https://github.com/ebiggers/libdeflate) (MIT), [eProsima/Fast-CDR](https://github.com/eProsima/Fast-CDR) (Apache-2.0), [jbeder/yaml-cpp](https://github.com/jbeder/yaml-cpp) (MIT)

Original scripts, launch files, `vision_pose_bridge`, and documentation in this repository are released under the [MIT License](LICENSE).
