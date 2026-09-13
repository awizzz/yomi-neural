#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json

from yomi_neural.analysis import analyze_jsonl


def main() -> None:
    parser = argparse.ArgumentParser(description="Summarize YOMI Neural JSONL telemetry")
    parser.add_argument("path", help="path to decisions.jsonl")
    args = parser.parse_args()
    print(json.dumps(analyze_jsonl(args.path), indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
