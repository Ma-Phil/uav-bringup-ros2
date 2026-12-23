# AGENTS.md — Autonomous Setup & Verification Runbook

This file is a deterministic execution runbook for an AI coding/ops agent provisioning a **brand-new Ubuntu 24.04 LTS (x86_64) onboard computer (NUC)** with the SuperUAV ROS 2 Jazzy stack (`MAVROS + Livox Mid-360 + Point-LIO + vision_pose_bridge + RealSense D435i RSUSB`).

For high-level architecture and human documentation, see [`README.md`](README.md) / [`README_zh.md`](README_zh.md).

---

## 0. Non-Negotiable Invariants & Safety Guardrails

1. **NEVER arm the flight controller, NEVER switch PX4 to OFFBOARD, and NEVER publish motor/setpoint commands to `/mavros/setpoint_raw/local`** during setup or bench verification.
2. **NEVER keep `ros-jazzy-librealsense2` (APT binary)** installed alongside the source build: APT builds `v4l_backend` (breaks or lacks metadata on Linux 6.14+/7.0+ HWE kernels) and collides with `/usr/local/lib/librealsense2.so` (`RSUSB`).
3. **NEVER run `src/external/livox_ros_driver2/build.sh`** inside this workspace: it runs `rm -rf ../../build ../../install` and wipes all other packages.
4. **NEVER remove `third_party/COLCON_IGNORE`**: `third_party/librealsense/package.xml` causes `colcon` to expect an in-workspace `librealsense2` build and breaks `realsense2_camera`.
5. **NEVER assign a default gateway on the Mid-360 Ethernet profile**: always keep `ipv4.never-default yes` so Wi-Fi/SSH internet connectivity is preserved.
6. **NEVER edit files inside `src/external/` or `third_party/` ad hoc**: keep all upstream modifications strictly inside `patches/*.patch` and all robot parameters inside `config/`.

---

## 1. Preflight Environment Probe (Run First)

Before modifying the machine, inspect OS, kernel, CPU/RAM, network interfaces, and GitHub reachability:

```bash
uname -a
. /etc/os-release && echo "$PRETTY_NAME ($VERSION_CODENAME)"
free -h && df -h ~
ip -br addr
systemctl is-active NetworkManager ModemManager 2>&1 || true
curl -fsI --max-time 5 https://github.com >/dev/null && echo "GITHUB=OK" || echo "GITHUB=BLOCKED"
curl -fsI --max-time 5 https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu/dists/noble/InRelease >/dev/null && echo "TUNA=OK" || echo "TUNA=NO"
```

Decision gates from preflight:
- Must be **Ubuntu 24.04 (`noble`), `x86_64`**. Stop and ask the user if OS/arch differs.
- If `GITHUB=BLOCKED`:
  - Set `ROS_APT_MIRROR=tuna` for Stage 1.
  - For Stage 2, either configure `https_proxy`/`http_proxy` OR fetch the repositories listed in `repos/sdk.repos` and `repos/ros2_ws.repos` on an internet-connected host and transfer them into `third_party/` and `src/external/`, then run `02_fetch_and_patch.sh --skip-fetch`.
  - **Exact directory name requirement when pre-staging**: `Fast-CDR` must land at `third_party/fastcdr` (lowercase), `libdeflate` at `third_party/libdeflate`, `yaml-cpp` at `third_party/yaml-cpp`, `Livox-SDK2` at `third_party/Livox-SDK2`, `librealsense` at `third_party/librealsense`.
- Identify which Ethernet interface connects to Mid-360 (onboard NIC such as `enp*`/`eno*`, or USB-to-Ethernet `enx*`). Pass it as argument `$1` to Stage 1 if multiple wired NICs exist.

---

## 2. Ordered Execution Stages

Run from the root of this repository (`REPO_DIR`):

### Stage 1 — System Prep, ROS 2 Jazzy, CycloneDDS, MAVROS & udev

```bash
# Add ROS_APT_MIRROR=tuna when in mainland China.
# Optional args: [WIRED_NIC] [NUC_LIDAR_IP_CIDR (default 192.168.1.50/24)] [ROS_DOMAIN_ID (default 17)]
bash scripts/01_system_ros2_mavros.sh
```

Verify Stage 1 succeeded before proceeding:
- `/opt/ros/jazzy/setup.bash` exists
- `/usr/share/GeographicLib/geoids/egm96-5.pgm` exists
- `/etc/udev/rules.d/99-realsense-libusb.rules` and `/etc/udev/rules.d/99-px4-fcu.rules` exist
- `ModemManager` is `masked` (or not installed)
- User is listed in `/etc/group` for `dialout`, `video`, `render`

> Remind the user to re-login or reboot before plugging in hardware so group memberships apply to interactive shells (not required to complete Stages 2–4).

### Stage 2 — Fetch Pinned Upstream Repos & Apply Patches

```bash
# Online (or with https_proxy exported):
bash scripts/02_fetch_and_patch.sh

# Offline (after pre-staging third_party/ and src/external/):
bash scripts/02_fetch_and_patch.sh --skip-fetch
```

Expected output: all 4 patches report `[applied]` or `[already applied]` with exit code `0` (uses GNU `patch`, so it works cleanly even when pre-staged directories omit `.git`).

### Stage 3 — Build SDKs (`Livox-SDK2`, `librealsense` RSUSB) & ROS 2 Workspace

