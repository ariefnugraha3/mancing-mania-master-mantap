@tool
extends RefCounted
## Generates the props of the small happenings at the fishing spot (revision
## 6.12, GDD 174.5): a kingfisher and a gull that dive for a fish, a frog on a
## lily pad, a dragonfly, a drifting bottle, two kites with the children who
## fly them, and a neighbour who rides past on a motorbike.
##
## They follow the prop rules (VISUAL_STYLE_GUIDE 4, 8): chunky and rounded,
## one warm colour per part. They are drawn a little larger than life, as the
## chibi world draws everything, so they read from the fishing camera. Parts
## that move are their own meshes, named for the scene to animate: a bird's
## WingL and WingR, its Catch, the frog's Throat, the dragonfly's Wings, a
## kite's Tail and a child's Arm.

const SoftMesh := preload("res://tools/generators/soft_mesh.gd")
const GeneratorIo := preload("res://tools/generators/generator_io.gd")
const MaterialBuilder := preload("res://tools/generators/material_builder.gd")
const Kit := preload("res://tools/generators/diorama_kit.gd")
const Style := preload("res://scripts/visual/diorama_style.gd")

const GENERATOR_ID := "event_prop_builder"
const GENERATOR_VERSION := 1
const SCENE_PATH := "res://generated/scenes/props/%s.tscn"

const KINGFISHER := "prop_event_kingfisher"
const GULL := "prop_event_gull"
const FROG := "prop_event_frog"
const LILY_PAD := "prop_event_lily_pad"
const DRAGONFLY := "prop_event_dragonfly"
const BOTTLE := "prop_event_bottle"
const KITE_RED := "prop_event_kite_red"
const KITE_BLUE := "prop_event_kite_blue"
const KID_A := "prop_event_kid_a"
const KID_B := "prop_event_kid_b"
const RIDER := "prop_event_rider"
const DUCK := "prop_event_duck"
const DUCKLING := "prop_event_duckling"
const CAT := "prop_event_cat"
const COLLECTOR := "prop_event_collector"
const NMAX := "prop_event_nmax"
const BOAT := "prop_event_boat"
const DOLPHIN := "prop_event_dolphin"
const CRAB := "prop_event_crab"
const FIN := "prop_event_fin"
const JELLYFISH := "prop_event_jellyfish"
const BUOY := "prop_event_buoy"
const SPEEDBOAT := "prop_event_speedboat"

const DARK := Color("4a3c33")
const CREAM := Color("f6e7c8")
const FADED_RED := Color("cf6a58")
const SKIN := Color("e2b18a")
const SKIN_DARK := Color("cf9f78")
const HAIR := Color("3b2a20")


func build(manifest: RefCounted) -> PackedStringArray:
	var errors := PackedStringArray()
	var props: Dictionary[String, Callable] = {
		KINGFISHER: _build_kingfisher,
		GULL: _build_gull,
		FROG: _build_frog,
		LILY_PAD: _build_lily_pad,
		DRAGONFLY: _build_dragonfly,
		BOTTLE: _build_bottle,
		KITE_RED: _build_kite.bind(FADED_RED, Style.BUTTER),
		KITE_BLUE: _build_kite.bind(Color("6f9fd0"), CREAM),
		KID_A: _build_kid.bind(Color("e9b44c"), Color("5f7fa8"), SKIN),
		KID_B: _build_kid.bind(Color("7fb38a"), Color("8a6a52"), SKIN_DARK),
		RIDER: _build_rider,
		DUCK: _build_duck.bind(Style.FLOUR, 1.0),
		DUCKLING: _build_duck.bind(Style.BUTTER, 0.55),
		CAT: _build_cat,
		COLLECTOR: _build_collector,
		NMAX: _build_nmax,
		BOAT: _build_boat,
		DOLPHIN: _build_dolphin,
		CRAB: _build_crab,
		FIN: _build_fin,
		JELLYFISH: _build_jellyfish,
		BUOY: _build_buoy,
		SPEEDBOAT: _build_speedboat,
	}
	for prop_id: String in props:
		var root: Node3D = props[prop_id].call()
		root.name = prop_id.to_pascal_case()
		var path := SCENE_PATH % prop_id
		var save_error := GeneratorIo.save_scene(root, path)
		root.free()
		if save_error != OK:
			errors.append("%s: could not save (%s)" % [prop_id, error_string(save_error)])
		else:
			manifest.register(prop_id, GENERATOR_ID, GENERATOR_VERSION, 0, path)
	return errors


func _part(root: Node3D, node_name: String, builder: RefCounted, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var node := Kit.bake(node_name, builder)
	node.position = at
	root.add_child(node)
	return node


# --- Birds ---------------------------------------------------------------------

## A kingfisher: royal blue back, orange belly, a long dark beak.
func _build_kingfisher() -> Node3D:
	return _bird(Color("3f86c4"), Color("e8873f"), Color("2f6fa8"), DARK, 1.0)


## A gull for the sea spots: white with grey wings and a yellow beak.
func _build_gull() -> Node3D:
	return _bird(Style.FLOUR, Color("eeeae2"), Color("a9b0b6"), Color("f2c14e"), 1.35)


## A bird along +X (head first), wings spreading toward -Z and +Z from the
## shoulders. WingL and WingR flap by turning about X; Catch is a little fish
## in the beak, shown after the dive.
func _bird(body_color: Color, belly_color: Color, wing_color: Color, beak_color: Color, size: float) -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	body.color = body_color
	body.sphere(Vector3(0.0, 0.0, 0.0) * size, Vector3(0.12, 0.08, 0.075) * size, 12, 6)
	body.sphere(Vector3(0.11, 0.05, 0.0) * size, Vector3(0.065, 0.062, 0.058) * size, 10, 5)
	body.color = belly_color
	body.sphere(Vector3(0.02, -0.03, 0.0) * size, Vector3(0.085, 0.05, 0.06) * size, 10, 5)
	body.color = beak_color
	body.cone(Vector3(0.165, 0.05, 0.0) * size, Vector3(0.27, 0.04, 0.0) * size, 0.02 * size, 8)
	body.color = DARK
	for z: float in [-0.042, 0.042]:
		body.sphere(Vector3(0.14, 0.07, z) * size, Vector3.ONE * 0.011 * size, 6, 3)
	body.color = wing_color
	body.rounded_slab(Vector3(0.09, 0.016, 0.07) * size, Vector3(-0.14, 0.015, 0.0) * size, 0.008)
	_part(root, "Body", body)
	for side: float in [-1.0, 1.0]:
		var wing := SoftMesh.new()
		wing.color = wing_color
		# Drawn in XY, then laid flat: +Y of the outline points out along Z.
		wing.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0 * side)), Vector3.ZERO)
		var outline := PackedVector2Array()
		for point: Vector2 in [Vector2(0.06, 0.0), Vector2(0.05, 0.08), Vector2(0.0, 0.17), Vector2(-0.05, 0.2),
				Vector2(-0.08, 0.15), Vector2(-0.07, 0.06), Vector2(-0.04, 0.0)]:
			outline.append(point * size)
		wing.puffy_outline(outline, 0.014 * size)
		_part(root, "WingR" if side > 0.0 else "WingL", wing, Vector3(0.0, 0.035, 0.05 * side) * size)
	var catch := SoftMesh.new()
	catch.color = Color("c9d5da")
	catch.capsule(Vector3(0.22, 0.02, 0.0) * size, Vector3(0.32, 0.03, 0.0) * size, 0.016 * size, 0.008 * size, 6, 2)
	catch.color = Color("9fb4bc")
	catch.cone(Vector3(0.31, 0.03, 0.0) * size, Vector3(0.35, 0.05, 0.0) * size, 0.014 * size, 6)
	var catch_node := _part(root, "Catch", catch)
	catch_node.visible = false
	return root


