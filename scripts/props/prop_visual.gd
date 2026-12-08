class_name PropVisual
extends Node3D
## The look of a prop, swappable by dropping in a model: if res://assets/props/<prop_name>.glb exists it is shown,
## and the placeholder children (the primitive meshes the prop had so far) are hidden; otherwise the placeholders stay.
## Visual only: colliders stay on the prop, outside this node, so a new model never changes how the prop plays.
## With `fit` on, the model is scaled (keeping its proportions) to fit inside the placeholder's bounds, with its bottom
## centre on the placeholder's, so a model exported at any size still lines up with the collider.
## The names, scale and origin each model should have are in assets/props/README.md.

# Declaring Default/Const variables
const BASE_DIR := "res://assets/props" # where the models live

@export var prop_name: String = "" # the model's file name without .glb ("" = always the placeholder)
@export_dir var base_dir: String = BASE_DIR # where to look for it (tests point it elsewhere)
@export var fit: bool = true # scale and move the model to fit inside the placeholder (off: shown as exported)

# Declaring tracking variables
static var _scenes: Dictionary = {} # model path -> its PackedScene, or null when there is no file (cache)
var model: Node3D = null # the model shown in place of the placeholders (null = placeholders)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var scene = find_model(base_dir, prop_name)
	# Guard case for no model yet: the placeholders stay
	if scene == null:
		return

	var room = bounds_of(self) # the placeholder's box, measured before it is hidden
	for child in get_children():
		if child is Node3D:
			child.visible = false
	model = scene.instantiate()
	model.name = "Model"
	if fit and room.has_volume():
		model.transform = fit_transform(bounds_of(model), room)
	add_child(model)


func has_model() -> bool:
	## This function says if a model is shown instead of the placeholders
	return model != null


func shown_bounds() -> AABB:
	## This function measures what is shown, in this node's space: the model once it is in, else the placeholders
	# Guard case for no model: the placeholders are what shows
	if model == null:
		return bounds_of(self)
	return model.transform * bounds_of(model)


static func bounds_of(root: Node3D) -> AABB:
	## This function measures the box around every mesh under a node, in that node's own space (works before the node
	## is in the tree; an empty AABB if it has no meshes)
	# root: the node to measure
	var box := AABB()
	var found := false
	var stack: Array = [[root, Transform3D.IDENTITY]] # [node, its transform relative to root]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var to_root: Transform3D = entry[1]
		var mesh := node as MeshInstance3D
		if mesh != null and mesh.mesh != null:
			var part: AABB = to_root * mesh.get_aabb()
			box = part if not found else box.merge(part)
			found = true
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, to_root * (child as Node3D).transform])
	return box


static func fit_transform(model_box: AABB, room: AABB) -> Transform3D:
	## This function gives the transform that scales a model evenly to fit inside a box and stands its bottom centre on
	## the box's bottom centre
	# model_box: the model's bounds as exported
	# room: the box to fit in (the placeholder's bounds)
	# Guard case for a model with no size: left as it is
	if not model_box.has_volume():
		return Transform3D.IDENTITY

	var scale_by = INF # the largest even scale that still fits on every axis
	for axis in 3:
		scale_by = minf(scale_by, room.size[axis] / model_box.size[axis])
	var model_base = Vector3(model_box.get_center().x, model_box.position.y, model_box.get_center().z)
	var room_base = Vector3(room.get_center().x, room.position.y, room.get_center().z)
	return Transform3D(Basis.from_scale(Vector3.ONE * scale_by), room_base - model_base * scale_by)


static func wrap(name_of_prop: String, placeholder: Node3D) -> PropVisual:
	## This function makes a PropVisual around a placeholder built in code (add it to the tree afterwards)
	# name_of_prop: the model's file name without .glb
	# placeholder: what to show until the model exists
	var visual = PropVisual.new()
	visual.prop_name = name_of_prop
	visual.name = "Visual"
	visual.add_child(placeholder)
	return visual


static func find_model(dir: String, name_of_prop: String) -> PackedScene:
	## This function finds a prop's model, once; later calls use the cached answer
	# dir: the folder to look in
	# name_of_prop: the model's file name without .glb
	# returns: the model, or null if there is none
	# Guard case for a prop with no name
	if name_of_prop == "":
		return null

	var path = "%s/%s.glb" % [dir, name_of_prop]
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
		if _scenes[path] == null:
			print_verbose("PropVisual: no model for '%s' yet (%s)" % [name_of_prop, path])
	return _scenes[path]
