#!/usr/bin/env python3
"""Bridge Point-LIO Odometry (/aft_mapped_to_init) -> MAVROS PoseStamped (/mavros/vision_pose/pose).

Empirically verified against ros-jazzy-mavros (Ubuntu 24.04 + ROS 2 Jazzy):
  - MAVROS /mavros/vision_pose/pose subscribes with RELIABLE + VOLATILE (depth 10).
  - Point-LIO publishes /aft_mapped_to_init with RELIABLE + VOLATILE.
"""

import math

import rclpy
from geometry_msgs.msg import PoseStamped
from nav_msgs.msg import Odometry
from rclpy.executors import ExternalShutdownException
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy

from vision_pose_bridge.transforms import quat_to_yaw_deg, transform_lidar_odom_to_body_enu


class VisionPoseBridgeNode(Node):
    def __init__(self) -> None:
        super().__init__("vision_pose_bridge")

        self.declare_parameter("input_odom_topic", "/aft_mapped_to_init")
        self.declare_parameter("output_pose_topic", "/mavros/vision_pose/pose")
        self.declare_parameter("output_frame_id", "map")
        self.declare_parameter("max_rate_hz", 50.0)
        self.declare_parameter("use_current_ros_time", True)
        # LiDAR mounting yaw relative to aircraft nose (+X CCW around +Z, similarity transform)
        self.declare_parameter("yaw_offset_deg", 0.0)
        # Optional global ENU world-frame yaw alignment (left-multiply only)
        self.declare_parameter("world_yaw_offset_deg", 0.0)
        self.declare_parameter("pos_offset_xyz", [0.0, 0.0, 0.0])

        self._input_topic = str(self.get_parameter("input_odom_topic").value)
        self._output_topic = str(self.get_parameter("output_pose_topic").value)
        self._output_frame = str(self.get_parameter("output_frame_id").value)
        self._max_rate_hz = float(self.get_parameter("max_rate_hz").value)
        self._use_now = bool(self.get_parameter("use_current_ros_time").value)
        self._mount_yaw_rad = math.radians(float(self.get_parameter("yaw_offset_deg").value))
        self._world_yaw_rad = math.radians(float(self.get_parameter("world_yaw_offset_deg").value))
        pos_off = self.get_parameter("pos_offset_xyz").value
        self._pos_offset = (float(pos_off[0]), float(pos_off[1]), float(pos_off[2]))

        self._min_period_ns = int(1e9 / self._max_rate_hz) if self._max_rate_hz > 0.0 else 0
        self._last_pub_ns = 0
        self._rx_count = 0
        self._tx_count = 0
        self._drop_bad_count = 0
        self._last_xyz_yaw = None

        # Must be RELIABLE + VOLATILE to match ros-jazzy-mavros vision_pose subscription!
        mavros_vision_qos = QoSProfile(
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.VOLATILE,
            history=HistoryPolicy.KEEP_LAST,
            depth=10,
        )

        self._pub = self.create_publisher(PoseStamped, self._output_topic, mavros_vision_qos)
        self._sub = self.create_subscription(Odometry, self._input_topic, self._odom_cb, mavros_vision_qos)
        self._timer = self.create_timer(5.0, self._health_cb)

        self.get_logger().info(
            f"vision_pose_bridge started: {self._input_topic} -> {self._output_topic} "
            f"(max_rate={self._max_rate_hz:.1f} Hz, use_now={self._use_now}, "
            f"mount_yaw={math.degrees(self._mount_yaw_rad):.1f} deg, "
            f"world_yaw={math.degrees(self._world_yaw_rad):.1f} deg)"
        )

    def _odom_cb(self, msg: Odometry) -> None:
        self._rx_count += 1
        now_ns = self.get_clock().now().nanoseconds
        if self._min_period_ns > 0 and (now_ns - self._last_pub_ns) < self._min_period_ns:
            return

        p = msg.pose.pose.position
        q = msg.pose.pose.orientation
        vals = (p.x, p.y, p.z, q.x, q.y, q.z, q.w)
        if not all(math.isfinite(v) for v in vals):
            self._drop_bad_count += 1
            return

        q_norm = math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
        if q_norm < 1e-6:
            self._drop_bad_count += 1
            return
        qn = (q.x / q_norm, q.y / q_norm, q.z / q_norm, q.w / q_norm)

        (px, py, pz), (qx, qy, qz, qw) = transform_lidar_odom_to_body_enu(
            (p.x, p.y, p.z),
            qn,
            mount_yaw_offset_rad=self._mount_yaw_rad,
            world_yaw_offset_rad=self._world_yaw_rad,
            pos_offset_xyz=self._pos_offset,
        )

        out = PoseStamped()
        out.header.stamp = self.get_clock().now().to_msg() if self._use_now else msg.header.stamp
        out.header.frame_id = self._output_frame
        out.pose.position.x = px
        out.pose.position.y = py
        out.pose.position.z = pz
        out.pose.orientation.x = qx
        out.pose.orientation.y = qy
        out.pose.orientation.z = qz
        out.pose.orientation.w = qw

        self._pub.publish(out)
        self._last_pub_ns = now_ns
        self._tx_count += 1
        self._last_xyz_yaw = (px, py, pz, quat_to_yaw_deg((qx, qy, qz, qw)))

    def _health_cb(self) -> None:
        rx, tx, bad = self._rx_count, self._tx_count, self._drop_bad_count
        self._rx_count = 0
        self._tx_count = 0
        self._drop_bad_count = 0
        if tx == 0:
            self.get_logger().warn(
                f"No valid odometry published in last 5s from {self._input_topic} (rx={rx}, bad={bad})"
            )
            return
        x, y, z, yaw = self._last_xyz_yaw
        self.get_logger().info(
            f"[5s] rx={rx/5.0:.1f}Hz tx={tx/5.0:.1f}Hz bad={bad} "
            f"pose=({x:+.3f}, {y:+.3f}, {z:+.3f})m yaw={yaw:+.1f}deg"
        )


def main(args=None) -> None:
    rclpy.init(args=args)
    node = VisionPoseBridgeNode()
    try:
        rclpy.spin(node)
    except (KeyboardInterrupt, ExternalShutdownException):
        pass
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
