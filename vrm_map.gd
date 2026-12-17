extends RefCounted

# Tables shared by the VRM converter (vrm_converter.gd) and the game's loader.
# VRM humanoid bone names (as the VRM importer leaves them) -> the rig names the
# game looks bones up by (hitbox, IK, ragdoll, aura, head/chest code).
# The procedural rig names its sides from the model's own point of view of the SKELETON axes, not the
# character: with the fighter facing -Z, its "_L" bones sit on +X, the character's anatomical right.
# Our clips, punch smears and hit boxes all key on those names, so a VRM's Left bones become "_R" and
# its Right bones "_L"; the retarget then turns poses 180 degrees about Y (see vrm_fighter.gd).
const TO_OURS: Dictionary = {
	"Hips": "Hips", "Spine": "Spine", "Neck": "Neck", "Head": "Head",
	"LeftUpperArm": "Arm_R", "LeftLowerArm": "Elbow_R", "LeftHand": "Hand_R",
	"RightUpperArm": "Arm_L", "RightLowerArm": "Elbow_L", "RightHand": "Hand_L",
	"LeftUpperLeg": "Hip_R", "LeftLowerLeg": "Knee_R", "LeftFoot": "Foot_R",
	"RightUpperLeg": "Hip_L", "RightLowerLeg": "Knee_L", "RightFoot": "Foot_L",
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
const KIND_SKIN: float = 8.0

const SURFACE_CEL: String = "VrmCel"
# Cel surface WITHOUT the ink pass: inner hair strands and small accessories.
const SURFACE_FLAT: String = "VrmCelFlat"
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

# Expression feature of a face-detail material: 1 eye (white, iris, highlight, line, lash), 2 brow, 3 mouth, 0 other.
static func detail_feature(material_name: String) -> int:
	var l: String = material_name.to_lower()
	if l.contains("mouth"):
		return 3
	if l.contains("brow"):
		return 2
	if l.contains("highlight"):
		return 5 # eye highlight: follows the iris a little, drawn above it
	if l.contains("iris"):
		return 4 # iris (and its shadow): the look target moves it inside the white
	if l.contains("eye") or l.contains("lash"):
		return 1
	return 0

static func is_eye_feature(feature: int) -> bool:
	return feature == 1 or feature == 4 or feature == 5

# A3 part 2 item 13: materials that get the MatCap gloss mask (COLOR.b = 1).
static func is_gloss_material(material_name: String) -> bool:
	var l: String = material_name.to_lower()
	for word in ["metal", "armor", "armour", "chain", "buckle", "button", "accessory", "gold", "silver", "ring", "belt", "shoe", "boot"]:
		if l.contains(word):
			return true
	return false

# Draw order inside the one face-detail surface (lower first).
static func detail_rank(material_name: String) -> int:
	var l: String = material_name.to_lower()
	var order: Array[String] = ["mouth", "eyewhite", "irisshadow", "iris", "eyeextra", "highlight", "eyeline", "lash", "brow"]
	for i in range(order.size()):
		if l.contains(order[i]):
			return i
	return order.size()

# Finger and hand bones (after the humanoid rename): their vertices are flagged so the first-person
# near-cut spares the hands and the ink line is thicker there.
const FINGER_WORDS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]

static func is_hand_bone(bone_name: String) -> bool:
	if bone_name.begins_with("Hand_"):
		return true
	if bone_name.begins_with("Left") or bone_name.begins_with("Right"):
		for word in FINGER_WORDS:
			if bone_name.contains(word):
				return true
	return false

# VRM side prefix of the fingers that belong to our "Hand_<x>" bone (the sides are swapped, see TO_OURS).
static func finger_side_of(our_side: String) -> String:
	return "Right" if our_side == "L" else "Left"

# Sides and joints of every finger the model has, thumbs last: [bone name, ...] per chain.
static func finger_chains(skel: Skeleton3D, side: String) -> Array:
	var chains: Array = []
	for word in FINGER_WORDS:
		var chain: Array[int] = []
		for joint in ["Metacarpal", "Proximal", "Intermediate", "Distal"]:
			var idx: int = skel.find_bone("%s%s%s" % [side, word, joint])
			if idx >= 0:
				chain.append(idx)
		if not chain.is_empty():
			chains.append({"finger": word, "bones": chain})
	return chains
