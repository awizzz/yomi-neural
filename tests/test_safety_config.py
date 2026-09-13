import json
import tempfile
import unittest
from pathlib import Path

from yomi_neural.config import load_config
from yomi_neural.safety import MatchContext, SafetyGate


class SafetyTests(unittest.TestCase):
    def test_local_is_allowed(self):
        self.assertTrue(SafetyGate.evaluate(MatchContext(network_peer_active=False)).allowed)

    def test_any_network_peer_is_denied_in_current_build(self):
        result = SafetyGate.evaluate(
            MatchContext(
                network_peer_active=True,
                experimental_private=True,
                all_participants_consented=True,
            )
        )
        self.assertFalse(result.allowed)
        self.assertIn("disabled", result.reason)

    def test_public_matchmaking_is_always_denied(self):
        result = SafetyGate.evaluate(
            MatchContext(network_peer_active=True, public_matchmaking=True)
        )
        self.assertFalse(result.allowed)
        self.assertIn("never", result.reason)

    def test_config_refuses_enabling_network_control(self):
        config = {
            "ai": {},
            "debug": {},
            "multiplayer": {
                "network_control_enabled": True,
                "experimental_private_matches_only": True,
            },
        }
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "config.json"
            path.write_text(json.dumps(config), encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(path)


if __name__ == "__main__":
    unittest.main()
