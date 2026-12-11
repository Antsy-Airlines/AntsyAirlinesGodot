class_name UpgradeShop
extends Interactable
## The upgrade shop: a counter in the lobby's waiting room. E opens the item picker (ItemPicker) on our computer with
## every upgrade in the catalogue (UpgradeCatalog): its price, or OWNED with a green border once bought, and what it
## does under the grid. The grid stays open while we shop. Clicking an upgrade asks the server to buy it with our own
## money (Wallet); the server checks the range and the money and answers our computer: a bought upgrade's border turns
## green with the flight-success sound, a refused click (not enough money) flashes it red with the task-failed sound.
## The waiting room leaves the tree while the game is on, so the shop only works between flights.
## The counter's front faces its +z.

enum Result { IGNORED, BOUGHT, OWNED, TOO_POOR } # how a purchase went (IGNORED: unknown upgrade, or not at the counter)

# Declaring Default/Const variables
const COUNTER_SIZE := Vector3(1.6, 1.0, 0.6) # width, height, depth (metres)
const COUNTER_COLOR := Color(0.55, 0.4, 0.22) # wood (the placeholder until assets/props/upgrade_shop.glb exists)
const SIGN_HEIGHT := 1.9 # metres above the floor the UPGRADES sign floats
const TITLE := "Upgrade shop" # the picker's heading, before the money
const HINT := "Click to buy" # the line under the grid until something happens (the picker adds how to close it)
const BOUGHT_SOUND := &"flight_success" # a purchase went through (the landing's stinger)
const REFUSED_SOUND := &"request_failed" # a purchase was refused (the task-failed sound)

@export var picker: ItemPicker # our computer's grid (null: no screen, or a test)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = 2.0
	_make_counter()
	if picker != null:
		picker.chosen.connect(_on_picked)


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do at the counter (see Interactable)
	# player: the player asking
	# Guard case for a seated or dead player
	if player.get("seat") != null or Life.is_dead(player):
		return ""
	return "Press E to shop for upgrades"


func interact(id: int) -> void:
	## This function opens the shop on the player's computer (server only; the Interactor checked the range)
	# id: the player who pressed E
	_open_shop.rpc_id(id)


func buy(id: int, upgrade_id: String) -> Result:
	## This function buys an upgrade for a player, if they are at the counter and can afford it (server only)
	# id: the player
	# upgrade_id: what they picked, like "pilot"
	var player = _player(id)
	var upgrade = UpgradeCatalog.main().find(upgrade_id)
	var wallet = Wallet.of(player)

	# Guard case for an unknown upgrade, or a player who is gone or walked off
	if upgrade == null or wallet == null or get_distance(player) > interact_range + Interactor.SERVER_SLACK:
		return Result.IGNORED
	if wallet.owns(upgrade.id):
		return Result.OWNED
	if not wallet.buy(upgrade):
		return Result.TOO_POOR
	return Result.BOUGHT


static func message_for(result: Result, upgrade_id: String) -> String:
	## This function says what happened to a purchase, for the line under the grid
	# result: how it went
	# upgrade_id: the upgrade
	var upgrade = UpgradeCatalog.main().find(upgrade_id)
	var shown = upgrade.display_name if upgrade != null else upgrade_id # its name as players read it
	match result:
		Result.BOUGHT: return "Bought %s!" % shown
		Result.OWNED: return "You already have %s" % shown
		Result.TOO_POOR: return "Not enough money for %s" % shown
	return HINT


func entries_for(wallet: Wallet) -> Array[PickerEntry]:
	## This function builds the picker's cells for a wallet: the price, or OWNED (green, can't be clicked again)
	# wallet: whose money and upgrades to show
	var entries: Array[PickerEntry] = []
	for upgrade in UpgradeCatalog.main().upgrades:
		var owned = wallet.owns(upgrade.id) # bought already
		var entry = PickerEntry.make(upgrade.id, upgrade.display_name, UpgradeCatalog.make_visual.bind(upgrade.id),
				"OWNED" if owned else "$%d" % upgrade.price, not owned, upgrade.description)
		entry.good = owned
		entries.append(entry)
	return entries


@rpc("authority", "call_local", "reliable")
func _open_shop() -> void:
	## This function runs on the computer of a player who pressed E at the counter: it opens the shop
	var wallet = _my_wallet()
	# Guard case for a computer without a picker (no screen: it freed itself), or our player not here
	if not is_instance_valid(picker) or wallet == null:
		return
	picker.open(_title_for(wallet), entries_for(wallet), HINT, true)


func _on_picked(upgrade_id: String) -> void:
	## This function asks the server to buy the upgrade we clicked
	# upgrade_id: the upgrade
	_request_buy.rpc_id(1, upgrade_id)


@rpc("any_peer", "call_local", "reliable")
func _request_buy(upgrade_id: String) -> void:
	## This function runs on the server when a player clicked an upgrade in the shop
	# upgrade_id: the upgrade
	var id = multiplayer.get_remote_sender_id()
	var result = buy(id, upgrade_id)
	# Guard case for a request we ignore (walked off, unknown upgrade)
	if result == Result.IGNORED:
		return
	_set_purchase.rpc_id(id, upgrade_id, result) # after the wallet's own update, so the shop shows the new money


@rpc("authority", "call_local", "reliable")
func _set_purchase(upgrade_id: String, result: int) -> void:
	## This function runs on the buyer's computer with how their click went: green and the success sound, or a red
	## flash and the failed sound, and the shop's money and cells brought up to date
	# upgrade_id: the upgrade clicked
	# result: how it went (Result)
	var bought = result == Result.BOUGHT # true if it went through
	Sfx.play_ui(BOUGHT_SOUND if bought else REFUSED_SOUND)
	var wallet = _my_wallet()
	# Guard case for a shop closed meanwhile, or our player gone
	if not is_instance_valid(picker) or not picker.is_open() or wallet == null:
		return
	picker.refresh(_title_for(wallet), entries_for(wallet), message_for(result, upgrade_id))
	picker.flash(upgrade_id, bought)


func _title_for(wallet: Wallet) -> String:
	## This function gives the shop's heading with our money
	# wallet: our wallet
	return "%s  ·  $%d" % [TITLE, wallet.money]


func _my_wallet() -> Wallet:
	## This function finds our own player's wallet (null if our player isn't here)
	return Wallet.of(_player(multiplayer.get_unique_id()))


func _make_counter() -> void:
	## This function builds the counter (solid on every computer) and the UPGRADES sign over it
	var top = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = COUNTER_SIZE
	top.mesh = box
	top.position.y = COUNTER_SIZE.y / 2.0
	var mat = StandardMaterial3D.new()
	mat.albedo_color = COUNTER_COLOR
	top.material_override = mat
	add_child(PropVisual.wrap("upgrade_shop", top))

	var body = StaticBody3D.new()
	var shape = CollisionShape3D.new()
	var solid = BoxShape3D.new()
	solid.size = COUNTER_SIZE
	shape.shape = solid
	shape.position.y = COUNTER_SIZE.y / 2.0
	body.add_child(shape)
	add_child(body)

	var sign_label = WorldLabel.new()
	sign_label.kind = WorldLabel.Kind.SIGN
	sign_label.text = "UPGRADES"
	sign_label.font_size = 48
	sign_label.pixel_size = 0.006
	sign_label.position = Vector3(0, SIGN_HEIGHT, 0)
	add_child(sign_label)


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
