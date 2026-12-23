# Third-Party Notices and Licenses

This repository contains original integration scripts, configuration templates, patch files, and ROS 2 packages (`vision_pose_bridge`, `superuav_bringup`) licensed under the [MIT License](LICENSE).

Third-party upstream repositories are **not** vendored in this Git tree; they are fetched at setup time from their official upstream repositories using `repos/sdk.repos`, `repos/ros2_ws.repos`, or APT packages, and remain subject to their respective original licenses:

| Project | Upstream Repository | Pinned Version / Commit | License | Role |
| --- | --- | --- | --- | --- |
| **ROS 2 Jazzy Jalisco** | https://github.com/ros2/ros2 | APT (`ros-jazzy-desktop`) | Apache-2.0 | Robotics middleware |
| **Eclipse Cyclone DDS** | https://github.com/eclipse-cyclonedds/cyclonedds | APT (`ros-jazzy-rmw-cyclonedds-cpp`) | EPL-2.0 / EDL-1.0 | ROS 2 DDS transport |
| **MAVROS** | https://github.com/mavlink/mavros | APT (`ros-jazzy-mavros`) | GPL-3.0 / LGPL-3.0 / BSD-3-Clause | MAVLink-to-ROS 2 bridge for PX4 |
| **Livox-SDK2** | https://github.com/Livox-SDK/Livox-SDK2 | `v1.3.1` (`f5d9375f84efe2b15bc0a052d3e18482ed13adf4`) | MIT | Low-level Livox Mid-360 SDK |
| **livox_ros_driver2** | https://github.com/Livox-SDK/livox_ros_driver2 | `1.2.6` (`13eb05e4e6dd7a765b934d0c5fd6236676a57b49`) | MIT | ROS 2 driver for Livox Mid-360 |
| **Point-LIO (ROS 2 port)** | https://github.com/dfloreaa/point_lio_ros2 (derived from https://github.com/hku-mars/Point-LIO) | `a8e2d0d5090af97ead8dd4fac3d37cf3dbb33ff7` | GPL-2.0 | LiDAR-Inertial Odometry |
| **Intel RealSense SDK 2.0 (`librealsense`)** | https://github.com/IntelRealSense/librealsense | `v2.59.2` (`e535e2445cfd00c31f67761ec13e0f99cb31c2dc`) | Apache-2.0 | Cross-platform depth camera SDK (`RSUSB` backend) |
| **realsense-ros** | https://github.com/IntelRealSense/realsense-ros | `4.59.2` (`960306819f45006ca3f903aa046bed32c509679a`) | Apache-2.0 | ROS 2 wrapper for Intel RealSense |
| **libdeflate** | https://github.com/ebiggers/libdeflate | `v1.25` (`c8c56a20f8f621e6a966b716b31f1dedab6a41e3`) | MIT | Compression sub-dependency of `librealsense` |
| **eProsima Fast-CDR** | https://github.com/eProsima/Fast-CDR | `v1.0.25` (`d6069f345be2e5b34534815a82c3ecfaecb37406`) | Apache-2.0 | Serialization sub-dependency of `librealsense` |
| **yaml-cpp** | https://github.com/jbeder/yaml-cpp | `yaml-cpp-0.7.0` (`0579ae3d976091d7d664aa9d2527e0d0cff25763`) | MIT | YAML header sub-dependency of `librealsense` |

## Bundled Third-Party File Notice

- `config/udev/99-realsense-libusb.rules` is derived from `IntelRealSense/librealsense` (`v2.59.2`, `config/99-realsense-libusb.rules`), licensed under the **Apache License 2.0**, with an appended `udev` rule disabling USB autosuspend for Intel (`8086`) RealSense devices under `RSUSB`.
