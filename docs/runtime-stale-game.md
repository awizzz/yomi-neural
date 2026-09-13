# Runtime stale-game hardening

YOMI can leave `Global.current_game` holding a freed Godot instance during scene transitions. Runtime code must never use a non-null check alone before dereferencing it.

YOMI Neural therefore treats `Global.current_game` as valid only when `is_instance_valid(Global.current_game)` succeeds. The controller and simulation probe must fail closed while no valid game instance exists.