# --- Frog and lily pad -----------------------------------------------------------

## A round green frog facing +X, sitting with its legs folded. The Throat
## swells when it croaks.
func _build_frog() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	var green := Color("7fb35a")
	body.color = green
	body.sphere(Vector3(0.0, 0.055, 0.0), Vector3(0.085, 0.055, 0.075), 12, 6)
	body.sphere(Vector3(0.06, 0.085, 0.0), Vector3(0.06, 0.045, 0.065), 10, 5)
	for z: float in [-0.04, 0.04]:
		body.color = green
		body.sphere(Vector3(0.07, 0.125, z), Vector3.ONE * 0.026, 8, 4)
		body.color = CREAM
		body.sphere(Vector3(0.088, 0.13, z), Vector3.ONE * 0.016, 6, 3)
		body.color = DARK
		body.sphere(Vector3(0.1, 0.132, z), Vector3.ONE * 0.008, 6, 3)
		body.color = Color("6a9a4b")
		# Folded back legs and little front legs.
		body.sphere(Vector3(-0.045, 0.03, z * 1.7), Vector3(0.06, 0.03, 0.035), 8, 4)
		body.capsule(Vector3(0.05, 0.04, z * 1.2), Vector3(0.08, 0.008, z * 1.4), 0.012, 0.01, 6, 2)
	_part(root, "Body", body)
	var throat := SoftMesh.new()
	throat.color = Color("e9e3a8")
	throat.sphere(Vector3.ZERO, Vector3(0.03, 0.026, 0.04), 8, 4)
	_part(root, "Throat", throat, Vector3(0.095, 0.06, 0.0))
	return root


## A floating lily pad with its notch, and a small pink flower.
func _build_lily_pad() -> Node3D:
	var root := Node3D.new()
	var pad := SoftMesh.new()
	pad.color = Color("8cc07a")
	pad.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0)), Vector3(0.0, 0.006, 0.0))
	var outline := PackedVector2Array()
	for step: int in 16:
		var angle := deg_to_rad(25.0) + TAU * 0.93 * float(step) / 15.0
		outline.append(Vector2(cos(angle), sin(angle)) * 0.17)
	outline.append(Vector2(0.02, 0.0))
	pad.puffy_outline(outline, 0.012)
	pad.transform = Transform3D.IDENTITY
	pad.color = Style.STRAWBERRY
	for petal: int in 5:
		var angle := TAU * float(petal) / 5.0
		pad.sphere(Vector3(-0.07 + cos(angle) * 0.022, 0.025, 0.05 + sin(angle) * 0.022), Vector3(0.018, 0.012, 0.018), 6, 3)
	pad.color = Style.BUTTER
	pad.sphere(Vector3(-0.07, 0.032, 0.05), Vector3.ONE * 0.012, 6, 3)
	_part(root, "Pad", pad)
	return root


# --- Dragonfly -------------------------------------------------------------------

## A teal dragonfly along +X: a long thin tail, a round head with big eyes,
## and four glassy wings (one mesh, Wings) that buzz.
func _build_dragonfly() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	body.color = Color("3a9b9a")
	body.capsule(Vector3(-0.2, 0.0, 0.0), Vector3(0.02, 0.0, 0.0), 0.012, 0.02, 8, 2)
	body.sphere(Vector3(0.04, 0.0, 0.0), Vector3(0.035, 0.03, 0.03), 8, 4)
	body.color = Color("2f6f7a")
	for z: float in [-0.022, 0.022]:
		body.sphere(Vector3(0.075, 0.01, z), Vector3.ONE * 0.022, 8, 4)
	_part(root, "Body", body)
	var wings := SoftMesh.new()
	wings.select_surface(MaterialBuilder.SURFACE_GLASS)
	wings.color = Color("eaf6f8")
	for x: float in [0.02, -0.035]:
		for side: float in [-1.0, 1.0]:
			wings.rounded_slab(Vector3(0.045, 0.004, 0.16), Vector3(x, 0.025, 0.09 * side), 0.002)
	_part(root, "Wings", wings)
	return root


# --- Bottle ----------------------------------------------------------------------

## A green glass bottle lying on its side along X, cork at +X, with a rolled
## note inside. It floats with the waterline at y = 0.
func _build_bottle() -> Node3D:
	var root := Node3D.new()
	var bottle := SoftMesh.new()
	var lying := Basis(Vector3.BACK, deg_to_rad(-90.0))
	bottle.color = Style.FLOUR
	bottle.cylinder(Vector3(-0.07, 0.0, 0.0), Vector3(0.05, 0.0, 0.0), 0.02, -1.0, 10)
	bottle.color = Style.PINE
	bottle.cylinder(Vector3(0.16, 0.0, 0.0), Vector3(0.19, 0.0, 0.0), 0.022, 0.024, 10)
	bottle.select_surface(MaterialBuilder.SURFACE_GLASS)
	bottle.color = Color("9fd3a6")
	bottle.lathe(PackedVector2Array([
		Vector2(0.0, -0.1), Vector2(0.05, -0.1), Vector2(0.055, -0.085), Vector2(0.055, 0.05),
		Vector2(0.035, 0.1), Vector2(0.026, 0.13), Vector2(0.028, 0.165), Vector2(0.0, 0.165)]), 14,
		Transform3D(lying, Vector3.ZERO))
	_part(root, "Bottle", bottle)
	return root


# --- Kites and children ---------------------------------------------------------

