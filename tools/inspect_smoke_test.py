#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json

from yomi_neural.analysis import load_jsonl
from yomi_neural.evidence import summarize_smoke_events


def main() -> None:
    parser = argparse.ArgumentParser(description="Inspect YOMI Neural smoke-test telemetry")
    parser.add_argument("path", help="path to decisions.jsonl")
    args = parser.parse_args()
    summary = summarize_smoke_events(load_jsonl(args.path))
    print(json.dumps(summary, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
