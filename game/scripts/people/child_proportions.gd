class_name ChildProportions
extends SkeletonModifier3D
## A child from an adult rig: the whole figure is drawn smaller by its
## owner, and this keeps the head (and a little of the neck) nearer adult
## size, as a child's is. Runs after the animation and LifeMotion.

var head_k := 1.3
var _head := -1
var _neck := -1

func _ready() -> void:
	var sk := get_skeleton()
	for n in ["Head", "head"]:
		if _head < 0:
			_head = sk.find_bone(n)
	for n in ["neck_01", "Neck", "neck"]:
		if _neck < 0:
			_neck = sk.find_bone(n)

func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if _head >= 0:
		sk.set_bone_pose_scale(_head, Vector3.ONE * head_k)
	if _neck >= 0:
		sk.set_bone_pose_scale(_neck, Vector3(1.0, 0.85, 1.0))