## A diamond kite facing -X (toward the camera side of the meadow), with two
## sticks and a Tail of bows hanging from its lower tip.
func _build_kite(main: Color, second: Color) -> Node3D:
	var root := Node3D.new()
	var kite := SoftMesh.new()
	kite.color_rule = func(point: Vector3, _base: Color) -> Color:
		return main if (point.y > 0.0) == (point.z > 0.0) else second
	kite.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3.ZERO)
	kite.puffy_outline(PackedVector2Array([Vector2(0.0, 0.3), Vector2(0.2, 0.06), Vector2(0.0, -0.26), Vector2(-0.2, 0.06)]), 0.016)
	kite.color_rule = Callable()
	kite.transform = Transform3D.IDENTITY
	kite.color = Style.PINE
	kite.capsule(Vector3(-0.012, 0.29, 0.0), Vector3(-0.012, -0.25, 0.0), 0.007, -1.0, 6, 2)
	kite.capsule(Vector3(-0.012, 0.06, -0.19), Vector3(-0.012, 0.06, 0.19), 0.007, -1.0, 6, 2)
	_part(root, "Kite", kite)
	var tail := SoftMesh.new()
	tail.color = Style.PINE.lightened(0.3)
	tail.capsule(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.42, 0.0), 0.004, -1.0, 4, 2)
	for bow: int in 3:
		tail.color = main if bow % 2 == 0 else second
		var y := -0.12 - 0.13 * float(bow)
		tail.sphere(Vector3(0.0, y, -0.025), Vector3(0.012, 0.016, 0.03), 6, 3)
		tail.sphere(Vector3(0.0, y, 0.025), Vector3(0.012, 0.016, 0.03), 6, 3)
	_part(root, "Tail", tail, Vector3(0.0, -0.26, 0.0))
	return root


## A child, 0.62 m, chibi like the grown-ups (guide 3) and facing +X. Both
## legs (LegL, LegR) and the free left arm (ArmL) pivot at the hips/shoulder
## for a walking/jogging stride, while the right Arm (on -Z) is raised to hold
## a kite string.
func _build_kid(shirt: Color, shorts: Color, skin: Color) -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	body.color = shorts
	body.sphere(Vector3(0.0, 0.2, 0.0), Vector3(0.085, 0.06, 0.1), 10, 5)
	body.color = shirt
	body.capsule(Vector3(0.0, 0.22, 0.0), Vector3(0.0, 0.33, 0.0), 0.09, 0.08, 10, 3)
	body.color = skin
	body.sphere(Vector3(0.0, 0.47, 0.0), Vector3(0.13, 0.125, 0.125), 12, 6)
	body.color = HAIR
	body.sphere(Vector3(-0.02, 0.52, 0.0), Vector3(0.125, 0.09, 0.13), 12, 5)
	body.color = DARK
	for z: float in [-0.045, 0.045]:
		body.sphere(Vector3(0.115, 0.465, z), Vector3(0.012, 0.018, 0.012), 6, 3)
	body.color = Style.BLUSH
	for z: float in [-0.07, 0.07]:
		body.sphere(Vector3(0.105, 0.43, z), Vector3(0.008, 0.012, 0.02), 6, 3)
	_part(root, "Body", body)
	for side: Array in [["LegL", 0.045], ["LegR", -0.045]]:
		var leg := SoftMesh.new()
		leg.color = shorts
		leg.sphere(Vector3.ZERO, Vector3(0.042, 0.036, 0.042), 8, 4)
		leg.color = skin
		leg.capsule(Vector3.ZERO, Vector3(0.0, -0.14, 0.0), 0.033, 0.03, 8, 2)
		leg.color = DARK
		leg.sphere(Vector3(0.015, -0.145, 0.0), Vector3(0.045, 0.026, 0.035), 8, 3)
		_part(root, side[0], leg, Vector3(0.0, 0.17, float(side[1])))
	var arm_l := SoftMesh.new()
	arm_l.color = shirt
	arm_l.capsule(Vector3.ZERO, Vector3(0.02, -0.09, 0.03), 0.028, 0.026, 6, 2)
	arm_l.color = skin
	arm_l.sphere(Vector3(0.02, -0.11, 0.035), Vector3.ONE * 0.03, 6, 3)
	_part(root, "ArmL", arm_l, Vector3(0.0, 0.31, 0.09))
	var arm := SoftMesh.new()
	arm.color = shirt
	arm.capsule(Vector3.ZERO, Vector3(0.03, 0.06, -0.03), 0.028, 0.026, 6, 2)
	arm.color = skin
	arm.capsule(Vector3(0.03, 0.06, -0.03), Vector3(0.06, 0.16, -0.04), 0.024, 0.022, 6, 2)
	arm.sphere(Vector3(0.065, 0.18, -0.04), Vector3.ONE * 0.03, 6, 3)
	_part(root, "Arm", arm, Vector3(0.0, 0.31, -0.09))
	root.add_child(Kit.character_shadow(0.15))
	return root


## A neighbour on Darto's motorbike model, seated: hips at the origin, which
## the scene puts on the seat; facing +X like the bike.
func _build_rider() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	var shirt := Color("c9785a")
	var trousers := Color("5d6b7a")
	body.color = trousers
	for z: float in [-0.06, 0.06]:
		body.capsule(Vector3(0.0, 0.0, z), Vector3(0.16, 0.0, z * 1.3), 0.045, 0.04, 8, 2)
		body.capsule(Vector3(0.16, 0.0, z * 1.3), Vector3(0.2, -0.16, z * 1.4), 0.04, 0.036, 8, 2)
		body.color = DARK
		body.sphere(Vector3(0.23, -0.18, z * 1.4), Vector3(0.05, 0.028, 0.035), 8, 3)
		body.color = trousers
	body.color = shirt
	body.capsule(Vector3(-0.02, 0.04, 0.0), Vector3(0.02, 0.24, 0.0), 0.1, 0.09, 10, 3)
	for z: float in [-0.1, 0.1]:
		body.capsule(Vector3(0.02, 0.22, z), Vector3(0.22, 0.12, z * 1.6), 0.03, 0.026, 6, 2)
		body.color = SKIN_DARK
		body.sphere(Vector3(0.25, 0.11, z * 1.6), Vector3.ONE * 0.03, 6, 3)
		body.color = shirt
	body.color = SKIN_DARK
	body.sphere(Vector3(0.03, 0.38, 0.0), Vector3(0.12, 0.115, 0.115), 12, 6)
	body.color = DARK
	for z: float in [-0.04, 0.04]:
		body.sphere(Vector3(0.14, 0.38, z), Vector3(0.011, 0.016, 0.011), 6, 3)
	body.color = Color("e0b04a")
	body.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.125, 0.0), Vector2(0.13, 0.04), Vector2(0.1, 0.1), Vector2(0.05, 0.13), Vector2(0.0, 0.138)]), 14,
		Transform3D(Basis.IDENTITY, Vector3(0.02, 0.4, 0.0)))
	_part(root, "Body", body)
	return root


# --- Ducks, the cat and the debt collector (revision 6.12) ---------------------

