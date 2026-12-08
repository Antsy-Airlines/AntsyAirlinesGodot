class_name Crew
extends RefCounted
## How many players are flying this round, so challenges can scale to the crew. The room server counts its
## connected peers; a client uses the lobby's player count; offline (tests, tools) there is nobody to count, so
## it is treated as a full crew. Tests can set `override` to pretend a crew size.

# Declaring Default/Const variables
const FULL := 4 # the biggest crew, and what an uncountable game counts as

# Declaring tracking variables
static var override: int = 0 # > 0 pretends this many players (tests)


static func size(node: Node) -> int:
	## This function gives the crew size, 1 to FULL
	# node: any node in the game, to reach its multiplayer
	if override > 0:
		return mini(override, FULL)
	var count = 0
	if node != null and node.is_inside_tree():
		var mp = node.multiplayer
		count = mp.get_peers().size() if mp.is_server() else HighLevelNetworkHandler.player_count
	return FULL if count <= 0 else mini(count, FULL)


static func gap_scale(crew: int) -> float:
	## This function says how much longer the wait between challenges is for a small crew (1 = a full crew)
	match crew:
		1: return 1.8
		2: return 1.4
		3: return 1.15
	return 1.0
