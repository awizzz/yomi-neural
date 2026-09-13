import json
import tempfile
import unittest
from pathlib import Path

from yomi_neural.analysis import analyze_jsonl


class TelemetryAnalysisTests(unittest.TestCase):
    def test_match_and_action_summary(self):
        events = [
            {"type": "decision", "player": "p1", "selected": "Kick"},
            {"type": "decision", "player": "p2", "selected": "Block"},
            {"type": "decision", "player": "p1", "selected": "Kick"},
            {
                "type": "match_end",
                "winner": "p1",
                "end_tick": 240,
                "decision_counts": {"p1": 2, "p2": 1},
                "difficulty": "strong",
            },
        ]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "telemetry.jsonl"
            path.write_text(
                "".join(json.dumps(event) + "\n" for event in events),
                encoding="utf-8",
            )
            summary = analyze_jsonl(path)
        self.assertEqual(summary["matches"], 1)
        self.assertEqual(summary["decisions"], 3)
        self.assertEqual(summary["wins"]["p1"], 1)
        self.assertEqual(summary["action_frequency"]["Kick"], 2)
        self.assertEqual(summary["average_decisions_per_match"], 3)
        self.assertEqual(summary["average_end_tick"], 240)
        self.assertEqual(summary["by_difficulty"]["strong"]["win_rates"]["p1"], 1.0)

    def test_invalid_json_reports_line_number(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "bad.jsonl"
            path.write_text('{"ok": true}\nnot-json\n', encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "line 2"):
                analyze_jsonl(path)


if __name__ == "__main__":
    unittest.main()
