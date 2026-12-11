extends RefCounted
## Backend seam. No dependency on animation, UI, or a particular solver.
## Implementations own their child nodes/resources and optional skin overlay.
## apply() receives immutable-by-contract data; does not mutate identity or rig.
## publish_pose() receives a body-local snapshot after the final animation pose.
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const GroomDocument = preload("res://systems/character/groom/data/groom_document.gd")

func bind(_body: MeshInstance3D, _surface: ShaderMaterial) -> bool:
	return false

func apply(_document: GroomDocument, _morphs: Dictionary) -> bool:
	return false

func publish_pose(_frame: PoseFrame) -> void:
	pass
