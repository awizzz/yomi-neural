from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CONTROLLER = ROOT / "src" / "mod" / "YomiNeural" / "controllers" / "AiController.gd"
MOD_MAIN = ROOT / "src" / "mod" / "YomiNeural" / "ModMain.gd"
DEFAULT_CONFIG = ROOT / "config" / "default.json"


def test_fighter_distance_handles_yomi_dictionary_positions() -> None:
    source = CONTROLLER.read_text(encoding="utf-8")

    assert "a.get_pos().distance_to(b.get_pos())" not in source
    assert "var a_pos = a.get_pos()" in source
    assert "var b_pos = b.get_pos()" in source
    assert "a_pos is Dictionary" in source
    assert "b_pos is Dictionary" in source
    assert "sqrt(dx * dx + dy * dy)" in source


def test_singleplayer_default_controls_player_one() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    mod_main = MOD_MAIN.read_text(encoding="utf-8")
    default_config = DEFAULT_CONFIG.read_text(encoding="utf-8")

    assert 'var controlled_player := "p1"' in controller
    assert 'get("controlled_player", "p1")' in controller
    assert '"controlled_player": "p1"' in mod_main
    assert '"controlled_player": "p1"' in default_config
