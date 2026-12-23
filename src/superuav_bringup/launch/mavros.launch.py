import os
from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription
from launch.launch_description_sources import AnyLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration


def generate_launch_description():
    mavros_launch = os.path.join(
        get_package_share_directory("mavros"), "launch", "px4.launch"
    )
    return LaunchDescription([
        DeclareLaunchArgument("fcu_url", default_value="/dev/ttyACM0:921600"),
        DeclareLaunchArgument("gcs_url", default_value=""),
        # CRITICAL on ROS 2 Jazzy: mavros px4.launch defaults namespace to "".
        # Setting namespace:=mavros restores /mavros/vision_pose/pose, /mavros/state, /mavros/local_position/odom.
        DeclareLaunchArgument("namespace", default_value="mavros"),
        IncludeLaunchDescription(
            AnyLaunchDescriptionSource(mavros_launch),
            launch_arguments={
                "fcu_url": LaunchConfiguration("fcu_url"),
                "gcs_url": LaunchConfiguration("gcs_url"),
                "namespace": LaunchConfiguration("namespace"),
            }.items(),
        ),
    ])
