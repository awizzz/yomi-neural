from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from .profiles import get_profile

REQUIRED_TOP_LEVEL = {"ai", "debug", "multiplayer"}


def load_config(path: str | Path) -> dict[str, Any]:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    missing = REQUIRED_TOP_LEVEL - data.keys()
    if missing:
        raise ValueError(f"missing config sections: {sorted(missing)}")
    get_profile(str(data["ai"].get("difficulty", "strong")))
    multiplayer = data["multiplayer"]
    if multiplayer.get("network_control_enabled") is not False:
        raise ValueError("network_control_enabled must remain false in the 0.0.x safety profile")
    if multiplayer.get("experimental_private_matches_only") is not True:
        raise ValueError("experimental_private_matches_only must remain true")
    return data
