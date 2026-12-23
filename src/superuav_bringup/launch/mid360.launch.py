from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node
from launch_ros.parameter_descriptions import ParameterValue

from superuav_bringup.paths import default_config_path


def generate_launch_description():
    default_cfg = default_config_path("mid360", "MID360_config.json")
    return LaunchDescription([
        DeclareLaunchArgument("user_config_path", default_value=default_cfg),
        # 20.0 Hz gives ~10k pts/scan, halves buffering latency (50 ms), and drives Point-LIO + vision_pose at 20 Hz.
        DeclareLaunchArgument("publish_freq", default_value="20.0"),
        # 1 = Livox CustomMsg (with per-point offset_time, required by Point-LIO)
        DeclareLaunchArgument("xfer_format", default_value="1"),
        Node(
            package="livox_ros_driver2",
            executable="livox_ros_driver2_node",
            name="livox_lidar_publisher",
            output="screen",
            parameters=[
                {"xfer_format": ParameterValue(LaunchConfiguration("xfer_format"), value_type=int)},
                {"multi_topic": 0},
                {"data_src": 0},
                {"publish_freq": ParameterValue(LaunchConfiguration("publish_freq"), value_type=float)},
                {"output_data_type": 0},
                {"frame_id": "livox_frame"},
                {"user_config_path": LaunchConfiguration("user_config_path")},
                {"cmdline_input_bd_code": "livox0000000001"},
            ],
        ),
    ])
