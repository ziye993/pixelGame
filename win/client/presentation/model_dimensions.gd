extends RefCounted
## One world unit = one metre. Dimensions apply to standing/rest-pose bounds.
const HEIGHTS := {
	"player_07": 1.60, "player_system": 1.60,
	"player": 1.75, "player_local": 1.75, "player_remote": 1.75,
	"player_role_blue": 1.75, "player_role_red": 1.75, "player_role_yellow": 1.75,
	"market_nurse": 1.65, "market_chef": 1.75, "market_mercenary": 1.80, "market_engineer": 1.75,
	"cell_tree": 4.5, "cell_grass": 0.4, "cell_crate": 0.8, "cell_brick": 1.0, "cell_iron": 0.85,
	"terrain_wall": 2.4, "shop_wall": 2.8, "shop_door": 2.2,
	"market_weapon_shop": 2.8, "market_armor_stall": 2.6, "market_medical_stall": 2.6, "market_food_stall": 2.6,
	"medical_printer": 1.1, "construction_terminal": 1.2,
	"activity_human_lander": 5.0, "activity_guardian_portal": 3.2,
	"monster_heavy": 2.4, "monster_dog": 0.85,
	"structure_wall": 1.0, "structure_wire": 0.7, "structure_machineGun": 1.25,
	"structure_closeDefenseGun": 2.5, "structure_armorPiercingCannon": 1.8, "structure_antiAirGun": 2.2,
	"supply_package": 0.75, "structure_wreck": 0.6,
}
const LENGTHS := {
	"monster_flying": 2.6, "drop": 0.4, "ammo_box": 0.45, "projectile": 0.1,
	"weapon_pistol": 0.23, "weapon_smg": 0.6, "weapon_activity_medic_smg": 0.6,
	"weapon_rifle": 0.9, "weapon_sniper": 1.15, "weapon_shotgun": 0.95, "weapon_slug_shotgun": 0.95,
	"weapon_activity_engineer_laser": 0.8, "weapon_activity_heavy_gatling": 1.1,
	"weapon_activity_medic_heal_pistol": 0.25, "weapon_hammer": 0.45, "weapon_activity_engineer_builder": 0.32,
	"weapon_activity_technician_grenade": 0.12,
}
