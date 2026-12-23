import os
from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration

from superuav_bringup.paths import default_config_path


def generate_launch_description():
    rs_launch = os.path.join(
        get_package_share_directory("realsense2_camera"), "launch", "rs_launch.py"
    )
    default_cfg = default_config_path("realsense", "d435i.yaml")
    return LaunchDescription([
        DeclareLaunchArgument("realsense_config", default_value=default_cfg),
        # CRITICAL on ROS 2 realsense-ros 4.x: default camera_namespace="camera" + camera_name="camera"
        # creates double /camera/camera/... topics. Keep camera_namespace="" for /camera/...
        DeclareLaunchArgument("camera_namespace", default_value=""),
        DeclareLaunchArgument("camera_name", default_value="camera"),
        IncludeLaunchDescription(
            PythonLaunchDescriptionSource(rs_launch),
            launch_arguments={
                "camera_namespace": LaunchConfiguration("camera_namespace"),
                "camera_name": LaunchConfiguration("camera_name"),
                "config_file": LaunchConfiguration("realsense_config"),
            }.items(),
        ),
    ])
