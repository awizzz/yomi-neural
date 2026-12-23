import unittest

from yomi_neural.evidence import summarize_smoke_events

DECISION = {
    "type": "decision",
    "selected": "Kick",
    "applied": True,
    "apply_path": "action_buttons.on_action_submitted",
    "simulations": 80,
    "thinking_msec": 900,
}


class SmokeEvidenceTests(unittest.TestCase):
    def test_complete_local_smoke_is_detected(self):
        summary = summarize_smoke_events(
            [
                DECISION,
                {**DECISION, "simulations": 40, "thinking_msec": 500},
                {"type": "match_end", "winner": "p1"},
            ]
        )
        self.assertTrue(summary["acceptance"]["local_core_smoke_pass"])
        self.assertEqual(summary["apply_paths"], {"action_buttons.on_action_submitted": 2})
        self.assertEqual(summary["simulation"]["average_simulations"], 60)
        self.assertEqual(summary["simulation"]["slowest_thinking_msec"], 900)

    def test_decisions_without_simulation_never_pass(self):
        summary = summarize_smoke_events(
            [{**DECISION, "simulations": 0}, {"type": "match_end", "winner": "p1"}]
        )
        self.assertFalse(summary["acceptance"]["simulation"])
        self.assertFalse(summary["acceptance"]["local_core_smoke_pass"])

    def test_a_fallback_to_the_simple_policy_is_reported(self):
        summary = summarize_smoke_events(
            [
                DECISION,
                {"type": "simulation_unavailable", "reason": "ghost match could not start"},
                {"type": "match_end", "winner": "p1"},
            ]
        )
        self.assertEqual(
            summary["simulation"]["errors"], {"ghost match could not start": 1}
        )
        self.assertFalse(summary["acceptance"]["local_core_smoke_pass"])

    def test_a_refused_action_is_reported(self):
        summary = summarize_smoke_events(
            [DECISION, {**DECISION, "applied": False, "error": "action panel inactive"}]
        )
        self.assertEqual(summary["apply_errors"], {"action panel inactive": 1})
        self.assertFalse(summary["acceptance"]["action_loop"])


if __name__ == "__main__":
    unittest.main()
