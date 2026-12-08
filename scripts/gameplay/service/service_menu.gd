class_name ServiceMenu
extends Resource
## The menu: every snack and drink the crew can serve (ServiceItem), and what each kind is called.
## The game's menu is assets/service/service_menu.tres (ServiceMenu.main()); add a variety there and drop its model
## in assets/props/ (see the README there).
## Kinds are the coarse groups the rest of the game uses: "food" (snacks) and "water" (drinks). Passenger requests,
## the hands (Carry), sounds and the thought-cloud icons go by kind; the counters and the picker show varieties.

# Declaring Default/Const variables
const MAIN_PATH := "res://assets/service/service_menu.tres" # the game's menu

@export var items: Array[ServiceItem] = [] # every variety, in the order the counters and the picker show them
@export var kind_names: Dictionary = {"food": "snack", "water": "drink"} # kind -> what players call one ("a drink")

# Declaring tracking variables
static var _main: ServiceMenu = null # the game's menu, loaded once


static func main() -> ServiceMenu:
	## This function gives the game's menu (loaded on first use)
	if _main == null:
		_main = load(MAIN_PATH) as ServiceMenu
	return _main


func find(id: String) -> ServiceItem:
	## This function finds a variety by its id (null if there is none)
	# id: like "milk"
	for item in items:
		if item.id == id:
			return item
	return null


func of_kind(kind: String) -> Array[ServiceItem]:
	## This function lists the varieties of one kind, in menu order
	# kind: "food" or "water"
	var found: Array[ServiceItem] = []
	for item in items:
		if item.kind == kind:
			found.append(item)
	return found


func kind_of(id: String) -> String:
	## This function says which kind a variety is ("" for an unknown id)
	# id: like "milk"
	var item = find(id)
	return item.kind if item != null else ""


func name_of(id: String) -> String:
	## This function gives a variety's name as players read it (the id itself if it isn't on the menu)
	# id: like "milk"
	var item = find(id)
	return item.display_name if item != null else id


func kind_name(kind: String) -> String:
	## This function says what players call one of a kind ("snack", "drink"); unknown kinds keep their own name
	# kind: "food" or "water"
	return kind_names.get(kind, kind)
