class_name Upgrade
extends Resource
## One upgrade a player can buy in the lobby's shop (UpgradeShop) with their own money (Wallet). It only ever helps
## the player who bought it. The catalogue (UpgradeCatalog, assets/upgrades/upgrade_catalog.tres) lists them all.
## The systems that an upgrade changes ask Wallet.has_upgrade(player, Upgrade.<ID>) on the server and keep their own
## tuning (how much quicker, ...) as exports.
## Its shop model is assets/props/upgrade_<id>.glb (shown through PropVisual); until that exists a placeholder
## box in `color` stands in.

# Declaring Default/Const variables
const ELECTRICIAN := "electrician" # Electrician training: repairs the electrical box quicker (ElectricalBox)
const PILOT := "pilot" # Pro Pilot training: climbs out of turbulence quicker (Turbulence)
const BENCHPRESS := "benchpress" # 405 Benchpress: two-player jobs need only them (heavy crates, the emergency door)

@export var id: String = "" # unique name the code checks for: one of the constants above
@export var display_name: String = "" # what players read: "Electrician training"
@export_multiline var description: String = "" # what it does, shown in the shop
@export var price: int = 100 # dollars it costs
@export var color: Color = Color.WHITE # the shop placeholder's colour while there is no model
