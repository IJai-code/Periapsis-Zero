class_name LadderDeck
extends BakedSet
## The deck outside the lift car's door at a stop (art/godot/ladder_deck.py):
## plate steel on a boom off the tether, rails round it, a flood lamp; and
## what the Founders left there, one stop's worth shown at a time (s1_,
## s2_, s3_). Same axes as LiftCar: the deck beyond the door, +z.

const X0 := -2.0
const X1 := 2.0
const Z0 := 1.5
const Z1 := 4.9
const RAIL := 1.1

var flood: SpotLight3D

func _init() -> void:
	glb = "res://art/slope/ladder_deck.glb"
	lightmap = "res://art/slope/ladder_deck_lightmap.png"

func _ready() -> void:
	super._ready()
	solid(Vector3(X0, -0.3, Z0), Vector3(X1, 0.0, Z1))
	solid(Vector3(X0 - 0.1, 0, Z0), Vector3(X0, RAIL, Z1))
	solid(Vector3(X1, 0, Z0), Vector3(X1 + 0.1, RAIL, Z1))
	solid(Vector3(X0, 0, Z1), Vector3(X1, RAIL, Z1 + 0.1))
	# The flood lamp, live too, for the things on the deck.
	flood = SpotLight3D.new()
	flood.position = Vector3(X0 + 1.15, 2.9, Z1 - 0.25)
	flood.look_at_from_position(flood.position, Vector3(-0.4, 0.0, 3.0), Vector3.UP)
	flood.light_color = Color(1.0, 0.82, 0.58)
	flood.light_energy = 3.0
	flood.spot_range = 9.0
	flood.spot_angle = 60.0
	flood.shadow_enabled = true
	add_child(flood)

## Show stop `i`'s things (0: none).
func show_stop(i: int) -> void:
	for n in root.get_children():
		var s := String(n.name)
		if s.length() > 2 and s[0] == "s" and s[2] == "_":
			(n as Node3D).visible = s[1] == str(i)
