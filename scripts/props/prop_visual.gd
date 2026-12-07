class_name PropVisual
extends Node3D
## The look of a prop, swappable by dropping in a model: if res://assets/props/<prop_name>.glb exists it is shown,
## and the placeholder children (the primitive meshes the prop had so far) are hidden; otherwise the placeholders stay.
## Visual only: colliders stay on the prop, outside this node, so a new model never changes how the prop plays.
## The names, scale and origin each model should have are in assets/props/README.md.

# Declaring Default/Const variables
const BASE_DIR := "res://assets/props" # where the models live

@export var prop_name: String = "" # the model's file name without .glb ("" = always the placeholder)
@export_dir var base_dir: String = BASE_DIR # where to look for it (tests point it elsewhere)

# Declaring tracking variables
static var _scenes: Dictionary = {} # model path -> its PackedScene, or null when there is no file (cache)
var model: Node3D = null # the model shown in place of the placeholders (null = placeholders)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var scene = find_model(base_dir, prop_name)
	# Guard case for no model yet: the placeholders stay
	if scene == null:
		return

	for child in get_children():
		if child is Node3D:
			child.visible = false
	model = scene.instantiate()
	model.name = "Model"
	add_child(model)


func has_model() -> bool:
	## This function says if a model is shown instead of the placeholders
	return model != null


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
