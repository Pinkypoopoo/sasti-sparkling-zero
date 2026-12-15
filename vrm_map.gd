extends RefCounted

# Tables shared by the VRM converter (vrm_converter.gd) and the game's loader.
# VRM humanoid bone names (as the VRM importer leaves them) -> the rig names the
# game looks bones up by (hitbox, IK, ragdoll, aura, head/chest code).
const TO_OURS: Dictionary = {
	"Hips": "Hips", "Spine": "Spine", "Neck": "Neck", "Head": "Head",
	"LeftUpperArm": "Arm_L", "LeftLowerArm": "Elbow_L", "LeftHand": "Hand_L",
	"RightUpperArm": "Arm_R", "RightLowerArm": "Elbow_R", "RightHand": "Hand_R",
	"LeftUpperLeg": "Hip_L", "LeftLowerLeg": "Knee_L", "LeftFoot": "Foot_L",
	"RightUpperLeg": "Hip_R", "RightLowerLeg": "Knee_R", "RightFoot": "Foot_R",
}
# Our rig has one Chest. A VRM with an UpperChest gives that name to the UpperChest
# (the arms hang from it) and the lower VRM Chest becomes CHEST_LOW.
const CHEST_LOW: String = "ChestLow"
# The bones every converted fighter must end up with.
const REQUIRED_BONES: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "Arm_L", "Elbow_L", "Hand_L", "Arm_R", "Elbow_R", "Hand_R", "Hip_L", "Knee_L", "Foot_L", "Hip_R", "Knee_R", "Foot_R"]

# Body regions: each becomes one mesh (and a clothing slot, or none for the arms,
# which stay visible in first person).
const REGION_HEAD: int = 0
const REGION_TORSO: int = 1
const REGION_ARMS: int = 2
const REGION_LEGS: int = 3
const REGION_VEIL: int = 4
const REGION_COUNT: int = 5
const SLOT_NODES: Array[String] = ["Slot_HeadMask_HERO", "Slot_UpperGarb_HERO", "VRM_Arms", "Slot_LowerSkirt_HERO", "Slot_VeilCloak_HERO"]
# Higher = the LOD step-down hits it later (faces and hair keep their silhouette).
const REGION_LOD_WEIGHT: Array[float] = [3.0, 1.0, 2.0, 1.0, 1.0]

# Palette kinds understood by the fighter shader (ink_kind).
const KIND_CEL: float = 0.0
const KIND_HAIR: float = 7.0

const SURFACE_CEL: String = "VrmCel"
const SURFACE_FACE: String = "VrmFace"

# Which region a bone belongs to, found by walking up to the first bone that says.
static func region_of_bone(skel: Skeleton3D, bone: int) -> int:
	var b: int = bone
	while b >= 0:
		var n: String = skel.get_bone_name(b)
		var l: String = n.to_lower()
		if l.contains("cape") or l.contains("cloak") or l.contains("mantle") or n.begins_with("Veil"):
			return REGION_VEIL
		if l.contains("skirt"):
			return REGION_LEGS
		if n == "Head" or n == "Neck":
			return REGION_HEAD
		if n.begins_with("Arm_") or n.begins_with("Elbow_") or n.begins_with("Hand_") or n == "LeftShoulder" or n == "RightShoulder":
			return REGION_ARMS
		if n.begins_with("Hip_") or n.begins_with("Knee_") or n.begins_with("Foot_"):
			return REGION_LEGS
		if n == "Hips" or n == "Spine" or n == "Chest" or n == "ChestLow" or n == "UpperChest":
			return REGION_TORSO
		b = skel.get_bone_parent(b)
	return REGION_TORSO

# VRoid / VRM material names -> what the surface is.
static func material_role(material_name: String) -> String:
	var l: String = material_name.to_lower()
	if l.contains("eye") or l.contains("brow") or l.contains("mouth") or l.contains("lash"):
		return "detail"
	if l.contains("hair"):
		return "hair"
	if l.contains("face") and l.contains("skin"):
		return "faceskin"
	if l.contains("skin"):
		return "skin"
	return "cloth"

# Draw order inside the one face-detail surface (lower first).
static func detail_rank(material_name: String) -> int:
	var l: String = material_name.to_lower()
	var order: Array[String] = ["mouth", "eyewhite", "irisshadow", "iris", "eyeextra", "highlight", "eyeline", "lash", "brow"]
	for i in range(order.size()):
		if l.contains(order[i]):
			return i
	return order.size()
