"""Pure-Python rigid-body SE(3) yaw alignment helpers for vision_pose_bridge."""

import math
from typing import Tuple

Quat = Tuple[float, float, float, float]  # (x, y, z, w)
Vec3 = Tuple[float, float, float]


def quat_mul(q1: Quat, q2: Quat) -> Quat:
    x1, y1, z1, w1 = q1
    x2, y2, z2, w2 = q2
    return (
        w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
        w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
        w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2,
        w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2,
    )


def quat_conj(q: Quat) -> Quat:
    return (-q[0], -q[1], -q[2], q[3])


def quat_from_yaw(yaw_rad: float) -> Quat:
    half = 0.5 * yaw_rad
    return (0.0, 0.0, math.sin(half), math.cos(half))


def quat_to_yaw_deg(q: Quat) -> float:
    x, y, z, w = q
    siny_cosp = 2.0 * (w * z + x * y)
    cosy_cosp = 1.0 - 2.0 * (y * y + z * z)
    return math.degrees(math.atan2(siny_cosp, cosy_cosp))


def transform_lidar_odom_to_body_enu(
    pos_lidar: Vec3,
    quat_lidar: Quat,
    mount_yaw_offset_rad: float = 0.0,
    world_yaw_offset_rad: float = 0.0,
    pos_offset_xyz: Vec3 = (0.0, 0.0, 0.0),
) -> Tuple[Vec3, Quat]:
    """Transform LiDAR-frame odometry into aircraft ENU body pose.

    Args:
        pos_lidar: (x, y, z) position in LiDAR initial world frame.
        quat_lidar: Normalized (x, y, z, w) orientation R_{W_L, B_L}.
        mount_yaw_offset_rad: Yaw angle of the LiDAR +X axis relative to aircraft nose (+X)
            measured CCW around +Z (ENU). Applies rigid-body conjugation:
                p_body = R_z(psi) * p_lidar
                R_{W_B, B_B} = R_z(psi) * R_{W_L, B_L} * R_z(-psi)
            so that at startup (R_{W_L, B_L} = I) the aircraft starts at yaw=0,
            and aircraft roll/pitch axes remain aligned with the aircraft frame.
        world_yaw_offset_rad: Optional global ENU world-frame yaw alignment (pure left multiply).
        pos_offset_xyz: Optional translation offset added in output world frame.
    """
    total_pos_yaw = mount_yaw_offset_rad + world_yaw_offset_rad
    if abs(total_pos_yaw) > 1e-9:
        c = math.cos(total_pos_yaw)
        s = math.sin(total_pos_yaw)
        px = c * pos_lidar[0] - s * pos_lidar[1] + pos_offset_xyz[0]
        py = s * pos_lidar[0] + c * pos_lidar[1] + pos_offset_xyz[1]
        pz = pos_lidar[2] + pos_offset_xyz[2]
    else:
        px = pos_lidar[0] + pos_offset_xyz[0]
        py = pos_lidar[1] + pos_offset_xyz[1]
        pz = pos_lidar[2] + pos_offset_xyz[2]

    q_out = quat_lidar
    if abs(mount_yaw_offset_rad) > 1e-9:
        q_m = quat_from_yaw(mount_yaw_offset_rad)
        # Similarity transform R_z(psi) * R_{W_L, B_L} * R_z(-psi)
        q_out = quat_mul(quat_mul(q_m, q_out), quat_conj(q_m))
    if abs(world_yaw_offset_rad) > 1e-9:
        q_w = quat_from_yaw(world_yaw_offset_rad)
        q_out = quat_mul(q_w, q_out)

    return (px, py, pz), q_out
