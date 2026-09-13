# Security

YOMI Neural treats automated control in an unverified network session as a safety failure. The 0.0.x branch therefore refuses all networked control.

Please report privately before publishing details if you find a path that:

- bypasses `SafetyGate` and applies AI actions while a Godot network peer is active;
- enables public matchmaking automation through configuration only;
- leaks Steam credentials, tokens or other secrets;
- executes untrusted downloaded code as part of normal setup.

Do not attach private account tokens or proprietary game files to reports. A minimal reproduction and logs from `user://yomi_neural/telemetry/` are enough for most bugs.