## A swimming duck along +X, waterline at y = 0: a round body, a raised head
## and an orange bill. The ducklings are the same bird, smaller and yellow.
func _build_duck(feathers: Color, size: float) -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	body.color = feathers
	body.sphere(Vector3(0.0, 0.03, 0.0) * size, Vector3(0.14, 0.075, 0.095) * size, 12, 6)
	body.sphere(Vector3(-0.12, 0.07, 0.0) * size, Vector3(0.05, 0.035, 0.05) * size, 8, 4)
	body.capsule(Vector3(0.08, 0.06, 0.0) * size, Vector3(0.11, 0.15, 0.0) * size, 0.04 * size, 0.038 * size, 8, 2)
	body.sphere(Vector3(0.12, 0.19, 0.0) * size, Vector3(0.06, 0.058, 0.055) * size, 10, 5)
	body.color = Color("f0973f")
	body.sphere(Vector3(0.185, 0.18, 0.0) * size, Vector3(0.045, 0.014, 0.03) * size, 8, 3)
	body.color = DARK
	for z: float in [-0.035, 0.035]:
		body.sphere(Vector3(0.155, 0.205, z) * size, Vector3.ONE * 0.01 * size, 6, 3)
	body.color = feathers.darkened(0.08)
	for z: float in [-0.07, 0.07]:
		body.sphere(Vector3(-0.01, 0.055, z) * size, Vector3(0.09, 0.035, 0.03) * size, 8, 3)
	_part(root, "Body", body)
	return root


## An orange village cat ("kucing oren") facing +X: round body, big head,
## pointed ears, striped back, and a Tail on its own that swishes.
func _build_cat() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	var orange := Color("e8964a")
	var stripe := Color("c9743a")
	body.color_rule = func(point: Vector3, base: Color) -> Color:
		return stripe if point.y > 0.13 and sin(point.x * 70.0) > 0.45 else base
	body.color = orange
	body.capsule(Vector3(-0.1, 0.12, 0.0), Vector3(0.08, 0.12, 0.0), 0.075, 0.07, 10, 3)
	body.color_rule = Callable()
	for x: float in [-0.08, 0.07]:
		for z: float in [-0.045, 0.045]:
			body.capsule(Vector3(x, 0.1, z), Vector3(x, 0.015, z), 0.025, 0.022, 6, 2)
			body.color = Style.FLOUR
			body.sphere(Vector3(x + 0.008, 0.012, z), Vector3(0.026, 0.014, 0.022), 6, 3)
			body.color = orange
	body.sphere(Vector3(0.14, 0.2, 0.0), Vector3(0.085, 0.078, 0.09), 12, 6)
	body.color = Style.FLOUR
	body.sphere(Vector3(0.205, 0.18, 0.0), Vector3(0.035, 0.03, 0.045), 8, 4)
	body.color = orange
	for z: float in [-0.05, 0.05]:
		body.cone(Vector3(0.13, 0.25, z), Vector3(0.13, 0.32, z * 1.2), 0.03, 6)
	body.color = DARK
	for z: float in [-0.032, 0.032]:
		# Half-closed eyes: the look that judges.
		body.rounded_slab(Vector3(0.008, 0.008, 0.026), Vector3(0.21, 0.215, z), 0.003)
	body.color = Style.STRAWBERRY
	body.sphere(Vector3(0.235, 0.19, 0.0), Vector3(0.01, 0.008, 0.012), 6, 3)
	_part(root, "Body", body)
	var tail := SoftMesh.new()
	tail.color = orange
	tail.capsule(Vector3.ZERO, Vector3(-0.08, 0.1, 0.0), 0.02, 0.018, 6, 2)
	tail.capsule(Vector3(-0.08, 0.1, 0.0), Vector3(-0.07, 0.2, 0.0), 0.018, 0.016, 6, 2)
	tail.color = stripe
	tail.sphere(Vector3(-0.07, 0.205, 0.0), Vector3.ONE * 0.02, 6, 3)
	_part(root, "Tail", tail, Vector3(-0.17, 0.14, 0.0))
	root.add_child(Kit.character_shadow(0.13))
	return root


## CepatCash's debt collector, seated on the white NMAX maxi-scooter (hips at
## the origin, facing +X): a bright green jacket, matching cap, and a megaphone
## raised to the mouth in the left hand.
func _build_collector() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	var jacket := Color("3d9b4a")
	var jacket_trim := Color("2b7838")
	var trousers := Color("343c46")
	body.color = trousers
	for z: float in [-0.06, 0.06]:
		body.capsule(Vector3(0.0, 0.0, z), Vector3(0.17, -0.01, z * 1.45), 0.045, 0.04, 8, 2)
		body.capsule(Vector3(0.17, -0.01, z * 1.45), Vector3(0.22, -0.17, z * 1.5), 0.04, 0.036, 8, 2)
		body.color = DARK
		body.sphere(Vector3(0.25, -0.19, z * 1.5), Vector3(0.05, 0.028, 0.035), 8, 3)
		body.color = trousers
	body.color = jacket
	body.capsule(Vector3(-0.02, 0.04, 0.0), Vector3(0.02, 0.24, 0.0), 0.105, 0.095, 10, 3)
	body.color = jacket_trim
	body.capsule(Vector3(0.0, 0.23, -0.04), Vector3(0.0, 0.23, 0.04), 0.055, -1.0, 8, 2)
	body.color = jacket
	body.capsule(Vector3(0.02, 0.22, 0.1), Vector3(0.24, 0.11, 0.16), 0.032, 0.028, 6, 2)
	body.color = SKIN
	body.sphere(Vector3(0.27, 0.10, 0.16), Vector3.ONE * 0.03, 6, 3)
	body.color = jacket
	body.capsule(Vector3(0.02, 0.22, -0.1), Vector3(0.12, 0.3, -0.06), 0.032, 0.028, 6, 2)
	body.color = SKIN
	body.sphere(Vector3(0.13, 0.32, -0.05), Vector3.ONE * 0.03, 6, 3)
	body.sphere(Vector3(0.03, 0.38, 0.0), Vector3(0.12, 0.115, 0.115), 12, 6)
	body.color = DARK
	for z: float in [-0.04, 0.04]:
		body.sphere(Vector3(0.14, 0.39, z), Vector3(0.011, 0.016, 0.011), 6, 3)
	body.color = jacket_trim
	body.sphere(Vector3(0.02, 0.45, 0.0), Vector3(0.12, 0.06, 0.12), 12, 4)
	body.rounded_slab(Vector3(0.1, 0.015, 0.14), Vector3(0.12, 0.43, 0.0), 0.006)
	body.color = Style.BUTTER
	body.cone(Vector3(0.15, 0.35, -0.03), Vector3(0.3, 0.37, -0.03), 0.06, 10)
	body.color = DARK
	body.capsule(Vector3(0.12, 0.34, -0.03), Vector3(0.16, 0.35, -0.03), 0.018, -1.0, 6, 2)
	_part(root, "Body", body)
	return root


