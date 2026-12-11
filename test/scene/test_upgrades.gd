extends GdUnitTestSuite
## Upgrades in the real airport without a network: Electrician training repairs the box faster, Pro Pilot training
## climbs out of turbulence faster, the 405 Benchpress lifts heavy crates and shuts the emergency door alone (and
## only for its owner), flights paying each player's wallet (payout or pity money), and the lobby's shop counter.
## Offline we are the server, so <system>.interact(id) is what the server runs when player <id> presses E.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const ManagerScript := preload("res://scripts/gameplay/cargo_manager.gd") # the cargo constants

# Declaring Default/Const variables
const AT_KIT := Vector3(0.0, -0.55, 7.2) # plane space: standing by the toolkit
const AT_BOX := Vector3(0.2, -0.55, -11.6) # plane space: standing at the electrical box
const AT_CONTROL := Vector3(-1.6, -0.55, 11.8) # plane space: standing in the cockpit at the altitude control
const AT_DOOR := Vector3(0.3, -0.55, -1.88) # plane space: standing inside by the left wing door
const FACE_OUT := 90.0 # yaw that faces +x

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _give(player: Node, upgrade_id: String) -> void:
	## This function gives a player an upgrade, as if they bought it
	# player: the player
	# upgrade_id: like Upgrade.PILOT
	var wallet = Wallet.of(player)
	var upgrade = UpgradeCatalog.main().find(upgrade_id)
	wallet.earn(upgrade.price)
	assert_bool(wallet.buy(upgrade)).is_true()


func _next_to_heavy(side: float = -1.0) -> Vector3:
	## This function gives a spot beside the first heavy crate
	# side: -1 for its -x side, 1 for its +x side
	return _world.crate("HeavyCrate1").global_position + Vector3(1.5 * side, 0.03, 0)


# ---------------- Electrician training ----------------

func test_electrician_training_repairs_faster() -> void:
	var box = _plane.get_node("ElectricalBox")
	var kit = _plane.get_node("Toolkit")
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	kit.interact(1)
	_world.place(me, _plane.to_global(AT_BOX))
	box.fail()

	# untrained: normal speed
	box.interact(1)
	assert_float(box.repair_rate).is_equal(1.0)
	box.interact(1)

	_give(me, Upgrade.ELECTRICIAN)
	box.interact(1)
	assert_float(box.repair_rate).is_equal(box.trained_speed)

	# twice as fast: 0.4 s of repair work done in about 0.2 s
	box.repair_time = 0.4
	await await_millis(350)
	assert_bool(box.broken).is_false()


# ---------------- Pro Pilot training ----------------

func test_pro_pilot_training_climbs_faster() -> void:
	var rough = _plane.get_node("Turbulence")
	var me = _world.add_player(1, _plane.to_global(AT_CONTROL))
	rough.start()

	rough.interact(1)
	assert_float(rough.climb_rate).is_equal(1.0)
	rough.interact(1)

	_give(me, Upgrade.PILOT)
	rough.interact(1)
	assert_float(rough.climb_rate).is_equal(rough.trained_speed)
	rough.climb_time = 0.4
	await await_millis(350)
	assert_bool(rough.active).is_false()


func test_a_late_joiner_gets_the_trained_rate() -> void:
	var rough = _plane.get_node("Turbulence")
	rough._apply_state(true, 0.5, 3, 2.0)
	assert_float(rough.climb_rate).is_equal(2.0)


# ---------------- 405 Benchpress ----------------

func test_benchpress_shuts_the_emergency_door_alone() -> void:
	var door = _plane.get_node("EmergencyDoor")
	var me = _world.add_player(1, _plane.to_global(AT_DOOR))
	_give(me, Upgrade.BENCHPRESS)
	door.burst_open()
	await await_idle_frame()
	assert_str(door.get_prompt(me)).is_equal("Press E to push the door shut")

	door.interact(1)
	assert_bool(door.active).is_false()


func test_without_benchpress_the_door_still_needs_two() -> void:
	var door = _plane.get_node("EmergencyDoor")
	var me = _world.add_player(1, _plane.to_global(AT_DOOR))
	_give(me, Upgrade.PILOT) # another upgrade doesn't help
	door.burst_open()
	door.interact(1)
	assert_bool(door.active).is_true()
	assert_array(door.pushers).is_equal([1])


func test_benchpress_helper_shuts_it_with_someone_already_pushing() -> void:
	var door = _plane.get_node("EmergencyDoor")
	_world.add_player(1, _plane.to_global(AT_DOOR))
	var strong = _world.add_player(2, _plane.to_global(AT_DOOR + Vector3(0, 0, 0.4)))
	_give(strong, Upgrade.BENCHPRESS)
	door.burst_open()
	door.interact(1)
	assert_bool(door.active).is_true()
	door.interact(2)
	assert_bool(door.active).is_false()


