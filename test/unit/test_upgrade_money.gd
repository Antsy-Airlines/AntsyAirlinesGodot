extends GdUnitTestSuite
## Money and upgrades without a level: pity money per full minute survived, what one player earns from a landing or
## a crash, the upgrade catalogue, and a Wallet earning, buying and refusing what it can't afford or already owns.

# Getting References for the helpers
const Results := preload("res://scripts/gameplay/flight_results.gd") # the formulas and their constants

# Declaring tracking variables
var _wallet: Wallet # a wallet on its own (offline we are the server)


func before_test() -> void:
	_wallet = auto_free(Wallet.new())
	add_child(_wallet)


# ---------------- pity money ----------------

func test_pity_pays_per_full_minute_survived() -> void:
	assert_int(Results.pity_for(0.0)).is_equal(0)
	assert_int(Results.pity_for(59.9)).is_equal(0)
	assert_int(Results.pity_for(60.0)).is_equal(Results.PITY_PER_MINUTE)
	assert_int(Results.pity_for(185.0)).is_equal(3 * Results.PITY_PER_MINUTE)


func test_a_landing_pays_the_crew_payout_and_a_crash_pays_pity() -> void:
	assert_int(Results.earned_for(700, 300.0, true)).is_equal(700)
	assert_int(Results.earned_for(0, 300.0, false)).is_equal(5 * Results.PITY_PER_MINUTE)


# ---------------- the catalogue ----------------

func test_the_catalogue_sells_the_three_upgrades() -> void:
	var catalog = UpgradeCatalog.main()
	var ids = catalog.upgrades.map(func(upgrade): return upgrade.id)
	assert_array(ids).is_equal([Upgrade.ELECTRICIAN, Upgrade.PILOT, Upgrade.BENCHPRESS])
	for upgrade in catalog.upgrades:
		assert_str(upgrade.display_name).is_not_empty()
		assert_str(upgrade.description).is_not_empty()
		assert_int(upgrade.price).is_greater(0)
	assert_object(catalog.find("nope")).is_null()


func test_every_upgrade_has_a_shop_model() -> void:
	for upgrade in UpgradeCatalog.main().upgrades:
		var visual = auto_free(UpgradeCatalog.make_visual(upgrade.id))
		assert_object(visual).is_not_null()


# ---------------- the wallet ----------------

func test_earning_adds_money_and_remembers_the_last_flight() -> void:
	_wallet.earn(120)
	_wallet.earn(80)
	assert_int(_wallet.money).is_equal(200)
	assert_int(_wallet.last_earned).is_equal(80)


func test_buying_takes_the_price_once() -> void:
	var pilot = UpgradeCatalog.main().find(Upgrade.PILOT)
	_wallet.earn(pilot.price + 10)
	assert_bool(_wallet.buy(pilot)).is_true()
	assert_int(_wallet.money).is_equal(10)
	assert_bool(_wallet.owns(Upgrade.PILOT)).is_true()

	# a second time it is already owned
	_wallet.earn(pilot.price)
	assert_bool(_wallet.can_buy(pilot)).is_false()
	assert_bool(_wallet.buy(pilot)).is_false()
	assert_int(_wallet.money).is_equal(10 + pilot.price)


func test_buying_without_enough_money_is_refused() -> void:
	var bench = UpgradeCatalog.main().find(Upgrade.BENCHPRESS)
	_wallet.earn(bench.price - 1)
	assert_bool(_wallet.buy(bench)).is_false()
	assert_bool(_wallet.owns(Upgrade.BENCHPRESS)).is_false()
	assert_int(_wallet.money).is_equal(bench.price - 1)


func test_has_upgrade_is_false_for_anything_without_a_wallet() -> void:
	assert_bool(Wallet.has_upgrade(null, Upgrade.PILOT)).is_false()
	var plain = auto_free(Node.new())
	assert_bool(Wallet.has_upgrade(plain, Upgrade.PILOT)).is_false()
