from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONTROLLER = ROOT / "src" / "mod" / "YomiNeural" / "controllers" / "AiController.gd"
ACTION_APPLIER = ROOT / "src" / "mod" / "YomiNeural" / "core" / "ActionApplier.gd"
ACTION_ENUMERATOR = ROOT / "src" / "mod" / "YomiNeural" / "core" / "ActionEnumerator.gd"
HEURISTIC_POLICY = ROOT / "src" / "mod" / "YomiNeural" / "ai" / "HeuristicPolicy.gd"
OPPONENT_MODEL = ROOT / "src" / "mod" / "YomiNeural" / "ai" / "OpponentModel.gd"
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


def test_live_actions_use_full_native_lock_in_coroutine() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    applier = ACTION_APPLIER.read_text(encoding="utf-8")

    assert "action_applier.apply(selected, fighter, buttons)" in controller
    assert 'has_method("on_action_selected")' in applier
    assert 'action_buttons.call("on_action_selected", action_name, button)' in applier
    assert 'has_method("_on_submit_pressed")' in applier
    assert 'action_buttons.call("_on_submit_pressed")' in applier
    assert 'yield(submission, "completed")' in applier
    assert '"path": "action_buttons.native_lock_in"' in applier
    assert '"commit_state"' in applier


def test_ai_vs_ai_awaits_each_native_submission() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")
    applier = ACTION_APPLIER.read_text(encoding="utf-8")

    assert "var pending_players := []" in controller
    assert "func _queue_decision(player_id: String)" in controller
    assert "func _drain_pending_decisions()" in controller
    assert "decision_state is GDScriptFunctionState" in controller
    assert 'yield(decision_state, "completed")' in controller
    assert "apply_value is GDScriptFunctionState" in controller
    assert 'yield(apply_value, "completed")' in controller
    assert 'return bool(_read(buttons, "active", false))' in controller
    assert 'action_buttons.get("active") != true' in applier
    assert '"action panel inactive"' in applier


def test_controlled_p2_disables_native_dummy_and_logs_runtime_state() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")

    assert "func _disable_native_dummy_for_controlled()" in controller
    assert 'fighter.set("dummy", false)' in controller
    assert '"p2_dummy_setting": match_data.get("p2_dummy", null)' in controller
    assert '"p2_dummy_runtime"' in controller
    assert '"type": "native_dummy_disabled"' in controller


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


def test_decision_telemetry_includes_positions_distance_and_commit_state() -> None:
    controller = CONTROLLER.read_text(encoding="utf-8")

    assert '"self_position": self_position' in controller
    assert '"opponent_position": opponent_position' in controller
    assert '"distance": distance' in controller
    assert '"selected_category": selected.get("category", "")' in controller
    assert '"commit_state": commit_state' in controller
    assert '"type": "action_committed"' in controller
    assert '"type": "player_actionable"' in controller


def test_no_mercy_policy_breaks_stagnant_repetition() -> None:
    policy = HEURISTIC_POLICY.read_text(encoding="utf-8")

    assert 'var recent_actions := {"p1": [], "p2": []}' in policy
    assert 'var stagnation_counts := {"p1": 0, "p2": 0}' in policy
    assert "func _update_tactical_memory" in policy
    assert "func _trailing_repeat_count" in policy
    assert '"no-mercy":' in policy
    assert "if stagnation >= 3:" in policy
    assert "breaker = min(10.0" in policy
    assert "effective_reach = (reach * 0.72)" in policy


def test_opponent_model_ignores_engine_continuations() -> None:
    source = OPPONENT_MODEL.read_text(encoding="utf-8")

    assert '"continueauto"' in source
    assert 'if normalized in ["continue", "continueauto", "wait", "hold", "fall", ""]:' in source
    assert 'or "roll" in value' in source
    assert 'return "attack" if action_name.strip_edges() != "" else "other"' in source
