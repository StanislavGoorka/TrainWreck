extends State

func enter(_msg := {}) -> void:
	actor.play_anim(&"Idle")

func physics_update(_delta: float) -> void:
	if is_instance_valid(actor.target):   # the room sets this once the turret has faded in
		transition_requested.emit(&"Shoot")
