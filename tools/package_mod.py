#!/usr/bin/env python3
from __future__ import annotations

import argparse
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MOD_ROOT = ROOT / "src" / "mod" / "YomiNeural"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "dist" / "YomiNeural.zip")
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(args.output, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(MOD_ROOT.rglob("*")):
            if path.is_file():
                archive.write(path, Path("YomiNeural") / path.relative_to(MOD_ROOT))
    print(args.output)


if __name__ == "__main__":
    main()