## A chunky pearl-white NMAX-style maxi-scooter facing +X: fat tyres, bulky
## white front fairing with tall smoked windshield and twin LED headlights,
## wide floorboard with centre tunnel, plump white rear body with silver
## boomerang side trim, stepped black two-tier seat and upswept muffler.
func _build_nmax() -> Node3D:
	var root := Node3D.new()
	var builder := SoftMesh.new()
	builder.select_surface(MaterialBuilder.SURFACE_SOLID)
	var white := Color("f7f5f0")
	var dark := Color("33373d")
	var visor := Color("20252b")
	var silver := Color("bfc5cc")
	var rim := Color("555c64")
	var led_front := Color("eaf7ff")

	# Fat 13-inch maxi-scooter tyres and alloy hubs.
	for x: float in [-0.34, 0.34]:
		builder.color = dark
		builder.torus(Vector3(x, 0.135, 0.0), Vector3(0.0, 0.0, 1.0), 0.095, 0.044, 16, 8)
		builder.select_surface(MaterialBuilder.SURFACE_METAL)
		builder.color = rim
		builder.cylinder(Vector3(x, 0.135, -0.036), Vector3(x, 0.135, 0.036), 0.066, -1.0, 12)
		builder.select_surface(MaterialBuilder.SURFACE_SOLID)

	# White front mudguard and chunky aerodynamic NMAX front cowl.
	builder.color = white
	builder.torus(Vector3(0.34, 0.135, 0.0), Vector3(0.0, 0.0, 1.0), 0.155, 0.028, 12, 6, -PI * 0.92, -PI * 0.18)
	builder.rounded_slab(Vector3(0.24, 0.25, 0.24), Vector3(0.27, 0.34, 0.0), 0.055)
	builder.rounded_slab(Vector3(0.20, 0.14, 0.22), Vector3(0.32, 0.43, 0.0), 0.045)
	for z: float in [-0.11, 0.11]:
		builder.capsule(Vector3(0.32, 0.38, z), Vector3(0.14, 0.22, z * 1.15), 0.055, 0.048, 8, 2)

	# Twin angled LED headlights and dark nose grille.
	builder.color = led_front
	for z: float in [-0.065, 0.065]:
		builder.rounded_slab(Vector3(0.05, 0.044, 0.075), Vector3(0.41, 0.38, z), 0.015)
	builder.color = dark
	builder.rounded_slab(Vector3(0.04, 0.08, 0.09), Vector3(0.39, 0.43, 0.0), 0.015)

	# Tall swept-back dark smoked windshield (signature NMAX silhouette).
	builder.color = visor
	builder.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(30.0)), Vector3(0.28, 0.56, 0.0))
	builder.rounded_slab(Vector3(0.024, 0.22, 0.20), Vector3.ZERO, 0.01)
	builder.transform = Transform3D.IDENTITY

	# Wide maxi-scooter floorboard, lower white side skirts, and centre tunnel.
	builder.color = dark
	builder.rounded_slab(Vector3(0.36, 0.06, 0.30), Vector3(0.03, 0.17, 0.0), 0.025)
	builder.rounded_slab(Vector3(0.28, 0.11, 0.11), Vector3(0.04, 0.25, 0.0), 0.04)
	builder.color = white
	for z: float in [-0.145, 0.145]:
		builder.rounded_slab(Vector3(0.40, 0.075, 0.045), Vector3(0.01, 0.18, z), 0.02)

	# Plump white rear fairing ("bodi gambot") and tapered tail cowl.
	builder.rounded_slab(Vector3(0.48, 0.17, 0.26), Vector3(-0.22, 0.31, 0.0), 0.065)
	builder.rounded_slab(Vector3(0.22, 0.12, 0.21), Vector3(-0.40, 0.35, 0.0), 0.045)

	# Iconic silver boomerang trim along both flanks.
	builder.select_surface(MaterialBuilder.SURFACE_METAL)
	builder.color = silver
	for z: float in [-0.132, 0.132]:
		builder.capsule(Vector3(0.06, 0.25, z), Vector3(-0.10, 0.35, z), 0.022, 0.02, 6, 2)
		builder.capsule(Vector3(-0.10, 0.35, z), Vector3(-0.34, 0.34, z), 0.02, 0.018, 6, 2)
	# Rear metallic grab bar (behel) and front fork tubes.
	builder.torus(Vector3(-0.41, 0.425, 0.0), Vector3.UP, 0.095, 0.015, 12, 6, PI * 0.55, PI * 1.45)
	for z: float in [-0.048, 0.048]:
		builder.capsule(Vector3(0.34, 0.135, z), Vector3(0.24, 0.45, z), 0.014, -1.0, 6, 2)
	# Twin rear shocks and covered handlebars.
	for z: float in [-0.10, 0.10]:
		builder.capsule(Vector3(-0.33, 0.16, z), Vector3(-0.27, 0.31, z), 0.016, -1.0, 6, 2)
	builder.capsule(Vector3(0.18, 0.50, -0.18), Vector3(0.18, 0.50, 0.18), 0.015, -1.0, 6, 2)
	builder.select_surface(MaterialBuilder.SURFACE_SOLID)

	# Two-tier stepped black NMAX seat, dashboard pod, grips, and mirrors.
	builder.color = dark
	builder.rounded_slab(Vector3(0.26, 0.07, 0.21), Vector3(-0.13, 0.40, 0.0), 0.03)
	builder.rounded_slab(Vector3(0.24, 0.085, 0.20), Vector3(-0.33, 0.435, 0.0), 0.032)
	builder.rounded_slab(Vector3(0.08, 0.05, 0.11), Vector3(0.20, 0.51, 0.0), 0.02)
	for z: float in [-0.19, 0.19]:
		builder.capsule(Vector3(0.18, 0.50, z * 0.78), Vector3(0.18, 0.50, z), 0.019, -1.0, 6, 2)
	for z: float in [-0.14, 0.14]:
		builder.capsule(Vector3(0.19, 0.51, z), Vector3(0.19, 0.61, z * 1.25), 0.008, -1.0, 5, 2)
		builder.rounded_slab(Vector3(0.025, 0.035, 0.055), Vector3(0.19, 0.62, z * 1.3), 0.008)

	# Chunky upswept matte-black muffler with silver heat shield on +Z side.
	builder.capsule(Vector3(-0.14, 0.15, 0.125), Vector3(-0.43, 0.23, 0.135), 0.036, 0.044, 8, 2)
	builder.select_surface(MaterialBuilder.SURFACE_METAL)
	builder.color = silver
	builder.capsule(Vector3(-0.20, 0.175, 0.16), Vector3(-0.39, 0.225, 0.168), 0.018, 0.02, 6, 2)
	builder.select_surface(MaterialBuilder.SURFACE_SOLID)

	# Wide red LED taillight.
	builder.color = FADED_RED
	builder.rounded_slab(Vector3(0.03, 0.055, 0.15), Vector3(-0.49, 0.36, 0.0), 0.015)

	root.add_child(Kit.bake("Mesh", builder))
	root.add_child(Kit.furniture_shadow(Vector2(0.92, 0.38)))
	return root


