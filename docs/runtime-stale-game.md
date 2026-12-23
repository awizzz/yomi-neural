# Freed matches

During scene changes the game can leave a reference to a freed match behind, so a null check is not enough: `is_instance_valid()` comes first. The controller drops its match as soon as it is gone, and the simulator stops a search when the live match moved on, ended or was rewound.
