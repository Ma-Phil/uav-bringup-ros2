"""Resolve repository config/ paths cleanly regardless of where the repo was cloned."""

import os
from pathlib import Path


def default_config_path(*parts: str) -> str:
    # 1. Explicit env override
    env_dir = os.environ.get("SUPERUAV_CONFIG_DIR")
    if env_dir:
        return str(Path(env_dir).expanduser().joinpath(*parts))

    # 2. Walk up from the real (symlink-resolved) package location to find <repo>/config/
    here = Path(__file__).resolve()
    for parent in here.parents:
        cand = parent / "config"
        if cand.is_dir() and cand.joinpath(*parts).exists():
            return str(cand.joinpath(*parts))

    # 3. Fallback to current working directory config/
    cwd_cand = Path.cwd() / "config"
    if cwd_cand.joinpath(*parts).exists():
        return str(cwd_cand.joinpath(*parts))

    return str(Path.home() / "uav-bringup-ros2" / "config" / Path(*parts))