# --- Dermaga Mawar ocean & pier props -----------------------------------------

## A colourful wooden Indonesian coastal fishing boat (perahu) facing +X with
## waterline at y = 0, a small blue sun canopy, coiled net and a waving
## fisherman in a conical straw hat (WaveArm pivots at his shoulder).
func _build_boat() -> Node3D:
	var root := Node3D.new()
	var boat := SoftMesh.new()
	var hull_wood := Color("c8935c")
	var hull_dark := Color("8b5e38")
	var stripe_blue := Color("4382b8")
	var stripe_cream := CREAM
	var canopy_blue := Color("3b73a8")

	# Curved hull + bow/stern prow tips + colourful coastal stripe.
	boat.color = hull_wood
	boat.sphere(Vector3(0.0, 0.08, 0.0), Vector3(0.76, 0.15, 0.28), 16, 6)
	boat.cone(Vector3(0.55, 0.15, 0.0), Vector3(0.92, 0.30, 0.0), 0.075, 8)
	boat.cone(Vector3(-0.56, 0.14, 0.0), Vector3(-0.84, 0.24, 0.0), 0.07, 8)
	boat.color = stripe_blue
	boat.sphere(Vector3(0.0, 0.145, 0.0), Vector3(0.73, 0.052, 0.288), 16, 4)
	boat.color = stripe_cream
	boat.sphere(Vector3(0.0, 0.18, 0.0), Vector3(0.70, 0.022, 0.285), 14, 4)

	# Inner deck planks, cross thwarts, fishing net bundle and outboard tiller.
	boat.color = hull_dark
	boat.rounded_slab(Vector3(1.16, 0.035, 0.42), Vector3(0.0, 0.175, 0.0), 0.014)
	boat.color = hull_wood.lightened(0.08)
	for x: float in [-0.26, 0.22]:
		boat.rounded_slab(Vector3(0.11, 0.035, 0.46), Vector3(x, 0.22, 0.0), 0.012)
	boat.color = Color("5a7d6c")
	boat.sphere(Vector3(0.36, 0.26, 0.06), Vector3(0.12, 0.07, 0.12), 10, 4)
	boat.color = DARK
	boat.rounded_slab(Vector3(0.12, 0.16, 0.09), Vector3(-0.74, 0.18, 0.0), 0.025)
	boat.capsule(Vector3(-0.72, 0.22, 0.0), Vector3(-0.46, 0.28, 0.05), 0.014, -1.0, 6, 2)

	# Bamboo sun-canopy posts and tarp roof over the rear bench (clears straw hat).
	boat.color = Style.PINE
	for x: float in [-0.46, 0.02]:
		for z: float in [-0.20, 0.20]:
			boat.capsule(Vector3(x, 0.20, z), Vector3(x, 0.84, z), 0.014, -1.0, 6, 2)
	boat.color = canopy_blue
	boat.rounded_slab(Vector3(0.58, 0.04, 0.50), Vector3(-0.22, 0.86, 0.0), 0.016)
	boat.color = FADED_RED
	boat.capsule(Vector3(0.76, 0.24, 0.0), Vector3(0.76, 0.52, 0.0), 0.01, -1.0, 5, 2)
	boat.rounded_slab(Vector3(0.14, 0.08, 0.012), Vector3(0.69, 0.47, 0.0), 0.005)

	# Fisherman seated on the front-middle thwart in yellow shirt & conical straw hat.
	var shirt := Color("e8b243")
	boat.color = Color("475d78")
	boat.sphere(Vector3(-0.18, 0.25, 0.0), Vector3(0.10, 0.055, 0.12), 8, 4)
	boat.color = shirt
	boat.capsule(Vector3(-0.18, 0.27, 0.0), Vector3(-0.16, 0.45, 0.0), 0.095, 0.085, 10, 3)
	boat.capsule(Vector3(-0.16, 0.43, 0.09), Vector3(-0.36, 0.31, 0.08), 0.028, 0.024, 6, 2)
	boat.color = SKIN_DARK
	boat.sphere(Vector3(-0.38, 0.30, 0.08), Vector3.ONE * 0.028, 6, 3)
	boat.sphere(Vector3(-0.14, 0.57, 0.0), Vector3(0.105, 0.10, 0.10), 10, 5)
	boat.color = DARK
	for z: float in [-0.035, 0.035]:
		boat.sphere(Vector3(-0.045, 0.57, z), Vector3.ONE * 0.011, 6, 3)
	# Wide conical woven straw hat (caping).
	boat.color = Color("e3c57c")
	boat.cone(Vector3(-0.14, 0.63, 0.0), Vector3(-0.14, 0.77, 0.0), 0.21, 12)
	_part(root, "Boat", boat)

	# Animated waving right arm (on -Z, facing the pier / camera side).
	var arm := SoftMesh.new()
	arm.color = shirt
	arm.capsule(Vector3.ZERO, Vector3(0.02, 0.09, -0.04), 0.028, 0.025, 6, 2)
	arm.color = SKIN_DARK
	arm.capsule(Vector3(0.02, 0.09, -0.04), Vector3(0.04, 0.19, -0.06), 0.024, 0.022, 6, 2)
	arm.sphere(Vector3(0.045, 0.21, -0.06), Vector3.ONE * 0.03, 6, 3)
	_part(root, "WaveArm", arm, Vector3(-0.16, 0.43, -0.09))
	return root


