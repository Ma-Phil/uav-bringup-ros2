from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node

from superuav_bringup.paths import default_config_path


def generate_launch_description():
    default_cfg = default_config_path("point_lio", "mid360_uav.yaml")
    return LaunchDescription([
        DeclareLaunchArgument("point_lio_config", default_value=default_cfg),
        Node(
            package="point_lio",
            executable="pointlio_mapping",
            name="laserMapping",
            output="screen",
            parameters=[LaunchConfiguration("point_lio_config")],
        ),
    ])