func test_benchpress_lifts_and_loads_a_heavy_crate_alone() -> void:
	var cargo = _world.cargo()
	var me = _world.add_player(1, _next_to_heavy(), FACE_OUT)
	_give(me, Upgrade.BENCHPRESS)
	await await_millis(50)
	assert_str(_world.root.get_node("1/Interactor").prompt).is_equal("Press E to lift")

	cargo.interact(1)
	await await_millis(50)
	var crate = _world.crate("HeavyCrate1")
	assert_bool(crate.is_lifted()).is_true()
	assert_bool(crate.is_solo()).is_true()
	assert_float(me.carry.speed_mul).is_equal(ManagerScript.HEAVY_SPEED)
	# it floats in front of its lone carrier
	assert_float(crate.global_position.distance_to(me.global_position)).is_less(2.0)

	# carried into the plane and put down, it counts once for its carrier
	var loads: Array = []
	cargo.crate_loaded.connect(func(_crate_name, ids): loads.append(ids))
	var zone = _world.airport.get_node("Plane/InsideZone")
	_world.place(me, zone.to_global(Vector3(0, 0.05, 0)) + Vector3(-1.5, 0, 0), FACE_OUT)
	await await_millis(50)
	cargo.interact(1)
	assert_bool(crate.loaded).is_true()
	assert_array(loads).is_equal([[1]])
	assert_str(me.carry.item).is_equal("")


func test_a_strong_player_helps_lift_normally() -> void:
	var cargo = _world.cargo()
	_world.add_player(1, _next_to_heavy(), FACE_OUT)
	var strong = _world.add_player(2, _next_to_heavy(1.0), FACE_OUT)
	_give(strong, Upgrade.BENCHPRESS)
	cargo.interact(1)
	cargo.interact(2)
	var crate = _world.crate("HeavyCrate1")
	assert_int(crate.holder_id).is_equal(1)
	assert_int(crate.helper_id).is_equal(2)
	assert_bool(crate.is_solo()).is_false()


# ---------------- getting paid ----------------

func test_a_landing_pays_every_player_the_crew_payout() -> void:
	var results = _world.airport.get_node("FlightResults")
	var one = _world.add_player(1, Vector3.ZERO)
	var two = _world.add_player(2, Vector3.ZERO)
	results.finish_flight(true)
	var payout: int = results.results.payout
	assert_int(Wallet.of(one).money).is_equal(payout)
	assert_int(Wallet.of(two).money).is_equal(payout)
	assert_int(results.results.crew[0].earned).is_equal(payout)


func test_a_crash_pays_pity_money_for_the_minutes_each_survived() -> void:
	var results = _world.airport.get_node("FlightResults")
	var one = _world.add_player(1, Vector3.ZERO)
	var two = _world.add_player(2, Vector3.ZERO)
	results.survived = {1: 185.0, 2: 59.0}
	results.finish_flight(false)
	assert_int(Wallet.of(one).money).is_equal(3 * FlightResults.PITY_PER_MINUTE)
	assert_int(Wallet.of(two).money).is_equal(0)
	assert_int(Wallet.of(one).last_earned).is_equal(3 * FlightResults.PITY_PER_MINUTE)
	assert_int(results.results.crew[0].survived).is_equal(185)


func test_survival_counts_only_after_takeoff_and_while_alive() -> void:
	var results = _world.airport.get_node("FlightResults")
	var takeoff = _world.airport.get_node("Takeoff")
	_world.add_player(1, Vector3.ZERO)
	var two = _world.add_player(2, Vector3.ZERO)
	await await_millis(100)
	assert_float(results.survived.get(1, 0.0)).is_equal(0.0) # still parked

	takeoff.phase = Takeoff.Phase.FLYING
	Life.of(two).dead = true
	await await_millis(200)
	assert_float(results.survived.get(1, 0.0)).is_greater(0.1)
	assert_float(results.survived.get(2, 0.0)).is_equal(0.0)


# ---------------- the shop counter ----------------

