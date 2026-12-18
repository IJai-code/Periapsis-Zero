class_name HeadHider
extends SkeletonModifier3D
## For a body seen from inside its own eyes: the head (and what is skinned
## to it) shrunk to nothing, after the animation and LifeMotion.

var _head := -1

func _ready() -> void:
	var sk := get_skeleton()
	for n in ["head", "Head"]:
		if _head < 0:
			_head = sk.find_bone(n)

func _process_modification_with_delta(_delta: float) -> void:
	if _head >= 0:
		get_skeleton().set_bone_pose_scale(_head, Vector3.ONE * 0.001)
