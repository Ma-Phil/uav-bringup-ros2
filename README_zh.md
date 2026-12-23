# SuperUAV NUC — Ubuntu 24.04 + ROS 2 Jazzy 机载全栈配置仓库

[English](README.md) | **简体中文** | [AI Agent 自动化复现指南 (`AGENTS.md`)](AGENTS.md) | [第三方开源声明](THIRD_PARTY_NOTICES.md)

[![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04%20LTS-E95420?logo=ubuntu)](https://releases.ubuntu.com/24.04/)
[![ROS 2](https://img.shields.io/badge/ROS%202-Jazzy%20Jalisco-22314E?logo=ros)](https://docs.ros.org/en/jazzy/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

面向 **Ubuntu 24.04 LTS + ROS 2 Jazzy Jalisco** 机载计算平台（Intel NUC）的开源四旋翼机载基础软件栈与一键配置仓库，完整打通 **Livox Mid-360 激光雷达**、**Point-LIO 激光惯性里程计**、**Pixhawk 6C（PX4 v1.13.3 + MAVROS）** 与 **Intel RealSense D435i（RSUSB 后端）**。

本仓库是 [Ma-Phil/SuperUAV-tutorial](https://ma-phil.github.io/SuperUAV-tutorial/)（原基于 Ubuntu 20.04 + ROS 1 Noetic）对应同款硬件栈的 **ROS 2 Jazzy 升级与工程化版本**。

> **如果你希望让 AI Agent 在一台全新 Ubuntu 24.04 NUC 上从零自动完成部署与验收**，请直接将 [`AGENTS.md`](AGENTS.md) 交给 Agent 执行。

---

## 核心设计特点

- **轻量、可审计的仓库组织**：不将体积庞大的第三方仓库直接拷入 Git，而是通过 `repos/*.repos`（`vcstool`）严格锁定上游 tag/commit，所有对上游代码的修改均以清晰可读的统一补丁形式存放在 `patches/` 下，便于审计与复现。
- **彻底免疫高内核的 RealSense D435i（`RSUSB` 后端）**：从源码编译 `librealsense v2.59.2` 并强制开启 `-DFORCE_RSUSB_BACKEND=ON`（纯用户态 `libusb` 通信），摆脱 Ubuntu 24.04 HWE 高内核（实测覆盖 Linux `7.0.0-56-generic`）的 DKMS 补丁限制，并配合 `uvcvideo` 黑名单与 `initial_reset: true` 消除内核与用户态驱动竞态。
- **零返工兼容 PX4 `v1.13.3`**：保留 `ros-jazzy-mavros` 路线（PX4 `v1.13.3` 尚未引入 `uXRCE-DDS`），通过 `namespace:=mavros` 完整保持 `/mavros/*` 话题约定，并内置自研 `vision_pose_bridge` 节点（严格匹配实测 QoS、NaN/Inf 防护与刚体相似变换偏航补偿）。
- **20 Hz 实时激光定位输出**：默认以 `publish_freq:=20.0 Hz` 驱动 Livox Mid-360（约 `10,000 点/帧`，缓冲延迟由 100 ms 减半至 50 ms）→ **20 Hz Point-LIO** → **20 Hz `/mavros/vision_pose/pose`** → **30 Hz PX4 EKF2 `/mavros/local_position/odom`**。
- **机载安全 DDS 隔离**：默认切换为 **CycloneDDS**（`rmw_cyclonedds_cpp`），配合独立 `ROS_DOMAIN_ID` 与 `ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST`，防止实验室多机串话题及雷达网口 UDP 组播干扰。

---

## 系统架构与数据链路

```mermaid
flowchart LR
    subgraph HW["机载硬件层"]
        Lidar["Livox Mid-360<br/>以太网 192.168.1.1xx"]
        Cam["Intel RealSense D435i<br/>USB 3.0 (5000M)"]
        FC["Pixhawk 6C (PX4 v1.13.3)<br/>USB /dev/ttyACM0 @ 921600"]
    end

    subgraph DRV["驱动与底层 SDK（Ubuntu 24.04）"]
        LSDK["Livox-SDK2 v1.3.1<br/>+ livox_ros_driver2 1.2.6 (Jazzy)"]
        RSDK["librealsense v2.59.2 (RSUSB)<br/>+ realsense-ros 4.59.2 (Jazzy)"]
        Mavros["ros-jazzy-mavros (namespace:=mavros)<br/>+ GeographicLib egm96-5"]
    end

    subgraph LOC["定位与飞控融合（ROS 2 Jazzy + CycloneDDS）"]
        PLIO["point_lio (Point-LIO ROS 2)<br/>CustomMsg + blind=0.5 m"]
        Bridge["vision_pose_bridge<br/>QoS 匹配 / NaN 防护 / SE(3) 偏航对齐"]
    end

    Lidar -->|"静态网口 192.168.1.50<br/>never-default=yes"| LSDK
    LSDK -->|"/livox/lidar (CustomMsg, 20 Hz)<br/>/livox/imu (~200 Hz)"| PLIO
    PLIO -->|"/aft_mapped_to_init<br/>(Odometry, 20 Hz)"| Bridge
    Bridge -->|"/mavros/vision_pose/pose<br/>(PoseStamped, RELIABLE, 20 Hz)"| Mavros
    Mavros <-->|"MAVLink v2 / EKF2 视觉融合"| FC
    Cam -->|"libusb 用户态直通（免内核补丁）"| RSDK
    RSDK -->|"/camera/color/image_raw<br/>/camera/aligned_depth_to_color/image_raw"| App["上层自主规划 / 感知节点"]
```

---

## 实测验证的硬件与软件基线

| 层级 | 实测基线 |
| --- | --- |
| **机载计算单元** | Intel NUC 12（Core i7-1260P，12 核 16 线程，x86_64） |
| **操作系统与内核** | Ubuntu 24.04.5 LTS（Noble Numbat），Linux `7.0.0-56-generic` HWE，GCC 13.3，Python 3.12 |
| **ROS 2 与中间件** | ROS 2 Jazzy Jalisco + Eclipse CycloneDDS（`rmw_cyclonedds_cpp`） |
| **飞控与桥接** | Pixhawk 6C（Auterion PX4 FMU v6C.x，USB `3185:0038`），PX4 `v1.13.3`，`ros-jazzy-mavros` |
| **激光雷达与定位** | Livox Mid-360（`Livox-SDK2 v1.3.1` + `livox_ros_driver2 1.2.6` + `dfloreaa/point_lio_ros2`） |
| **深度相机** | Intel RealSense D435i（`librealsense v2.59.2` RSUSB + `realsense-ros 4.59.2`） |

---

## 目录结构

```text
uav-bringup-ros2/
├── README.md                                  # 英文说明（主入口）
├── README_zh.md                               # 中文说明（本文件）
├── AGENTS.md                                  # 面向 AI Agent 的确定性新机部署手册
├── LICENSE                                    # MIT 许可证（本仓原创代码与脚本）
├── THIRD_PARTY_NOTICES.md                     # 上游依赖仓库与原开源协议清单
├── repos/
│   ├── sdk.repos                              # 锁定非 ROS C++ SDK 及离线子依赖版本
│   └── ros2_ws.repos                          # 锁定外部 ROS 2 包精确版本/Commit
├── patches/
│   ├── livox_sdk2_gcc13.patch                 # 补齐 GCC 13/14 缺失的 <cstdint>
│   ├── livox_driver2_jazzy.patch              # 默认 ROS_EDITION=ROS2、DISTRO_ROS=jazzy、C++17
│   ├── point_lio_ros2_jazzy_mid360.patch      # 启用 Livox CustomMsg、C++17、去 PythonLibs、修 blind 盲区优先级
│   └── librealsense_offline_yaml_cpp.patch    # 允许 librealsense 离线读取预置 yaml-cpp
├── config/
│   ├── mid360/MID360_config.json              # NUC 静态 IP（192.168.1.50）与雷达 IP 模板
│   ├── point_lio/mid360_uav.yaml              # Mid-360 室内无人机 Point-LIO 参数
│   ├── realsense/d435i.yaml                   # rs_launch.py 扁平 YAML（640x480@30, align_depth）
│   └── udev/
│       ├── 99-realsense-libusb.rules          # RealSense RSUSB 权限 + 关闭 USB 自动休眠
│       ├── 99-px4-fcu.rules                   # /dev/px4_fcu 固定别名（3185:0038 / 26ac / 3162）
│       └── blacklist-uvcvideo-for-rsusb.conf  # 阻止内核 uvcvideo 与 RSUSB 互抢接口
├── src/
│   ├── vision_pose_bridge/                    # Point-LIO -> /mavros/vision_pose/pose 桥接包与单元测试
│   ├── superuav_bringup/                      # 模块化与一键整合 ROS 2 launch 包
│   └── external/                              # (.gitignore) 外部 ROS 2 源码拉取目录
├── third_party/                               # (.gitignore) 外部 C++ SDK 拉取目录（含 COLCON_IGNORE）
└── scripts/
    ├── 01_system_ros2_mavros.sh               # 阶段 1：系统基建、有线静态 IP、ROS 2、MAVROS、udev
    ├── 02_fetch_and_patch.sh                  # 阶段 2：按锁版本拉取源码并幂等打补丁
    ├── 03_build_all.sh                        # 阶段 3：编译 SDK 与全 ROS 2 工作空间
    ├── 04_verify_offline.sh                   # 阶段 4：无硬件 18 项离线验收与环回测试
    └── 05_verify_hardware.sh                  # 阶段 5：接硬件后的台架与 EKF2 体检
```

---

## 快速开始（全新 Ubuntu 24.04 NUC）

```bash
git clone https://github.com/Ma-Phil/uav-bringup-ros2.git
cd uav-bringup-ros2

# 阶段 1：系统基建、ROS 2 Jazzy、CycloneDDS、MAVROS、GeographicLib 与 udev 规则
# （中国大陆网络建议加 ROS_APT_MIRROR=tuna 使用清华镜像加速）
ROS_APT_MIRROR=tuna bash scripts/01_system_ros2_mavros.sh

# 注销重新登录（或重启），使 dialout / video / render 用户组生效

# 阶段 2：拉取锁版本上游源码并自动打补丁
# （若 NUC 无法直连 github.com，可配置代理或在联网机打包预置 third_party/ 与 src/external/ 后加 --skip-fetch）
bash scripts/02_fetch_and_patch.sh

# 阶段 3：依次编译 Livox-SDK2、librealsense (RSUSB) 与全部 ROS 2 包
bash scripts/03_build_all.sh

# 阶段 4：无硬件全栈离线验收（动态库、RSUSB 符号、单元测试、MAVROS+桥接实测环回）
bash scripts/04_verify_offline.sh
```

> **关于 `uvcvideo` 黑名单**：阶段 1 默认安装 `/etc/modprobe.d/blacklist-uvcvideo-for-rsusb.conf`，让 `RSUSB` 独占 RealSense 避免内核驱动互抢。如果该主机同时接有普通 UVC 摄像头，请在阶段 1 前加 `SKIP_UVCVIDEO_BLACKLIST=1`。

---

## 硬件联调与启动（务必先拆桨！）

### 1. 修改 Mid-360 雷达 IP
查看 Mid-360 机身背面二维码下方 15 位广播码的**末两位 `xx`**（出厂默认静态 IP 为 `192.168.1.1xx`），修改 `config/mid360/MID360_config.json`：
```json
"lidar_configs": [{ "ip": "192.168.1.1xx", ... }]
```
*（若阶段 1 修改了 NUC 有线静态 IP，请同步修改同文件中 `host_net_info` 下的 4 处 IP。）*

### 2. 启动方式

```bash
# 方式 A：一键整合启动（MAVROS + Mid-360 20 Hz + Point-LIO + vision_pose_bridge）
ros2 launch superuav_bringup bringup.launch.py

# 同时启用 RealSense D435i（彩色 + 对齐深度）
ros2 launch superuav_bringup bringup.launch.py enable_realsense:=true

# 可选：若雷达相对机头存在安装偏航角（度，绕 +Z 逆时针为正）
ros2 launch superuav_bringup bringup.launch.py bridge_yaw_offset_deg:=90.0

# 方式 B：分终端逐模块启动（首次接硬件排查推荐）
ros2 launch superuav_bringup mavros.launch.py fcu_url:=/dev/ttyACM0:921600
ros2 launch superuav_bringup mid360.launch.py
ros2 launch superuav_bringup point_lio.launch.py
ros2 run vision_pose_bridge vision_pose_bridge_node --ros-args -p yaw_offset_deg:=0.0
ros2 launch superuav_bringup realsense.launch.py
```

### 3. 台架硬件与 EKF2 融合检查
在**拆除全部桨叶**的前提下执行：
```bash
bash scripts/05_verify_hardware.sh
```

---

## 实测 ROS 2 话题与 QoS 契约

以下配置均在 ROS 2 Jazzy（`ros-jazzy-mavros` + CycloneDDS）上实机测量确认。任何下游 ROS 2 订阅节点必须按此匹配 QoS，否则 ROS 2 会静默收不到消息：

| 话题 | 消息类型 | 默认频率 | Reliability | Durability | 说明 |
| --- | --- | --- | --- | --- | --- |
| `/livox/lidar` | `livox_ros_driver2/msg/CustomMsg` | `20.0 Hz` | `RELIABLE` | `VOLATILE` | `xfer_format=1`（约 `10,000 点/帧`） |
| `/livox/imu` | `sensor_msgs/msg/Imu` | `~200 Hz` | `RELIABLE` | `VOLATILE` | 加速度单位为 `g`（`acc_norm: 1.0`） |
| `/aft_mapped_to_init` | `nav_msgs/msg/Odometry` | `20.0 Hz` | `RELIABLE` | `VOLATILE` | Point-LIO 主里程计 |
| `/mavros/vision_pose/pose` | `geometry_msgs/msg/PoseStamped` | `20.0 Hz` | **`RELIABLE`** | **`VOLATILE`** | **发布端必须为 `RELIABLE`** |
| `/mavros/local_position/odom` | `nav_msgs/msg/Odometry` | `30.0 Hz` | **`BEST_EFFORT`** | `VOLATILE` | **下游订阅必须用 `BEST_EFFORT` / `SensorDataQoS`** |
| `/mavros/state` | `mavros_msgs/msg/State` | `~3 Hz` | `RELIABLE` | **`TRANSIENT_LOCAL`** | 飞控连接与飞行模式状态 |
| `/mavros/setpoint_raw/local` | `mavros_msgs/msg/PositionTarget` | `30+ Hz` | **`BEST_EFFORT`** | `VOLATILE` | 自主飞行控制输入 |
| `/camera/color/image_raw` | `sensor_msgs/msg/Image` | `30.0 Hz` | `RELIABLE` | `VOLATILE` | 干净 `/camera/...` 命名空间 |
| `/camera/aligned_depth_to_color/image_raw` | `sensor_msgs/msg/Image` | `30.0 Hz` | `RELIABLE` | `VOLATILE` | 满帧 30 Hz 需连接 USB 3.0（`5000M`） |

> **为何通过 `publish_freq:=20.0` 提升至 20 Hz，而不是开启 `publish_odometry_without_downsample: true`？**
> 在 `point_lio_ros2` 源码中，开启 `publish_odometry_without_downsample: true` 会在每 100 ms 点云扫描处理末尾的 2–5 ms 内集中突发数百条消息，并非均匀时间间隔输出；将 `livox_ros_driver2` 的 `publish_freq` 设为 `20.0 Hz` 后，既将雷达打包延迟减半（100 ms → 50 ms），又能稳定输出均匀 **20.0 Hz** 的 Point-LIO 里程计与 `/mavros/vision_pose/pose`（实测 4 s 静态 EKF2 漂移仅 `2.51 mm`，Point-LIO 仅占单核 ~40% CPU）。

---

## PX4 `v1.13.3` 外部视觉 EKF2 关键参数参考

联调前请在 QGroundControl 中确认以下 PX4 外部视觉融合参数（详细调参流程参见 [SuperUAV-tutorial EKF Gate 章节](https://ma-phil.github.io/SuperUAV-tutorial/flight-debug/ekf-gate.html)）：

| 参数 | 参考值 | 作用与机架差异说明 |
| --- | --- | --- |
| `EKF2_AID_MASK` | `24` | 开启外部视觉位置融合（bit 3）+ 外部视觉偏航融合（bit 4） |
| `EKF2_HGT_MODE` | `3`（Vision） | 使用外部视觉高度作为主高度源 |
| `EKF2_EV_DELAY` | `5.0 ms` | 外部视觉时间戳延迟初值 |
| `EKF2_EVP_NOISE` | `0.01 m` | 视觉位置观测噪声 |
| `EKF2_EVA_NOISE` | `2.86 deg` | 视觉姿态观测噪声 |
| `EKF2_EVP_GATE` | `5.0`–`15.0 SD` | 位置残差门限（仅初调排障时可临时放宽，核准坐标系与杆臂后应尽量收紧） |
| `EKF2_HDG_GATE` | `2.6`–`6.0 SD` | 偏航残差门限 |
| `EKF2_EV_POS_X/Y/Z` | *按实机测量* | 雷达相对飞控的 FRD 杆臂偏移（例如参考机架为 `Z = -0.080 m`） |
| `SENS_BOARD_ROT` | *按实机安装* | 飞控安装朝向（务必按实际机架设置，切勿照搬他人倒装值） |

> **雷达非正装提示**：若 Mid-360 为倒装或倾斜安装，除配置 `bridge_yaw_offset_deg` 外，还须同步调整 `config/point_lio/mid360_uav.yaml` 中的 `extrinsic_R` 与 `gravity` 方向。

---

## 本仓库已根治的核心 Ubuntu 24.04 + ROS 2 Jazzy 工程坑

1. **Linux HWE 高内核（`6.14` / `7.0+`）导致 RealSense DKMS 失败**：且官方 apt 包 `ros-jazzy-librealsense2` 实测使用 `v4l_backend` 而非 `RSUSB`。本方案卸载 apt 版并从源码以 `-DFORCE_RSUSB_BACKEND=ON` 编译 `librealsense v2.59.2`（`nm -DC` 确认 `v4l_backend` 为 0）。
2. **`uvcvideo` 与 `RSUSB` 竞态及 USB 口选型**：在 Intel NUC 12 上，节点退出瞬间内核 `uvcvideo` 抢先探测 D435i 可能与 `libusb` 互抢并挂死雷电 4 控制器（`00:0d.0: HC died`）。通过屏蔽 `uvcvideo`、关闭 USB 自动休眠、启用 `initial_reset: true` 并将 D435i 接在**主板原生 USB 3.0 Type-A 口（`5000M`）**，可同时根治挂死与 USB 2.0（`480M`）下的 `USB CAM overflow`。
3. **ROS 2 Jazzy MAVROS 默认无 `/mavros` 命名空间**：上游 `mavros/launch/px4.launch` 默认 `namespace=""`，`mavros.launch.py` 已强制传入 `namespace:=mavros`。
4. **上游 `dfloreaa/point_lio_ros2` 适配 Mid-360 的 4 处缺口**：上游注释掉了 `livox_ros_driver2::msg::CustomMsg` 回调、使用 C++14 与已废弃的 `PythonLibs`，且 `avia_handler` 中 `&&`/`||` 优先级错误导致 `blind: 0.5` 失效；均已通过 `patches/point_lio_ros2_jazzy_mid360.patch` 一次性修复。
5. **切勿在统一工作空间直接跑 `livox_ros_driver2/build.sh`**：该脚本会 `rm -rf ../../build ../../install` 清空整个工作空间；已通过 `patches/livox_driver2_jazzy.patch` 改为标准 `colcon build --base-paths src`。
6. **双网卡路由与 DDS 组播隔离**：雷达有线静态 IP 必须配 `ipv4.never-default yes`（不设网关以免抢断 Wi-Fi）；默认锁 `ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST`，仅在临时需要地面站看 RViz2 时于该终端设为 `SUBNET`。

---

## 上游致谢与开源协议

本项目基于并集成了以下优秀开源项目（完整版本锁与原始协议见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)）：

- [ROS 2 Jazzy Jalisco](https://github.com/ros2/ros2)（Apache-2.0）与 [Eclipse Cyclone DDS](https://github.com/eclipse-cyclonedds/cyclonedds)（EPL-2.0 / EDL-1.0）
- [MAVROS](https://github.com/mavlink/mavros)（GPL-3.0 / LGPL-3.0 / BSD-3-Clause）
- [Livox-SDK2](https://github.com/Livox-SDK/Livox-SDK2) 与 [livox_ros_driver2](https://github.com/Livox-SDK/livox_ros_driver2)（MIT）
- [Point-LIO](https://github.com/hku-mars/Point-LIO) 与 [dfloreaa/point_lio_ros2](https://github.com/dfloreaa/point_lio_ros2)（GPL-2.0）
- [IntelRealSense/librealsense](https://github.com/IntelRealSense/librealsense) 与 [IntelRealSense/realsense-ros](https://github.com/IntelRealSense/realsense-ros)（Apache-2.0）
- [ebiggers/libdeflate](https://github.com/ebiggers/libdeflate)（MIT）、[eProsima/Fast-CDR](https://github.com/eProsima/Fast-CDR)（Apache-2.0）、[jbeder/yaml-cpp](https://github.com/jbeder/yaml-cpp)（MIT）

本仓库原创的部署脚本、launch 文件、`vision_pose_bridge` 与文档基于 [MIT License](LICENSE) 开源。
