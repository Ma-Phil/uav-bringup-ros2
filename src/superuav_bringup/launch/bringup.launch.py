import os
from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription, TimerAction
from launch.conditions import IfCondition
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node
from launch_ros.parameter_descriptions import ParameterValue

from superuav_bringup.paths import default_config_path


def generate_launch_description():
    bringup_dir = os.path.join(get_package_share_directory("superuav_bringup"), "launch")

    enable_mavros = LaunchConfiguration("enable_mavros")
    enable_mid360 = LaunchConfiguration("enable_mid360")
    enable_point_lio = LaunchConfiguration("enable_point_lio")
    enable_bridge = LaunchConfiguration("enable_bridge")
    enable_realsense = LaunchConfiguration("enable_realsense")

    return LaunchDescription([
        DeclareLaunchArgument("fcu_url", default_value="/dev/ttyACM0:921600"),
        DeclareLaunchArgument("gcs_url", default_value=""),
        DeclareLaunchArgument("publish_freq", default_value="20.0"),
        DeclareLaunchArgument("user_config_path", default_value=default_config_path("mid360", "MID360_config.json")),
        DeclareLaunchArgument("point_lio_config", default_value=default_config_path("point_lio", "mid360_uav.yaml")),
        DeclareLaunchArgument("realsense_config", default_value=default_config_path("realsense", "d435i.yaml")),
        DeclareLaunchArgument("enable_mavros", default_value="true"),
        DeclareLaunchArgument("enable_mid360", default_value="true"),
        DeclareLaunchArgument("enable_point_lio", default_value="true"),
        DeclareLaunchArgument("enable_bridge", default_value="true"),
        DeclareLaunchArgument("enable_realsense", default_value="false"),
        DeclareLaunchArgument("bridge_max_rate_hz", default_value="50.0"),
        DeclareLaunchArgument("bridge_yaw_offset_deg", default_value="0.0"),
        DeclareLaunchArgument("bridge_world_yaw_offset_deg", default_value="0.0"),

        IncludeLaunchDescription(
            PythonLaunchDescriptionSource(os.path.join(bringup_dir, "mavros.launch.py")),
            launch_arguments={
                "fcu_url": LaunchConfiguration("fcu_url"),
                "gcs_url": LaunchConfiguration("gcs_url"),
            }.items(),
            condition=IfCondition(enable_mavros),
        ),
        TimerAction(
            period=2.0,
            actions=[
                IncludeLaunchDescription(
                    PythonLaunchDescriptionSource(os.path.join(bringup_dir, "mid360.launch.py")),
                    launch_arguments={
                        "publish_freq": LaunchConfiguration("publish_freq"),
                        "user_config_path": LaunchConfiguration("user_config_path"),
                    }.items(),
                    condition=IfCondition(enable_mid360),
                )
            ],
        ),
        TimerAction(
            period=4.0,
            actions=[
                IncludeLaunchDescription(
                    PythonLaunchDescriptionSource(os.path.join(bringup_dir, "point_lio.launch.py")),
                    launch_arguments={
                        "point_lio_config": LaunchConfiguration("point_lio_config"),
                    }.items(),
                    condition=IfCondition(enable_point_lio),
                )
            ],
        ),
        TimerAction(
            period=5.0,
            actions=[
                Node(
                    package="vision_pose_bridge",
                    executable="vision_pose_bridge_node",
                    name="vision_pose_bridge",
                    output="screen",
                    parameters=[
                        {"input_odom_topic": "/aft_mapped_to_init"},
                        {"output_pose_topic": "/mavros/vision_pose/pose"},
                        {"max_rate_hz": ParameterValue(LaunchConfiguration("bridge_max_rate_hz"), value_type=float)},
                        {"yaw_offset_deg": ParameterValue(LaunchConfiguration("bridge_yaw_offset_deg"), value_type=float)},
                        {"world_yaw_offset_deg": ParameterValue(LaunchConfiguration("bridge_world_yaw_offset_deg"), value_type=float)},
                        {"use_current_ros_time": True},
                    ],
                    condition=IfCondition(enable_bridge),
                )
            ],
        ),
        TimerAction(
            period=6.0,
            actions=[
                IncludeLaunchDescription(
                    PythonLaunchDescriptionSource(os.path.join(bringup_dir, "realsense.launch.py")),
                    launch_arguments={
                        "realsense_config": LaunchConfiguration("realsense_config"),
                    }.items(),
                    condition=IfCondition(enable_realsense),
                )
            ],
        ),
    ])
