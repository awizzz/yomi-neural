import json
import re
import unittest
from pathlib import Path

from yomi_neural.profiles import PROFILES

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "src" / "mod" / "YomiNeural"


def source(relative: str) -> str:
    return (MOD / relative).read_text(encoding="utf-8")


def function(text: str, name: str) -> str:
    match = re.search(rf"^func {name}\(.*?(?=^\S|\Z)", text, re.M | re.S)
    assert match, f"no function {name}"
    return match.group(0)


class DefaultsTests(unittest.TestCase):
    def test_repository_and_mod_defaults_agree(self):
        config = json.loads((ROOT / "config" / "default.json").read_text(encoding="utf-8"))
        mod_main = source("ModMain.gd")
        self.assertEqual(config["schema"], int(re.search(r"CONFIG_SCHEMA := (\d+)", mod_main)[1]))
        for key in ("policy", "difficulty", "playstyle", "controlled_player"):
            self.assertIn(f'"{key}": "{config["ai"][key]}"', mod_main)

    def test_levels_match_everywhere(self):
        live = set(re.findall(r'^\t"([\w-]+)": \{$', source("ai/DifficultyProfiles.gd"), re.M))
        self.assertEqual(live, set(PROFILES))
        for level in live:
            self.assertIn(f'"{level}"', source("ui/ConfigPanel.gd"))

    def test_playstyles_match_the_setup_panel(self):
        judge = source("brain/Judge.gd")
        table = re.search(r"const PLAYSTYLES := \{(.*?)^\}", judge, re.M | re.S)[1]
        styles = re.findall(r'^\t"(\w+)": \[', table, re.M)
        self.assertEqual(len(styles), 4)
        for style in styles:
            self.assertIn(f'"{style}"', source("ui/ConfigPanel.gd"))


class ControllerTests(unittest.TestCase):
    def setUp(self):
        self.controller = source("controllers/AiController.gd")

    def test_match_starts_paused_until_the_panel_is_confirmed(self):
        self.assertIn("var ai_enabled := false", self.controller)
        self.assertIn("controller.set_ai_enabled(false)", source("ModMain.gd"))
        self.assertIn("config_panel.show_for_match(config)", source("ModMain.gd"))

    def test_a_human_pick_waits_until_the_next_turn(self):
        # It may arrive while the AI is still thinking about this one.
        acted = function(self.controller, "on_player_acted")
        self.assertIn("_unread_actions.append", acted)
        self.assertNotIn(".observe(", acted)
        self.assertLess(
            function(self.controller, "_think").index("_read_opponents()"),
            function(self.controller, "_think").index("_decide_for_player("),
        )

    def test_the_ai_pick_stays_hidden_until_the_human_played(self):
        lock_in = function(self.controller, "_lock_in")
        self.assertIn("_hidden_report = report", lock_in)
        self.assertIn('"state": "locked_in"', lock_in)

    def test_the_safety_gate_runs_before_every_action(self):
        lock_in = function(self.controller, "_lock_in")
        self.assertLess(
            lock_in.index("safety_gate.evaluate"), lock_in.index("action_applier.apply")
        )

    def test_controlled_p2_disables_the_native_dummy(self):
        disable = function(self.controller, "_disable_native_dummy_for_controlled")
        self.assertIn('fighter.set("dummy", false)', disable)
        self.assertIn('"type": "native_dummy_disabled"', disable)


class ClientSideTests(unittest.TestCase):
    def test_client_side_goes_with_an_ai_that_refuses_online_matches(self):
        self.assertTrue(json.loads(source("_metadata"))["client_side"])
        gate = source("core/SafetyGate.gd")
        for flag in ("network_peer", "multiplayer_active", "SPECTATING", '"singleplayer"'):
            self.assertIn(flag, gate)
        controller = source("controllers/AiController.gd")
        # At the start of a match, at every turn and right before a move goes in.
        self.assertEqual(controller.count("safety_gate.evaluate(get_tree(), "), 4)
        self.assertIn("override_this_match = false", source("ModMain.gd"))
        lock_in = controller[controller.index("func _lock_in") :]
        self.assertLess(lock_in.index("safety_gate.evaluate"), lock_in.index("apply"))
        self.assertIn("locked = not controller.may_play(game_node)", source("ModMain.gd"))


class PanelTests(unittest.TestCase):
    def test_setup_fits_small_viewports_and_has_a_keyboard_fallback(self):
        panel = source("ui/ConfigPanel.gd")
        self.assertIn("get_viewport().get_visible_rect().size", panel)
        self.assertIn("(viewport_size - panel.rect_size) / 2.0", panel)
        # A wrapped label with no width asks for a panel taller than the screen.
        self.assertNotIn("autowrap", panel)
        self.assertIn("event.scancode in [KEY_ENTER, KEY_KP_ENTER]", panel)


if __name__ == "__main__":
    unittest.main()
