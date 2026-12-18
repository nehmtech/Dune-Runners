class_name Defs
extends RefCounted
## Static content tables. Content cap: 4 enemies (+1 boss), 4 weapons, 10 upgrades, 2 maps.

const E_SCARAB := 0
const E_JACKAL := 1
const E_BRUTE := 2
const E_SPITTER := 3
const E_BOSS := 4

const E_NAME := ["Scarab", "Jackal", "Brute", "Spitter", "Sand Colossus"]
const E_HP := [6.0, 14.0, 60.0, 18.0, 2600.0]
const E_SPEED := [150.0, 105.0, 55.0, 70.0, 48.0]
const E_RADIUS := [9.0, 12.0, 20.0, 12.0, 46.0]
const E_DMG := [4.0, 6.0, 12.0, 3.0, 20.0]
const E_XP := [1, 2, 6, 3, 0]

const W_NAME := ["Sun Darts", "Whirling Blades", "Dune Pulse", "Heat Spear"]
const W_DESC := [
	"Auto-fires at the nearest foe",
	"Blades orbit you and cut",
	"Shockwave knocks foes back",
	"Piercing spear along your heading",
]
const W_MAX := 5

const U_NAME := [
	"Might",
	"Haste",
	"Swift Feet",
	"Vitality",
	"Magnet",
	"Wisdom",
	"Agility",
	"Piercing",
	"Renewal",
	"Plating",
]
const U_DESC := [
	"+15% damage",
	"+12% fire rate",
	"+10% move speed",
	"+25 max HP and heal 25",
	"+30% pickup range",
	"+15% XP gained",
	"-12% dash cooldown",
	"+1 projectile pierce",
	"+0.6 HP regen per second",
	"-1 damage taken",
]
const U_MAX := 5
## Offer ids: 0..9 upgrades, 10..13 weapons (10 + weapon index), 14 = heal fallback.
const OFFER_HEAL := 14

const MOD_IDS := ["none", "fast_enemies", "double_xp", "swarm", "glass_cannon", "tanky"]
const MODS := {
	"none":
	{
		"name": "Classic",
		"desc": "No modifier",
		"enemy_speed": 1.0,
		"enemy_hp": 1.0,
		"xp": 1.0,
		"spawn": 1.0,
		"player_hp": 1.0,
		"dmg": 1.0
	},
	"fast_enemies":
	{
		"name": "Fast Enemies",
		"desc": "Enemies move 30% faster",
		"enemy_speed": 1.3,
		"enemy_hp": 1.0,
		"xp": 1.0,
		"spawn": 1.0,
		"player_hp": 1.0,
		"dmg": 1.0
	},
	"double_xp":
	{
		"name": "Double XP",
		"desc": "Gems are worth twice as much",
		"enemy_speed": 1.0,
		"enemy_hp": 1.0,
		"xp": 2.0,
		"spawn": 1.0,
		"player_hp": 1.0,
		"dmg": 1.0
	},
	"swarm":
	{
		"name": "Swarm",
		"desc": "50% more enemies, 20% weaker",
		"enemy_speed": 1.0,
		"enemy_hp": 0.8,
		"xp": 1.0,
		"spawn": 1.5,
		"player_hp": 1.0,
		"dmg": 1.0
	},
	"glass_cannon":
	{
		"name": "Glass Cannon",
		"desc": "Half HP, 60% more damage",
		"enemy_speed": 1.0,
		"enemy_hp": 1.0,
		"xp": 1.0,
		"spawn": 1.0,
		"player_hp": 0.5,
		"dmg": 1.6
	},
	"tanky":
	{
		"name": "Armored Horde",
		"desc": "Enemies have 50% more HP, 50% more XP",
		"enemy_speed": 1.0,
		"enemy_hp": 1.5,
		"xp": 1.5,
		"spawn": 1.0,
		"player_hp": 1.0,
		"dmg": 1.0
	},
}

const MAPS := [
	{"name": "Golden Dunes", "radius": 1800.0, "spawn": 1.0},
	{"name": "Ember Canyon", "radius": 1100.0, "spawn": 1.2},
]

const PALETTE := {
	"sand": Color("#e8c98b"),
	"sand_dark": Color("#d1a15a"),
	"night": Color("#1d1b3a"),
	"silhouette": Color("#2b1d14"),
	"player": Color("#fff1d0"),
	"scarf": Color("#2a9d8f"),
	"gem": Color("#2a9d8f"),
	"hp": Color("#c8553d"),
	"xp": Color("#2a9d8f"),
	"accent": Color("#e0a458"),
	"ui_bg": Color("#2b1d14"),
	"ui_text": Color("#fff1d0"),
	"rim":
	[Color("#c8553d"), Color("#e0a458"), Color("#8e3b46"), Color("#7b9e3c"), Color("#f4d35e")],
	"canyon": Color("#c76f47"),
	"canyon_dark": Color("#9c4a2f"),
}
## Okabe-Ito based colour-blind safe palette.
const PALETTE_CB := {
	"sand": Color("#e8dcb8"),
	"sand_dark": Color("#cfc08e"),
	"night": Color("#10192e"),
	"silhouette": Color("#1a1a1a"),
	"player": Color("#ffffff"),
	"scarf": Color("#0072B2"),
	"gem": Color("#56B4E9"),
	"hp": Color("#D55E00"),
	"xp": Color("#56B4E9"),
	"accent": Color("#E69F00"),
	"ui_bg": Color("#1a1a1a"),
	"ui_text": Color("#ffffff"),
	"rim":
	[Color("#D55E00"), Color("#E69F00"), Color("#CC79A7"), Color("#009E73"), Color("#F0E442")],
	"canyon": Color("#d9b27c"),
	"canyon_dark": Color("#b08a55"),
}


static func score_formula(kills: int, ticks: int, level: int, won: bool, hp_left: int) -> int:
	var s := kills * 10 + (ticks / 60) * 2 + level * 50
	if won:
		s += 2000 + hp_left * 5
	return s
