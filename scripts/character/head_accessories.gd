class_name HeadAccessories
extends RefCounted
## The things worn on the head (CharacterLook.accessory): plain models hung on the head bone (no physics), chosen in the
## appearance screen. Each one is unlocked by an achievement. A new one = a model whose origin is the crown of the head
## (+Z the face, see RAW blender_scripts/hats.py) and a line here.

const LIST: Array[Dictionary] = [
	{"id": &"cap", "name": "Cap", "model": "res://assets/models/accessories/hat_cap.glb", "unlock": &"shop"},
	{"id": &"bonnet", "name": "Bonnet", "model": "res://assets/models/accessories/hat_bonnet.glb", "unlock": &"fish"},
	{"id": &"cone", "name": "Traffic cone", "model": "res://assets/models/accessories/hat_cone.glb", "unlock": &"smash_10"},
	{"id": &"helmet", "name": "Skate helmet", "model": "res://assets/models/accessories/hat_helmet.glb", "unlock": &"cool_kid"},
	# the old farmer's hat: worn by him alone, not offered in the creator (`hidden`) and with nothing to unlock
	{"id": &"straw", "name": "Straw hat", "model": "res://assets/models/accessories/hat_straw.glb", "unlock": &"", "hidden": true},
]

## Where the crown is from the head bone (the bone's rest has no turn): x, y, z and the size, per body.
const CROWN := {&"male": Vector4(0.0, 0.264, 0.012, 1.0), &"female": Vector4(0.0, 0.253, 0.012, 0.955)}


static func entry(id: StringName) -> Dictionary:
	for item in LIST:
		if item.id == id:
			return item
	return {}


## Unlocked for the player (NPCs wear what their look says).
static func is_unlocked(id: StringName) -> bool:
	var item := entry(id)
	return not item.is_empty() and Achievements.is_unlocked(item.unlock)


## The model hung on `skeleton`'s head bone (a BoneAttachment3D holding it), or null for none / unknown.
static func attach(skeleton: Skeleton3D, id: StringName, body: StringName) -> BoneAttachment3D:
	var item := entry(id)
	if item.is_empty() or skeleton.find_bone("Head") < 0:
		return null
	var slot := BoneAttachment3D.new()
	slot.bone_name = "Head"
	skeleton.add_child(slot)
	var model := (load(item.model) as PackedScene).instantiate() as Node3D
	var crown: Vector4 = CROWN.get(body, CROWN[&"male"])
	model.position = Vector3(crown.x, crown.y, crown.z)
	model.scale = Vector3.ONE * crown.w
	slot.add_child(model)
	return slot
