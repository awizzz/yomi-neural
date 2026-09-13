import unittest

from yomi_neural.evidence import summarize_smoke_events


class SmokeEvidenceTests(unittest.TestCase):
    def test_complete_local_smoke_is_detected(self):
        summary = summarize_smoke_events(
            [
                {
                    "type": "simulation_capability",
                    "supported": True,
                    "reason": "native ghost primitives available",
                    "checks": [{"ok": True, "reason": "scene tree available"}],
                },
                {
                    "type": "decision",
                    "selected": "Kick",
                    "applied": True,
                    "apply_path": "native_method",
                },
                {"type": "match_end", "winner": "p1"},
            ]
        )
        self.assertTrue(summary["acceptance"]["local_core_smoke_pass"])
        self.assertEqual(summary["apply_paths"], {"native_method": 1})

    def test_missing_probe_never_passes(self):
        summary = summarize_smoke_events(
            [{"type": "decision", "selected": "Kick", "applied": True}]
        )
        self.assertFalse(summary["acceptance"]["runtime_contract"])
        self.assertFalse(summary["acceptance"]["local_core_smoke_pass"])


if __name__ == "__main__":
    unittest.main()