```bash
# Optional: BUILD_REALSENSE_GUI=OFF on headless Ubuntu Server
bash scripts/03_build_all.sh
```

Note: `03_build_all.sh` automatically caps `JOBS` based on available RAM (`floor(RAM_GiB / 2)`) to avoid OOM on 8–16 GiB NUCs.

### Stage 4 — Mandatory Offline Full-Stack Verification

```bash
bash scripts/04_verify_offline.sh
```

**Done criterion for offline setup**: exit code `0` (`FAIL=0`), confirming all 18 checks including:
- `nm -DC /usr/local/lib/librealsense2.so.2.59.2 | grep -c v4l_backend` == `0` (proves `RSUSB` backend)
- `ldd install/realsense2_camera/lib/librealsense2_camera.so` resolves to `/usr/local/lib/librealsense2.so`
- `vision_pose_bridge` `pytest` unit tests pass (rigid-body mounting yaw conjugation verified)
- `point_lio` loads `config/point_lio/mid360_uav.yaml` with `lidar_type: 1`
- Live loopback test: `MAVROS (namespace:=mavros)` + `vision_pose_bridge` connected (`Pub=1, Sub=1`) on `/mavros/vision_pose/pose` (`RELIABLE + VOLATILE`) and delivers synthetic `Odometry` end-to-end.

### Stage 5 — Hardware Bench Verification (Only When Hardware Is Connected & PROPS ARE OFF)

1. Confirm the Mid-360 S/N last two digits (`xx`) and update `lidar_configs[0].ip` in `config/mid360/MID360_config.json` to `192.168.1.1xx`.
2. Check USB topology (`lsusb -t`):
   - RealSense D435i should negotiate **USB 3.0 (`5000M`)** on the native PCH USB 3.2 controller (avoid Thunderbolt Type-C `00:0d.0` and avoid USB 2.0 `480M` which causes `USB CAM overflow` at 30 Hz).
   - Pixhawk 6C should appear as `/dev/ttyACM0` and `/dev/px4_fcu` (if a different FCU VID/PID appears in `lsusb`, append it to `config/udev/99-px4-fcu.rules` and reload udev).
3. Launch the stack (never arm!) and run Stage 5 checks:
   ```bash
   ros2 launch superuav_bringup bringup.launch.py enable_realsense:=true
   # In a second terminal:
   bash scripts/05_verify_hardware.sh
   ```
4. Pass criteria (static bench, 4 s window):
   - `/mavros/state`: `connected: true`, `armed: false`
   - `/livox/lidar`: `~20.0 Hz`, `~10,000 pts/scan`; `/livox/imu`: `~190–200 Hz`, `|a| ≈ 1.0 g`
   - `/aft_mapped_to_init`: `~20.0 Hz`, static drift `< 1 cm`
   - `/mavros/vision_pose/pose`: `~20.0 Hz`, `0` NaN drops
   - `/mavros/local_position/odom` (subscribe with `--qos-profile sensor_data`): `~30.0 Hz`, static drift `< 1 cm`
   - If `enable_realsense:=true`: `/camera/color/image_raw` and `/camera/aligned_depth_to_color/image_raw` at `640x480` (no `/camera/camera/` prefix).

---

## 3. Troubleshooting Decision Tree

| Symptom | Root Cause | Exact Fix |
| --- | --- | --- |
| `MAVROS` crashes with `GeographicLib exception` | Missing `egm96-5` geoid data | `sudo -E bash /opt/ros/jazzy/lib/mavros/install_geographiclib_datasets.sh` |
| `/mavros/vision_pose/pose` not listed | `mavros px4.launch` started without `namespace:=mavros` | Always launch via `superuav_bringup/mavros.launch.py` or pass `namespace:=mavros` |
| `vision_pose` publishes but PX4 never fuses | QoS mismatch (`BEST_EFFORT` pub vs `RELIABLE` sub) or `EKF2_AID_MASK` not set | Verify `ros2 topic info -v /mavros/vision_pose/pose` shows `Pub: 1, Sub: 1` both `RELIABLE` |
| `Point-LIO` prints `Error LiDAR Type` | `point_lio_ros2_jazzy_mid360.patch` not applied | Re-run `bash scripts/02_fetch_and_patch.sh --skip-fetch && bash scripts/03_build_all.sh` |
| `RealSense` hangs on 2nd launch / `HC died` | `uvcvideo` racing with `RSUSB` or Thunderbolt `00:0d.0` port | Ensure `/etc/modprobe.d/blacklist-uvcvideo-for-rsusb.conf` is active, unload `uvcvideo`, move D435i to native USB 3.2 Type-A port |
| `RealSense` drops to ~8–14 Hz + `USB CAM overflow` | Negotiated USB 2.0 (`480M`) instead of USB 3.0 (`5000M`) | Replace with a USB 3.0 cable/port (`lsusb -t` must show `5000M`) and avoid sharing Bus with USB-Ethernet |
| `d435i.yaml` ignored (`Parameter 'camera' not supported`) | `rs_launch.py` expects flat YAML, not ROS 2 node-nested YAML | Keep `config/realsense/d435i.yaml` flat (top-level `key: value` pairs) |
| `ros2 topic list` shows nothing in SSH/cron script | Missing CycloneDDS / `ROS_DOMAIN_ID` env vars | Source `/opt/ros/jazzy/setup.bash` + `install/setup.bash` and export `RMW_IMPLEMENTATION=rmw_cyclonedds_cpp ROS_DOMAIN_ID=17 ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST` |