func test_the_shop_sells_what_we_can_afford_once() -> void:
	var shop = UpgradeShop.new()
	_world.root.add_child(shop)
	var me = _world.add_player(1, Vector3(0, 0, 1.2))
	var wallet = Wallet.of(me)
	var pilot = UpgradeCatalog.main().find(Upgrade.PILOT)
	wallet.earn(pilot.price + 10)
	assert_str(shop.get_prompt(me)).is_equal("Press E to shop for upgrades")

	assert_int(shop.buy(1, Upgrade.PILOT)).is_equal(UpgradeShop.Result.BOUGHT)
	assert_int(wallet.money).is_equal(10)
	assert_int(shop.buy(1, Upgrade.PILOT)).is_equal(UpgradeShop.Result.OWNED)
	assert_int(shop.buy(1, Upgrade.BENCHPRESS)).is_equal(UpgradeShop.Result.TOO_POOR)
	assert_int(shop.buy(1, "nope")).is_equal(UpgradeShop.Result.IGNORED)
	assert_str(UpgradeShop.message_for(UpgradeShop.Result.BOUGHT, Upgrade.PILOT)).is_equal("Bought %s!" % pilot.display_name)
	assert_str(UpgradeShop.message_for(UpgradeShop.Result.TOO_POOR, Upgrade.BENCHPRESS)).starts_with("Not enough money")

	# the picker's cells: OWNED, green and not clickable; the rest priced and clickable even when too expensive
	# (a click we can't afford flashes red)
	var entries = shop.entries_for(wallet)
	assert_int(entries.size()).is_equal(3)
	assert_str(entries[1].detail).is_equal("OWNED")
	assert_bool(entries[1].enabled).is_false()
	assert_bool(entries[1].good).is_true()
	assert_str(entries[0].detail).is_equal("$%d" % UpgradeCatalog.main().find(Upgrade.ELECTRICIAN).price)
	assert_bool(entries[0].enabled).is_true()
	assert_bool(entries[0].good).is_false()
	assert_str(entries[0].description).is_not_empty()


func test_the_shop_grid_answers_clicks_green_or_red() -> void:
	var picker: ItemPicker = load("res://scenes/ui/item_picker.tscn").instantiate()
	var shop = UpgradeShop.new()
	shop.picker = picker
	shop.add_child(picker)
	_world.root.add_child(shop)
	var me = _world.add_player(1, Vector3(0, 0, 1.2))
	var pilot = UpgradeCatalog.main().find(Upgrade.PILOT)
	Wallet.of(me).earn(pilot.price)
	shop.interact(1)
	assert_bool(picker.is_open()).is_true()
	var cells = picker.cells()

	# too expensive: stays open, flashes red
	cells[2].pressed.emit()
	assert_bool(picker.is_open()).is_true()
	assert_str(cells[2].theme_type_variation).is_equal("PickerCellBad")
	assert_bool(Wallet.has_upgrade(me, Upgrade.BENCHPRESS)).is_false()

	# affordable: bought, green, OWNED, money down to 0
	cells[1].pressed.emit()
	assert_bool(Wallet.has_upgrade(me, Upgrade.PILOT)).is_true()
	assert_str(cells[1].theme_type_variation).is_equal("PickerCellGood")
	assert_str(cells[1].get_node("%Detail").text).is_equal("OWNED")
	assert_bool(cells[1].disabled).is_true()
	assert_str(picker.get_node("%Title").text).ends_with("$0")
	picker.close()


func test_the_shop_refuses_a_player_who_walked_off() -> void:
	var shop = UpgradeShop.new()
	_world.root.add_child(shop)
	var me = _world.add_player(1, Vector3(0, 0, 20.0))
	Wallet.of(me).earn(1000)
	assert_int(shop.buy(1, Upgrade.PILOT)).is_equal(UpgradeShop.Result.IGNORED)
	assert_bool(Wallet.has_upgrade(me, Upgrade.PILOT)).is_false()


func test_the_lobby_shop_and_room_are_built_in_the_scene() -> void:
	var lobby: Node = auto_free(load("res://scenes/levels/lobby.tscn").instantiate())
	var shop: UpgradeShop = lobby.get_node("LobbyRoom/UpgradeShop")
	assert_object(shop.picker).is_not_null()
	assert_float(shop.interact_range).is_equal(2.0)
	assert_object(shop.get_node("Counter/Collision").shape).is_not_null()
	assert_str(shop.get_node("Sign").text).is_equal("UPGRADES")
	assert_object(lobby.get_node_or_null("LobbyRoom/LobbyEnvironment/Room/TerminalFloor/Collision")).is_not_null()


# ---------------- the upgrades list ----------------

func test_the_hud_lists_our_upgrades_bottom_left() -> void:
	var hud = load("res://scenes/ui/lobby_hud.tscn").instantiate()
	_world.root.add_child(hud)
	var me = _world.add_player(1, Vector3.ZERO)
	await await_idle_frame()
	var panel = hud.get_node("%UpgradesPanel")
	assert_bool(panel.visible).is_false() # nothing owned yet

	_give(me, Upgrade.PILOT)
	_give(me, Upgrade.BENCHPRESS)
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(panel.visible).is_true()
	var names = hud.get_node("%UpgradesList").get_children() \
			.filter(func(label): return not label.is_queued_for_deletion()) \
			.map(func(label): return label.text)
	assert_array(names).is_equal(["Pro Pilot training", "405 Benchpress"])
	hud.queue_free()
