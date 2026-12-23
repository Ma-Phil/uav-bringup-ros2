import math
from vision_pose_bridge.transforms import quat_to_yaw_deg, transform_lidar_odom_to_body_enu


def _approx(a, b, tol=1e-6):
    return abs(a - b) < tol


def test_identity_startup_with_90deg_mount_yaw_stays_zero():
    """LiDAR mounted +90 deg CCW from nose: at rest (identity odom), aircraft yaw must remain 0 deg."""
    pos, quat = transform_lidar_odom_to_body_enu(
        (0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.0), mount_yaw_offset_rad=math.radians(90.0)
    )
    assert all(_approx(v, 0.0) for v in pos)
    assert _approx(quat_to_yaw_deg(quat), 0.0)


def test_mount_90deg_pitch_roll_axis_alignment():
    """If LiDAR +X points along aircraft +Y (mount_yaw=+90 deg), a +30 deg roll around LiDAR +X
    equals a +30 deg pitch around aircraft +Y (body frame preserved by conjugation!)."""
    ang = math.radians(30.0)
    q_lidar_roll_x = (math.sin(ang / 2.0), 0.0, 0.0, math.cos(ang / 2.0))
    pos, q_body = transform_lidar_odom_to_body_enu(
        (1.0, 0.0, 0.0), q_lidar_roll_x, mount_yaw_offset_rad=math.radians(90.0)
    )
    # LiDAR moving +1m along its +X means aircraft moved +1m along aircraft +Y
    assert _approx(pos[0], 0.0) and _approx(pos[1], 1.0) and _approx(pos[2], 0.0)
    # Rotation around LiDAR +X becomes rotation around aircraft +Y: (0, sin(ang/2), 0, cos(ang/2))
    assert _approx(q_body[0], 0.0)
    assert _approx(q_body[1], math.sin(ang / 2.0))
    assert _approx(q_body[2], 0.0)
    assert _approx(q_body[3], math.cos(ang / 2.0))


def test_world_yaw_offset_left_multiplies():
    pos, q = transform_lidar_odom_to_body_enu(
        (1.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.0), world_yaw_offset_rad=math.radians(90.0)
    )
    assert _approx(pos[0], 0.0) and _approx(pos[1], 1.0)
    assert _approx(quat_to_yaw_deg(q), 90.0)