## A chunky playful ocean dolphin facing +X, with curved dorsal fin, twin side
## flippers and a separate Tail fluke that wags during leaps.
func _build_dolphin() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	var blue := Color("568bb5")
	var belly := Color("e6eff5")
	var fin := Color("437299")

	body.color = blue
	body.sphere(Vector3(0.02, 0.02, 0.0), Vector3(0.28, 0.115, 0.105), 14, 6)
	body.capsule(Vector3(-0.14, 0.01, 0.0), Vector3(-0.34, -0.01, 0.0), 0.09, 0.042, 10, 3)
	# Rounded forehead melon + cute bottlenose snout.
	body.sphere(Vector3(0.22, 0.035, 0.0), Vector3(0.10, 0.085, 0.08), 10, 5)
	body.capsule(Vector3(0.27, 0.005, 0.0), Vector3(0.41, -0.01, 0.0), 0.042, 0.024, 8, 2)
	# Cream-white belly.
	body.color = belly
	body.sphere(Vector3(0.06, -0.045, 0.0), Vector3(0.22, 0.062, 0.08), 12, 5)
	# Eyes & soft blush cheeks.
	body.color = DARK
	for z: float in [-0.072, 0.072]:
		body.sphere(Vector3(0.26, 0.045, z), Vector3.ONE * 0.015, 6, 3)
	body.color = Style.BLUSH
	for z: float in [-0.07, 0.07]:
		body.sphere(Vector3(0.24, 0.015, z), Vector3(0.014, 0.01, 0.018), 6, 3)
	# Curved dorsal fin + twin side flippers.
	body.color = fin
	body.puffy_outline(PackedVector2Array([
		Vector2(-0.08, 0.09), Vector2(0.05, 0.10), Vector2(-0.02, 0.24), Vector2(-0.13, 0.21)
	]), 0.018)
	for side: float in [-1.0, 1.0]:
		body.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(72.0 * side)) * Basis(Vector3.UP, deg_to_rad(-18.0 * side)), Vector3(0.08, -0.02, 0.085 * side))
		body.puffy_outline(PackedVector2Array([
			Vector2(0.05, 0.0), Vector2(0.02, 0.12), Vector2(-0.06, 0.15), Vector2(-0.07, 0.03)
		]), 0.014)
	body.transform = Transform3D.IDENTITY
	_part(root, "Body", body)

	var tail := SoftMesh.new()
	tail.color = fin
	tail.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3.ZERO)
	tail.puffy_outline(PackedVector2Array([
		Vector2(0.02, 0.0), Vector2(-0.06, 0.15), Vector2(-0.13, 0.12),
		Vector2(-0.07, 0.0), Vector2(-0.13, -0.12), Vector2(-0.06, -0.15)
	]), 0.016)
	_part(root, "Tail", tail, Vector3(-0.34, -0.01, 0.0))
	return root


## A plump crimson-orange pier crab facing +X: wide rounded shell, tall cute
## eyestalks, animated scuttling legs (LegsL/LegsR) and two oversized snapping
## pincers (ClawL/ClawR).
func _build_crab() -> Node3D:
	var root := Node3D.new()
	var red := Color("dc5540")
	var orange := Color("f08a5d")
	var claw_tip := Color("f7e4c6")

	var body := SoftMesh.new()
	body.color = red
	body.sphere(Vector3(0.0, 0.09, 0.0), Vector3(0.11, 0.068, 0.145), 14, 6)
	body.color = orange
	body.sphere(Vector3(0.01, 0.058, 0.0), Vector3(0.095, 0.042, 0.125), 10, 4)
	# Tall playful eyestalks with cream eyes and dark pupils.
	for z: float in [-0.048, 0.048]:
		body.color = red
		body.capsule(Vector3(0.07, 0.135, z), Vector3(0.085, 0.21, z * 1.1), 0.014, 0.012, 6, 2)
		body.color = CREAM
		body.sphere(Vector3(0.09, 0.22, z * 1.1), Vector3.ONE * 0.028, 8, 4)
		body.color = DARK
		body.sphere(Vector3(0.112, 0.222, z * 1.1), Vector3.ONE * 0.014, 6, 3)
	_part(root, "Body", body)

	# Side legs (left = -Z, right = +Z) so they wiggle as the crab scuttles.
	for side: Array in [["LegsL", -1.0], ["LegsR", 1.0]]:
		var legs := SoftMesh.new()
		legs.color = orange
		var s: float = float(side[1])
		for x: float in [-0.055, 0.0, 0.05]:
			legs.capsule(Vector3(x, 0.0, 0.0), Vector3(x - 0.01, 0.02, 0.075 * s), 0.015, 0.013, 6, 2)
			legs.capsule(Vector3(x - 0.01, 0.02, 0.075 * s), Vector3(x - 0.015, -0.065, 0.105 * s), 0.013, 0.009, 6, 2)
		_part(root, side[0], legs, Vector3(0.0, 0.07, 0.12 * s))

	# Two oversized snapping pincers raised at the front shoulders.
	for side: Array in [["ClawL", -1.0], ["ClawR", 1.0]]:
		var claw := SoftMesh.new()
		var s: float = float(side[1])
		claw.color = orange
		claw.capsule(Vector3.ZERO, Vector3(0.09, 0.04, 0.04 * s), 0.02, 0.024, 6, 2)
		claw.color = red
		claw.sphere(Vector3(0.13, 0.07, 0.05 * s), Vector3(0.055, 0.048, 0.042), 10, 5)
		# Upper & lower pincer jaws.
		claw.cone(Vector3(0.155, 0.095, 0.045 * s), Vector3(0.225, 0.115, 0.015 * s), 0.022, 6)
		claw.color = claw_tip
		claw.cone(Vector3(0.155, 0.05, 0.05 * s), Vector3(0.215, 0.045, 0.02 * s), 0.018, 6)
		_part(root, side[0], claw, Vector3(0.07, 0.09, 0.11 * s))

	root.add_child(Kit.character_shadow(0.16))
	return root


## A menacing cartoon shark dorsal fin slicing above the waterline (y = 0)
## along +X, with a foamy white wake collar around its base.
func _build_fin() -> Node3D:
	var root := Node3D.new()
	var fin := SoftMesh.new()
	fin.color = Color("465766")
	fin.puffy_outline(PackedVector2Array([
		Vector2(-0.22, -0.04), Vector2(0.20, -0.04), Vector2(0.08, 0.18),
		Vector2(-0.08, 0.36), Vector2(-0.18, 0.34), Vector2(-0.14, 0.18), Vector2(-0.20, 0.12)
	]), 0.036)
	# Subtle lighter sheen strip along leading edge.
	fin.color = Color("647a8c")
	fin.capsule(Vector3(0.14, 0.02, 0.0), Vector3(-0.05, 0.32, 0.0), 0.02, 0.012, 6, 2)
	_part(root, "Fin", fin)

	var foam := SoftMesh.new()
	foam.color = Color("eef7fa")
	foam.sphere(Vector3(0.18, 0.01, 0.0), Vector3(0.08, 0.026, 0.09), 8, 4)
	for side: float in [-1.0, 1.0]:
		foam.capsule(Vector3(0.15, 0.008, 0.05 * side), Vector3(-0.34, 0.005, 0.16 * side), 0.024, 0.012, 6, 2)
	_part(root, "Foam", foam)
	return root


