class_name ServiceItem
extends Resource
## One thing the cabin crew can serve: a kind of snack or drink (red chips, milk, ...). The menu
## (ServiceMenu, assets/service/service_menu.tres) lists them all.
## Its model is assets/props/<id>.glb (shown through PropVisual); until that exists a placeholder in `color` stands in.

# Declaring Default/Const variables
@export var id: String = "" # unique name, also the model's file name: "red_chips", "milk", ...
@export_enum("food", "water") var kind: String = "food" # which counter has it and which requests it answers
@export var display_name: String = "" # what players read: "Red Chips", "Milk"
@export var color: Color = Color.WHITE # the placeholder's colour while there is no model
