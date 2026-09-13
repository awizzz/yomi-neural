from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONTROLLER = ROOT / "src" / "mod" / "YomiNeural" / "controllers" / "AiController.gd"
ACTION_APPLIER = ROOT / "src" / "mod" / "YomiNeural" / "core" / "ActionApplier.gd"
ACTION_ENUMERATOR = ROOT / "src" / "mod" / "YomiNeural" / "core" / "ActionEnumerator.gd"
HEURISTIC_POLICY = ROOT / "src" / "mod" / "YomiNeural" / "ai" / "HeuristicPolicy.gd"
CONFIG_PANEL = ROOT / "src" / "mod" / "YomiNeural" / "ui" / "ConfigPanel.gd"
MOD_MAIN = ROOT / "src" / "mod" / "YomiNeural" / "ModMain.gd"
DEFAULT_CONFIG = ROOT / "config" / "default.json"


def test_fighter_distance_handles_yomi_dictionary_positions() -> None:
    source = CONTROLLER.read_text(encoding="utf-8")

    assert "a.get_pos().distance_to(b.get_pos())" not in source
    assert "var a_pos = a.get_pos()" in source
    assert "var b_pos = b.get_pos()" in source
    assert "a_pos is Dictionary" in source
    assert "b_pos is Dictionary" in source
    assert "_dictionary_distance(a_pos, b_pos)" in source


def test_singleplayer_default_controls_player_one() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    mod_main = MOD_MAIN.read_text(encoding="utf-8")
    default_config = DEFAULT_CONFIG.read_text(encoding="utf-8")

    assert 'var controlled_player := "p1"' in controller
    assert 'get("controlled_player", "p1")' in controller
    assert '"controlled_player": "p1"' in mod_main
    assert '"controlled_player": "p1"' in default_config


def test_live_actions_select_native_button_before_submission() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    applier = ACTION_APPLIER.read_text(encoding="utf-8")

    assert "action_applier.apply(selected, fighter, buttons)" in controller
    assert 'has_method("on_action_selected")' in applier
    assert 'action_buttons.call("on_action_selected", action_name, button)' in applier
    assert 'current_button.call("get_data")' in applier
    assert 'action_buttons.call("get_extra")' in applier
    assert 'action_buttons.call("on_action_submitted", action_name, data, extra)' in applier
    assert 'action_buttons.set("locked_in", true)' in applier
    assert '"path": "action_buttons.select_then_submit"' in applier


def test_ai_vs_ai_serializes_only_active_turn_panels() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    applier = ACTION_APPLIER.read_text(encoding="utf-8")

    assert "var pending_players := []" in controller
    assert "func _queue_decision(player_id: String)" in controller
    assert "func _drain_pending_decisions()" in controller
    assert 'yield(get_tree(), "idle_frame")' in controller
    assert 'return bool(_read(buttons, "active", false))' in controller
    assert "_queue_if_actionable(\"p1\")" in controller
    assert "_queue_if_actionable(\"p2\")" in controller
    assert 'action_buttons.get("active") != true' in applier
    assert '"action panel inactive"' in applier


def test_native_action_metadata_drives_tactical_categories() -> None:
    enumerator = ACTION_ENUMERATOR.read_text(encoding="utf-8")
    policy = HEURISTIC_POLICY.read_text(encoding="utf-8")

    assert 'state.has_method("get_ui_category")' in enumerator
    assert '"parry" in name' in enumerator
    assert '"dash" in name' in enumerator
    assert '"all_hitbox_nodes"' in enumerator
    assert '"damage"' in enumerator
    assert '"range"' in enumerator
    assert 'category == "movement"' in policy
    assert 'category == "defense"' in policy
    assert 'playstyle := "balanced"' in policy


def test_match_starts_paused_until_user_configures_ai() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    mod_main = MOD_MAIN.read_text(encoding="utf-8")
    panel = CONFIG_PANEL.read_text(encoding="utf-8")

    assert "var ai_enabled := false" in controller
    assert "if not ai_enabled:" in controller
    assert "controller.set_ai_enabled(false)" in mod_main
    assert "config_panel.show_for_match(config)" in mod_main
    assert 'start_button.text = "Start AI  [Enter]"' in panel
    assert 'signal start_requested(settings)' in panel


def test_match_setup_fits_small_viewports_and_has_keyboard_fallback() -> None:
    panel = CONFIG_PANEL.read_text(encoding="utf-8")

    assert "func _fit_to_viewport()" in panel
    assert "get_viewport().get_visible_rect().size" in panel
    assert "description.autowrap = true" in panel
    assert "panel.rect_position = Vector2(edge, edge)" in panel
    assert "event.scancode in [KEY_ENTER, KEY_KP_ENTER]" in panel


def test_decision_telemetry_includes_positions_and_distance() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")

    assert '"self_position": self_position' in controller
    assert '"opponent_position": opponent_position' in controller
    assert '"distance": distance' in controller
    assert '"selected_category": selected.get("category", "")' in controller
