class_name UpgradeCatalog
extends Resource
## The upgrade catalogue: every Upgrade the lobby's shop sells, in shop order.
## The game's catalogue is assets/upgrades/upgrade_catalog.tres (UpgradeCatalog.main()); add an upgrade there,
## give it an id constant in Upgrade, and make the system it changes ask Wallet.has_upgrade().

# Declaring Default/Const variables
const MAIN_PATH := "res://assets/upgrades/upgrade_catalog.tres" # the game's catalogue

@export var upgrades: Array[Upgrade] = [] # everything for sale, in the order the shop shows it

# Declaring tracking variables
static var _main: UpgradeCatalog = null # the game's catalogue, loaded once


static func main() -> UpgradeCatalog:
	## This function gives the game's catalogue (loaded on first use)
	if _main == null:
		_main = load(MAIN_PATH) as UpgradeCatalog
	return _main


func find(id: String) -> Upgrade:
	## This function finds an upgrade by its id (null if there is none)
	# id: like "pilot"
	for upgrade in upgrades:
		if upgrade.id == id:
			return upgrade
	return null


static func make_visual(id: String) -> PropVisual:
	## This function builds an upgrade's shop model, with its bottom at the origin: assets/props/upgrade_<id>.glb
	## fitted to a small box, or that box in the upgrade's colour until the model exists
	# id: the upgrade, like "pilot" (an unknown id gets a plain white box)
	var upgrade = main().find(id)
	var shown = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	shown.mesh = box
	shown.position.y = box.size.y / 2.0 # meshes are centred, so lifting it onto the origin
	var mat = StandardMaterial3D.new()
	mat.albedo_color = upgrade.color if upgrade != null else Color.WHITE
	shown.material_override = mat
	return PropVisual.wrap("upgrade_%s" % id, shown)