## A translucent glowing ocean jellyfish with a pulsing Bell dome and dangling
## Tentacles that sway in the sea current.
func _build_jellyfish() -> Node3D:
	var root := Node3D.new()
	var bell := SoftMesh.new()
	# Warm glowing inner core visible through the glassy bell.
	bell.color = Color("ffbed2")
	bell.sphere(Vector3(0.0, 0.035, 0.0), Vector3(0.085, 0.06, 0.085), 10, 5)
	bell.color = DARK
	for z: float in [-0.032, 0.032]:
		bell.sphere(Vector3(0.075, 0.04, z), Vector3.ONE * 0.011, 6, 3)
	bell.select_surface(MaterialBuilder.SURFACE_GLASS)
	bell.color = Color("f49ac1")
	bell.lathe(PackedVector2Array([
		Vector2(0.0, 0.135), Vector2(0.08, 0.125), Vector2(0.14, 0.075),
		Vector2(0.155, 0.01), Vector2(0.12, -0.01), Vector2(0.0, 0.01)
	]), 16)
	_part(root, "Bell", bell)

	var tentacles := SoftMesh.new()
	tentacles.color = Color("b6e7f2")
	for index: int in 5:
		var angle := TAU * float(index) / 5.0
		var r := 0.065 if index > 0 else 0.0
		var ox := cos(angle) * r
		var oz := sin(angle) * r
		tentacles.capsule(Vector3(ox, 0.0, oz), Vector3(ox * 1.15 - 0.02, -0.10, oz * 1.15), 0.013, 0.01, 5, 2)
		tentacles.capsule(Vector3(ox * 1.15 - 0.02, -0.10, oz * 1.15), Vector3(ox * 0.9 + 0.02, -0.20, oz * 0.9), 0.01, 0.006, 5, 2)
	_part(root, "Tentacles", tentacles, Vector3(0.0, 0.0, 0.0))
	return root


## A high-visibility red-and-white striped coastal sea buoy with a bright yellow
## flag and a tied-on message capsule, floating with waterline at y = 0.
func _build_buoy() -> Node3D:
	var root := Node3D.new()
	var body := SoftMesh.new()
	var red := Color("e25444")
	var white := Color("faf6ee")

	# Fat striped floating buoy float.
	body.color_rule = func(point: Vector3, _base: Color) -> Color:
		return white if absf(point.y - 0.04) < 0.042 else red
	body.color = red
	body.sphere(Vector3(0.0, 0.04, 0.0), Vector3(0.13, 0.125, 0.13), 14, 6)
	body.color_rule = Callable()
	# Rope collar + waterproof brass-corked glass treasure capsule strapped on the side.
	body.color = Style.CARAMEL.lightened(0.25)
	body.torus(Vector3(0.0, 0.05, 0.0), Vector3.UP, 0.132, 0.015, 14, 5)
	body.color = Style.PINE
	body.capsule(Vector3(0.0, 0.15, 0.0), Vector3(0.0, 0.37, 0.0), 0.012, 0.01, 6, 2)
	body.color = Style.BUTTER
	body.puffy_outline(PackedVector2Array([
		Vector2(0.01, 0.36), Vector2(0.19, 0.31), Vector2(0.01, 0.25)
	]), 0.009)
	# Small rolled note capsule tied on the front.
	body.color = Style.FLOUR
	body.cylinder(Vector3(0.12, 0.04, -0.05), Vector3(0.12, 0.04, 0.05), 0.022, -1.0, 8)
	body.color = Color("d8a040")
	body.cylinder(Vector3(0.12, 0.04, 0.05), Vector3(0.12, 0.04, 0.075), 0.025, -1.0, 8)
	body.select_surface(MaterialBuilder.SURFACE_GLASS)
	body.color = Color("a6e0dc")
	body.capsule(Vector3(0.12, 0.04, -0.07), Vector3(0.12, 0.04, 0.06), 0.036, -1.0, 10, 2)
	_part(root, "Buoy", body)
	return root


## CepatCash collector's pearl-white sporty speedboat facing +X (sea counterpart
## to his white NMAX): bright green racing stripe, smoked wraparound windshield,
## padded cockpit seat (collector mounts at Vector3(-0.08, 0.25, 0.0)) and black
## outboard motor with frothy wake.
func _build_speedboat() -> Node3D:
	var root := Node3D.new()
	var boat := SoftMesh.new()
	var white := Color("f7f5f0")
	var green := Color("3d9b4a")
	var dark := Color("2e343b")
	var visor := Color("1f252b")
	var silver := Color("bfc5cc")

	# Sleek white speedboat hull + tapered nose + green CepatCash flank stripe.
	boat.color = white
	boat.sphere(Vector3(0.02, 0.08, 0.0), Vector3(0.74, 0.14, 0.30), 16, 6)
	boat.cone(Vector3(0.45, 0.12, 0.0), Vector3(0.92, 0.18, 0.0), 0.14, 10)
	boat.rounded_slab(Vector3(0.84, 0.13, 0.50), Vector3(-0.22, 0.16, 0.0), 0.055)
	boat.color = green
	for z: float in [-0.265, 0.265]:
		boat.capsule(Vector3(0.76, 0.16, z * 0.42), Vector3(0.18, 0.17, z), 0.024, 0.03, 6, 2)
		boat.capsule(Vector3(0.18, 0.17, z), Vector3(-0.62, 0.17, z * 0.96), 0.03, 0.026, 6, 2)

	# Dark cockpit floor, padded seat & steering wheel pod.
	boat.color = dark
	boat.rounded_slab(Vector3(0.56, 0.04, 0.38), Vector3(-0.08, 0.18, 0.0), 0.015)
	boat.rounded_slab(Vector3(0.24, 0.075, 0.36), Vector3(-0.14, 0.22, 0.0), 0.025)
	boat.rounded_slab(Vector3(0.08, 0.16, 0.36), Vector3(-0.27, 0.29, 0.0), 0.025)
	boat.rounded_slab(Vector3(0.16, 0.12, 0.34), Vector3(0.20, 0.26, 0.0), 0.03)
	boat.torus(Vector3(0.10, 0.31, 0.08), Vector3(0.85, 0.5, 0.0).normalized(), 0.055, 0.012, 12, 5)

	# Swept-back dark smoked wraparound windshield.
	boat.color = visor
	boat.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(32.0)), Vector3(0.26, 0.36, 0.0))
	boat.rounded_slab(Vector3(0.025, 0.17, 0.42), Vector3.ZERO, 0.012)
	boat.transform = Transform3D.IDENTITY

	# Chrome bow rail and chunky black outboard motor at the stern.
	boat.select_surface(MaterialBuilder.SURFACE_METAL)
	boat.color = silver
	for z: float in [-0.14, 0.14]:
		boat.capsule(Vector3(0.32, 0.25, z * 1.45), Vector3(0.76, 0.23, z * 0.4), 0.011, -1.0, 5, 2)
	boat.select_surface(MaterialBuilder.SURFACE_SOLID)
	boat.color = dark
	boat.rounded_slab(Vector3(0.18, 0.24, 0.14), Vector3(-0.72, 0.24, 0.0), 0.035)
	boat.color = green
	boat.rounded_slab(Vector3(0.19, 0.04, 0.15), Vector3(-0.72, 0.28, 0.0), 0.01)
	boat.color = Color("eef7fa")
	boat.sphere(Vector3(-0.84, 0.03, 0.0), Vector3(0.11, 0.045, 0.12), 8, 4)

	_part(root, "Speedboat", boat)
	return root
