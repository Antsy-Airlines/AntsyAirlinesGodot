class_name Wallet
extends Node
## Wallet: a player's own money and the upgrades they bought with it. Money comes from flights (FlightResults pays
## everyone the crew payout after a landing, and pity money for the minutes they survived after a crash) and goes
## on upgrades in the lobby's shop (UpgradeShop).
## It lives on the player node, which stays for as long as the player stays in the lobby (every round), so money
## and upgrades last the whole session. A player who leaves and rejoins the same lobby (a hidden browser tab, a
## dropped connection) gets them back: the server remembers them by rejoin key (HighLevelNetworkHandler.remember).
## Like Carry, the server owns this node (authority 1): it earns and spends (earn, buy), every computer gets the
## result through _set_wallet, and late joiners ask for it with _request_state.

signal changed # every computer: the money or the upgrades just changed

# Declaring Default/Const variables
const DEBUG_GIFT := 500 # dollars the debug panel's "Give me $500" adds

# Declaring tracking variables
var money: int = 0 # dollars to spend
var upgrades: Array[String] = [] # ids of the upgrades bought (see Upgrade), in buying order
var last_earned: int = 0 # dollars the last flight paid (0 before the first one)


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	# the player is owned by its client, but money is the server's call
	set_multiplayer_authority(1)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server gives a returning player their wallet back, and keeps it for them if they leave
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_restore()
		HighLevelNetworkHandler.player_left.connect(_on_player_left)

	# a computer that just got this player asks the server what is in their wallet
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_request_state.rpc_id(1)

	# our own wallet gets a debug button for trying the shop without flying
	if multiplayer.has_multiplayer_peer() and get_parent().name == str(multiplayer.get_unique_id()):
		DebugPanel.add_action(self, "Give me $%d" % DEBUG_GIFT, func() -> void: _request_debug_gift.rpc_id(1))


func _restore() -> void:
	## This function gives a player who rejoined the lobby the money and upgrades they had (server only; every
	## computer then asks for them as usual)
	var saved = HighLevelNetworkHandler.recall(get_parent().name.to_int(), "wallet") # [money, upgrades, earned] or null
	# Guard case for a new player
	if saved == null:
		return
	money = saved[0]
	upgrades.assign(saved[1])
	last_earned = saved[2]
	changed.emit()


func _on_player_left(id: int) -> void:
	## This function keeps this wallet for the player when they leave, in case they rejoin (server only)
	# id: the player who left
	# Guard case for someone else leaving
	if str(id) != get_parent().name:
		return
	HighLevelNetworkHandler.remember(id, "wallet", [money, upgrades.duplicate(), last_earned])


static func of(player: Node) -> Wallet:
	## This function finds the wallet of a player (or null for a node that isn't a player)
	# player: the player node
	# Guard case for no player
	if player == null:
		return null
	return player.get_node_or_null("Wallet") as Wallet


static func has_upgrade(player: Node, id: String) -> bool:
	## This function says if a player bought an upgrade (false for anything without a wallet)
	# player: the player node (null is fine)
	# id: the upgrade, like Upgrade.PILOT
	var wallet := of(player)
	return wallet != null and wallet.owns(id)


func owns(id: String) -> bool:
	## This function says if this wallet's player bought an upgrade
	# id: the upgrade, like Upgrade.PILOT
	return upgrades.has(id)


func can_buy(upgrade: Upgrade) -> bool:
	## This function says if this player could buy an upgrade now: not bought yet, and enough money
	# upgrade: the upgrade (null: no)
	return upgrade != null and not owns(upgrade.id) and money >= upgrade.price


func earn(amount: int) -> void:
	## This function pays the player what a flight earned them, for everyone (server only)
	# amount: dollars (0 still counts: it shows the last flight paid nothing)
	_set_wallet.rpc(money + maxi(amount, 0), upgrades, maxi(amount, 0))


func buy(upgrade: Upgrade) -> bool:
	## This function takes an upgrade's price and gives the player the upgrade, for everyone (server only)
	# upgrade: what to buy
	# returns: true if it was bought
	# Guard case for an upgrade already bought, or not enough money
	if not can_buy(upgrade):
		return false
	var bought: Array[String] = upgrades.duplicate()
	bought.append(upgrade.id)
	_set_wallet.rpc(money - upgrade.price, bought, last_earned)
	return true


@rpc("any_peer", "call_local", "reliable")
func _request_debug_gift() -> void:
	## This function runs on the server when a player pressed the debug panel's gift button: adds DEBUG_GIFT
	# Guard case for release builds outside Singleplayer admin, or someone asking for another player's wallet
	if not (OS.is_debug_build() or HighLevelNetworkHandler.is_admin) or str(multiplayer.get_remote_sender_id()) != get_parent().name:
		return
	_set_wallet.rpc(money + DEBUG_GIFT, upgrades, last_earned)


@rpc("authority", "call_local", "reliable")
func _set_wallet(new_money: int, new_upgrades: Array, earned: int) -> void:
	## This function runs on everyone when the money or the upgrades change
	# new_money: dollars now
	# new_upgrades: upgrade ids now
	# earned: dollars the last flight paid
	_apply_state(new_money, new_upgrades, earned)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer gets this player and asks what is in their wallet
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), money, upgrades, last_earned)


@rpc("authority", "call_remote", "reliable")
func _apply_state(new_money: int, new_upgrades: Array, earned: int) -> void:
	## This function sets the wallet without asking anyone (the server's snapshot)
	# new_money: dollars
	# new_upgrades: upgrade ids
	# earned: dollars the last flight paid
	money = new_money
	upgrades.assign(new_upgrades)
	last_earned = earned
	changed.emit()
