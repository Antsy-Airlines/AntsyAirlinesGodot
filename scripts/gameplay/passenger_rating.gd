class_name PassengerRating
extends Node
## Passenger Rating: how happy the passengers are, out of 5 (the payout is cargo value x rating / 5).
## It starts at 5. A food or water request that runs out costs MISS_COST; one that is served gives a little
## back, more if it was served in the first half of the wait. Handing a passenger the wrong item costs WRONG_COST. Other challenges can call change() later.
## The server owns the number; every computer gets it and shows it in the bar (the RatingHud under this node).

signal rating_changed(value: float, dif: float) # everyone: the new rating and how much it just moved

# Declaring Default/Const variables
const MAX_RATING := 5.0 # a perfect flight
const MISS_COST := 0.5 # lost when a passenger gives up waiting
const SERVED_GAIN := 0.1 # won back for serving them
const FAST_GAIN := 0.2 # won back for serving them in the first half of the wait
const WRONG_COST := 0.25 # lost when a passenger is handed something they didn't ask for

@export var food: FoodService # the food service: its requests move the rating
@export var takeoff: Takeoff # the bar shows from takeoff on

# Declaring tracking variables
var rating: float = MAX_RATING # the passenger rating right now, 0 to 5


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server listens to the requests; everyone else asks for the rating so far
	if multiplayer.is_server():
		if food != null:
			food.request_closed.connect(_on_request_closed)
			food.wrong_item_given.connect(_on_wrong_item)
	else:
		_request_state.rpc_id(1)


static func change_for(served: bool, time_left: float, time_limit: float) -> float:
	## This function says how much a closed request moves the rating
	# served: true if they got what they wanted
	# time_left: seconds that were still left on the wait
	# time_limit: seconds the wait was in total
	if not served:
		return -MISS_COST
	if time_left >= time_limit / 2.0: # fast
		return FAST_GAIN
	return SERVED_GAIN


func change(amount: float) -> void:
	## This function moves the rating up or down, keeping it between 0 and 5 (server only)
	# amount: how much, negative to lower it
	var value = snappedf(clampf(rating + amount, 0.0, MAX_RATING), 0.01)
	# Guard case for no change (already at 5 or at 0)
	if value == rating:
		return
	_set_rating.rpc(value)


func _on_request_closed(served: bool, time_left: float, time_limit: float) -> void:
	## This function moves the rating when a food or water request is served or runs out (server only)
	# served: true if they got what they wanted
	# time_left: seconds that were still left
	# time_limit: seconds the wait was in total
	change(change_for(served, time_left, time_limit))


func _on_wrong_item(_id: int) -> void:
	## This function lowers the rating when a waiting passenger is handed the wrong item (server only)
	# _id: the player who gave it
	change(-WRONG_COST)


@rpc("authority", "call_local", "reliable")
func _set_rating(value: float) -> void:
	## This function runs on everyone when the rating changes
	# value: the new rating
	var dif = value - rating
	rating = value
	rating_changed.emit(rating, dif)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks for the rating
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), rating)


@rpc("authority", "call_remote", "reliable")
func _apply_state(value: float) -> void:
	## This function runs on a client with the server's rating (no flash, it didn't just drop)
	# value: the rating
	rating = value
	rating_changed.emit(rating, 0.0)
