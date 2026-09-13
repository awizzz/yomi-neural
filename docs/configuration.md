# Configuration

The repository default is `config/default.json`. The Godot mod also accepts a user override at:

```text
user://yomi_neural/config.json
```

Current AI knobs include policy name (`random` or `heuristic`), `controlled_player` (`p1`, `p2` or `both`), difficulty label, think-time/search placeholders, seed and heuristic weights. The GDScript controller currently uses the heuristic weights and `controlled_player`; the deeper-search fields are reserved for later policies.

The multiplayer section is constrained:

```json
{
  "multiplayer": {
    "network_control_enabled": false,
    "experimental_private_matches_only": true
  }
}
```

`network_control_enabled` must remain `false` in 0.0.x. The Python config loader and repository validator reject a default that changes it. The GDScript runtime gate independently refuses an active network peer, so editing the JSON does not enable online automation.
