extends GdUnitTestSuite
## The payout formula and when the crew goes back to the lobby, without a level: cargo value x (rating / 5)
## + fast fix bonus - damage cost, a crash paying nothing, and ready-up or the countdown ending the results.

# Getting References for the helpers
const Results := preload("res://scripts/gameplay/flight_results.gd") # the formula and its constants


# ---------------- the payout ----------------

func test_full_rating_pays_the_whole_cargo_value() -> void:
	assert_int(Results.payout_for(1000, 5.0, 0, 0.0, true)).is_equal(1000)


func test_rating_scales_the_cargo_value() -> void:
	assert_int(Results.payout_for(1000, 2.5, 0, 0.0, true)).is_equal(500)
	assert_int(Results.payout_for(1000, 0.0, 0, 0.0, true)).is_equal(0)


func test_fast_fixes_add_and_damage_takes_away() -> void:
	var bonus = 2 * Results.FAST_FIX_BONUS
	var cost = 30 * Results.DAMAGE_COST
	assert_int(Results.payout_for(1000, 4.0, 2, 30.0, true)).is_equal(800 + bonus - cost)


func test_a_crash_pays_nothing() -> void:
	assert_int(Results.payout_for(1000, 5.0, 3, 0.0, false)).is_equal(0)
	assert_int(Results.payout_for(1000, 5.0, 0, 100.0, false)).is_equal(0)


func test_payout_never_goes_below_zero() -> void:
	assert_int(Results.payout_for(0, 5.0, 0, 100.0, true)).is_equal(0)


# ---------------- going back to the lobby ----------------

func test_waits_while_someone_is_not_ready() -> void:
	assert_bool(Results.should_go_home(1, 3, 10.0)).is_false()


func test_goes_home_once_everyone_is_ready() -> void:
	assert_bool(Results.should_go_home(3, 3, 10.0)).is_true()


func test_goes_home_when_the_countdown_runs_out() -> void:
	assert_bool(Results.should_go_home(0, 3, 0.0)).is_true()
