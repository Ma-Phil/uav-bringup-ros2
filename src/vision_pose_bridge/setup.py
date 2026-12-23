from setuptools import find_packages, setup

package_name = "vision_pose_bridge"

setup(
    name=package_name,
    version="0.2.0",
    packages=find_packages(exclude=["test"]),
    data_files=[
        ("share/ament_index/resource_index/packages", ["resource/" + package_name]),
        ("share/" + package_name, ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="SuperUAV Maintainers",
    maintainer_email="maintainers@superuav.org",
    description="Bridges Point-LIO Odometry to MAVROS /mavros/vision_pose/pose",
    license="MIT",
    entry_points={
        "console_scripts": [
            "vision_pose_bridge_node = vision_pose_bridge.bridge_node:main",
        ],
    },
)
