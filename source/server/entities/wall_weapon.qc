/*
	server/entities/wall_weapon.qc

	Contains both weapon_wall (Chalk Prop) and buy_weapon (Buy Trigger)
    functionality for purchasing Weapons off the Wall.

	Copyright (C) 2021-2024 NZ:P Team

	This program is free software; you can redistribute it and/or
	modify it under the terms of the GNU General Public License
	as published by the Free Software Foundation; either version 2
	of the License, or (at your option) any later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

	See the GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to:

		Free Software Foundation, Inc.
		59 Temple Place - Suite 330
		Boston, MA  02111-1307, USA

*/

void() W_PlayTakeOut;
void(entity client, float weapon) Gamemode_BuyWeapon;
float(float current_cost, float weapon_cost, float weapon_id, float is_upgraded, float weapon_tier) Gamemode_GetCostForWeaponAmmo;

// =================================
// Wall Chalk Functionality
// =================================

//
// WallWeapon_PropResetVelocity()
// Halts the velocity for the moving Prop.
//
void() WallWeapon_PropResetVelocity =
{
	self.velocity = 0;
}

//
// WallWeapon_Use()
// Starts the Animation Sequence for the Wall Chalk's Prop.
//
void() WallWeapon_Use =
{
	// Already animated the Prop
	if (self.enemy.boxstatus != 0)
		return;

	// Play a sound for it "spawning"
	Sound_PlaySound(self, "sounds/misc/buy.wav", SOUND_TYPE_ENV_OBJECT, SOUND_PRIORITY_PLAYALWAYS);

	// MP5K and Waffe were added in late in the mix-up.. needs special case. Also grenade bag.
	switch(self.sequence + 1) {
		case 26: // Grenade bag
			setmodel(self.enemy, "models/props/grenade_bag.mdl");
			break;
		case 29: // MP5K
			setmodel(self.enemy, GetWeaponModel(W_MP5K, 1));
			break;
		case 28: // Waffe
			setmodel(self.enemy, GetWeaponModel(W_TESLA, 1));
			break;
		case 30: // Springfield
			setmodel(self.enemy, GetWeaponModel(W_SPRING, 1));
			break;
		case 31: // Mark 2
			setmodel(self.enemy, GetWeaponModel(W_RAYMK2, 1));
			break;
		case 32:
			setmodel(self.enemy, GetWeaponModel(W_STICKY, 1));
			break;
		case 33:
			setmodel(self.enemy, GetWeaponModel(W_M16, 1));
			break;
		case 34:
			setmodel(self.enemy, GetWeaponModel(W_CROSS, 1));
			break;
		case 35:
			setmodel(self.enemy, GetWeaponModel(W_MONKEY, 1));
			break;
		default:
			setmodel(self.enemy, GetWeaponModel(self.sequence + 1, 1));
			break;
	}

	// Send it forward a bit
	makevectors(self.angles);
	self.enemy.velocity = v_right * 6;
	self.enemy.think = WallWeapon_PropResetVelocity;
	self.enemy.nextthink = time + 0.8;

	// Make sure we don't repeat this!
	self.enemy.boxstatus = 1;
}

//
// weapon_wall()
// Quake Spawn Function for Wall Chalk.
//
void() weapon_wall =
{
	// Needed for the Prop
	precache_sound("sounds/misc/buy.wav");

	// We are, indeed, Wall Chalk.
	Precache_Set("models/misc/chalk.mdl");	
	setsize (self, '-12 -12 -12', '12 12 12');

	// Set-Up Weapon Prop.
	entity weapon_prop = spawn();
	self.enemy = weapon_prop;
	self.enemy.angles = self.angles;
	self.enemy.movetype = MOVETYPE_NOCLIP;
	self.enemy.solid = SOLID_NOT;
	self.enemy.owner = self;
	self.enemy.classname = "weapon_wall_prop";
	setsize(self.enemy, '0 0 0', '0 0 0');

	// We want the Prop to be slightly behind the Chalk.
	makevectors(self.angles);
	setorigin(self.enemy, self.origin + v_right*-4);

	// Backwards compatibility for betties brokenly using
	// cost2.
	if (self.cost == 0 && self.weapon == W_BETTY)
		self.cost = self.cost2;

	// Prep it for usage.
	self.skin = 0;
	self.frame = self.sequence;
	self.use = WallWeapon_Use;
	self.classname = "weapon_wall";
	self.effects = EF_FULLBRIGHT;
}

// =================================
// Weapon Buy Trigger Functionality
// =================================

#define WALL_WEAPON_AMMO 99
#define SPAWNFLAG_BUYWEAPON_STARTINACTIVE		1

// Inventory lookups return one-based slots. Quote the same price during
// planning and when the player actually touches the ammo trigger.
float(entity wall, entity player, float slot, float upgraded) WallWeapon_AmmoCost =
{
	float price = upgraded ? wall.pap_cost : wall.cost2;
	if (wall.weapon != WALL_WEAPON_AMMO)
		price = Gamemode_GetCostForWeaponAmmo(price, wall.cost, player.weapons[slot - 1].weapon_id,
			upgraded, player.weapons[slot - 1].weapon_tier);
	return price * game_modifiers.gameplay.global.all_items_cost_multiplier;
};

//
// WallWeapon_TouchTrigger()
// Rough and bloaty logic for the process of purchasing
// a weapon from the Weapon Trigger.
//
void () WallWeapon_TouchTrigger =
{
	if (other.bot_slot && !Player_UseButtonPressed(other, self))
		return;
	entity oldent;

	float wcost;

	if (other.classname != "player" || other.downed || other.weapon == W_DEATH || other.isBuying || (map_compatibility_mode != MAP_COMPAT_BETA && !PlayerIsLooking(other, self))) {
		return;
	}

	if (self.weapon != WALL_WEAPON_AMMO) {
		other.useprint_touch = GetWeaponName(self.weapon, -1);
		float slot;

		// Player has this weapon in any of their slots, PaP'd or not.
		if ((slot = Weapon_PlayerHasWeapon(other, self.weapon, true)) != 0) {
			float is_pap = true;


			// But the utility function returns the same value if we are NOT PaP'd
			if (Weapon_PlayerHasWeapon(other, self.weapon, false) == slot)
				is_pap = false;

			wcost = WallWeapon_AmmoCost(self, other, slot, is_pap);
			Player_UseprintWithWait(other, self, self.useprint_index_2, wcost);

			if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE) || other.isBuying) {
				return;
			}

			// Store current Ammo value.
			float ammo = Weapon_GetPlayerAmmoInSlot(other, slot);

			// Max carrying capacity of the wall weapon
			float wall_ammo = (is_pap) ? getWeaponAmmo(EqualPapWeapon(self.weapon)) : getWeaponAmmo(self.weapon);

			// Weapon is already full. Abort.
			if (ammo >= wall_ammo)
				return;

			other.semi_actions |= SEMIACTION_USE;

			// Player doesn't have enough points. Abort.
			if (other.points < wcost) {
				centerprint(other, STR_NOTENOUGHPOINTS);
				Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
				return;
			}

			other.ach_tracker_coll++;

			// Set the weapon's ammo to the max capacity.
			Weapon_SetPlayerAmmoInSlot(other, slot, wall_ammo);

			Sound_PlaySound(other, "sounds/misc/ching.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			other.reload_delay = 0;

			// Subtract the cost from player points.
			Player_RemoveScore(other, wcost);

			if (self.enemy || self.target2 != "") {
				SUB_UseTargets();
			}

			Gamemode_BuyWeapon(other, self.weapon);
		}
	} else 
	// Universal Ammo buy
	{
		other.useprint_touch = GetWeaponName(other.weapon, -1);

		if (other.currentammo < getWeaponAmmo(other.weapon)) {

			// Set the cost and weapon value (for useprint).
			wcost = WallWeapon_AmmoCost(self, other, 1, IsPapWeapon(other.weapon));

			Player_UseprintWithWait(other, self, self.useprint_index_2, wcost);

			if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE) || other.isBuying) {
				return;
			}

			other.semi_actions |= SEMIACTION_USE;

			// Player doesn't have enough points. Abort.
			if (other.points < wcost) {
				centerprint(other, STR_NOTENOUGHPOINTS);
				Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
				return;
			}

			other.weapons[0].weapon_reserve = getWeaponAmmo(other.weapon);

			Sound_PlaySound(other, "sounds/misc/ching.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			other.reload_delay = 0;

			// Subtract the cost from player points.
			Player_RemoveScore(other, wcost);

			if (self.enemy || self.target2 != "") {
				SUB_UseTargets();
			}
		}
	}
	if (self.weapon == W_BETTY)
	{
		// Betties are a one-time purchase.
		if (other.equipment[EQUIPMENT_SLOT_BETTY].count >= 0)
			return;

		wcost = floor(self.cost * game_modifiers.gameplay.global.all_items_cost_multiplier);

		Player_UseprintWithWait(other, self, self.useprint_index_1, wcost);

		if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE))
			return;
		if (other.points < wcost)
		{
			centerprint(other, STR_NOTENOUGHPOINTS);
			Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			return;
		}
		else
		{
			other.ach_tracker_coll++;
			other.reload_delay = 0;
			Sound_PlaySound(other, "sounds/misc/ching.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			//other.boughtweapon = true;
			Player_RemoveScore(other, wcost);

			other.equipment[EQUIPMENT_SLOT_BETTY].count = 2;
			nzp_bettyprompt(other);
			if (self.enemy || self.target2 != "")
			{
				SUB_UseTargets();
			}
			Gamemode_BuyWeapon(other, self.weapon);
		}
		other.semi_actions |= SEMIACTION_USE;
		return;
	}
	else if (self.weapon == W_GRENADE || self.weapon == W_STICKY || self.weapon == W_MONKEY)
	{
		if (other.equipment_action.item_id)
			return;

		float equipment_slot = Equipment_WeaponSlot(self.weapon);
		float primary = other.equipment[EQUIPMENT_SLOT_FRAG].item_id;
		float count = other.equipment[equipment_slot].count;
		if (self.weapon == W_GRENADE && primary == EQUIPMENT_STICKY)
			return;
		if (self.weapon != W_GRENADE && !game_modifiers.gameplay.player.can_use_equipment)
			return;

		float purchase = (self.weapon == W_STICKY && primary != EQUIPMENT_STICKY) || (self.weapon == W_MONKEY && count < 0);
		float capacity = Equipment_MaxAmmo(equipment_slot);
		if (!purchase && count >= capacity)
			return;

		wcost = purchase ? self.cost : self.cost2;
		wcost = floor(wcost * game_modifiers.gameplay.global.all_items_cost_multiplier);
		Player_UseprintWithWait(other, self, purchase ? self.useprint_index_1 : self.useprint_index_2, wcost);
		if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE))
			return;
		if (other.points < wcost)
		{
			centerprint(other, STR_NOTENOUGHPOINTS);
			Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			return;
		}
		else
		{
			other.ach_tracker_coll++;
			other.reload_delay = 0;
			Sound_PlaySound(other, "sounds/misc/ching.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			//other.boughtweapon = true;
			Player_RemoveScore(other, wcost);
			oldent = self;
			self = other;
			Weapon_GiveWeapon(oldent.weapon, 0, 0, 0);
			self = oldent;
			if (self.enemy || self.target2 != "")
			{
				SUB_UseTargets();
			}
			Gamemode_BuyWeapon(other, self.weapon);
		}
		other.semi_actions |= SEMIACTION_USE;
		return;
	}
	else if (WepDef_IsMeleeUpgrade(self.weapon))
	{
		wcost = floor(self.cost2 * game_modifiers.gameplay.global.all_items_cost_multiplier);
		if (!other.has_bowie_knife) {
			Player_UseprintWithWait(other, self, self.useprint_index_1, wcost);
			if (Player_UseButtonPressed(other, self))
			{
				if (other.points < wcost) {
					centerprint(other, STR_NOTENOUGHPOINTS);
					Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
					return;
				} else {
					W_HideCrosshair(other);
					Player_RemoveScore(other, wcost);
					Sound_PlaySound(other, "sounds/misc/ching.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
					Sound_PlaySound(other, "sounds/weapons/knife/bowie.wav", SOUND_TYPE_WEAPON_OTHER, SOUND_PRIORITY_PLAYALWAYS);
					other.ach_tracker_coll++;
					if (self.enemy || self.target2 != "")
					{
						SUB_UseTargets();
					}
					entity tempz;
					tempz = self;
					self = other;
					Set_W_Frame(16, 43, 2.75, 0, 0, W_PlayTakeOut, "models/weapons/knife/v_bowie.mdl", false, S_BOTH, true);
					self.has_bowie_knife = true;
					Gamemode_BuyWeapon(self, tempz.weapon);
				}
			}
		}
	}
	else if (self.weapon != WALL_WEAPON_AMMO)
	{
		entity tempe;
		wcost = floor(self.cost * game_modifiers.gameplay.global.all_items_cost_multiplier);

		//centerprint(other, self.message);
		Player_UseprintWithWait(other, self, self.useprint_index_1, wcost);

		if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE)) {
			return;
		}
		if (!Bot_CanBuyWallWeapon(other, self))
			return;

		other.semi_actions |= SEMIACTION_USE;
		if (other.points < wcost) {
			centerprint (other, STR_NOTENOUGHPOINTS);
			Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			return;
		}
		other.ach_tracker_coll++;

		Sound_PlaySound(other, "sounds/misc/ching.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
		other.reload_delay = 0;
		Player_RemoveScore(other, wcost);
		if (self.enemy || self.target2 != "") {
			SUB_UseTargets();
		}
		tempe = self;
		self = other;

		Weapon_GiveWeapon(tempe.weapon, 0, 0, 0);

		self = tempe;

		Gamemode_BuyWeapon(other, self.weapon);
	}

	if (other.ach_tracker_coll == ach_tracker_col2) {
		GiveAchievement(12, other);
	}
};

//
// WallWeapon_LinkChalk()
// Creates a proper entity link between the Trigger
// and the Chalk the mapper targeted it towards.
//
void() WallWeapon_LinkChalk =
{
	entity ent;
	
	ent = find (world, targetname, self.target);
	
	if (ent.classname == "weapon_wall") {
		if (self.weapon == W_STICKY)
			ent.frame = ent.sequence = 31;
		else if (self.weapon == W_CROSS || self.weapon == W_LAWTON)
			ent.frame = ent.sequence = 33;
		else if (self.weapon == W_MONKEY)
			ent.frame = ent.sequence = 34;
		self.enemy = ent;
		self.mins = self.enemy.mins;
		self.maxs = self.enemy.maxs;
		self.origin = self.enemy.origin;
		setsize(self, self.mins, self.maxs);
		setorigin(self, self.origin);
	}
	    
}

//
// WallWeapon_EnableTouch()
// Triggered by external ents, enables
// ability to use Trigger.
//
void() WallWeapon_EnableTouch =
{
	self.touch = WallWeapon_TouchTrigger;
};

//
// buy_weapon()
// Quake Spawn Function for Weapon Trigger.
//
void() buy_weapon =
{
	InitTrigger ();
	if (!self.useprint_string_1) self.useprint_string_1 = "Hold %b to buy %s";
	if (!self.useprint_string_2) self.useprint_string_2 = "Hold %b to buy Ammo for %s";
	self.useprint_index_1 = Useprint_Register(self.useprint_string_1, self.useprint_color_1);
	self.useprint_index_2 = Useprint_Register(self.useprint_string_2, self.useprint_color_2);

	// Default Pack-A-Punch Ammo Cost
	if (!self.pap_cost)
		self.pap_cost = 4500;

	string weaponname = GetWeaponModel (self.weapon, 0);
	if (weaponname != "")
		precache_model(weaponname);

	// Use the grenade bag instead for nades
	if (self.weapon == W_GRENADE)
		weaponname = "models/props/grenade_bag.mdl";
	else
		weaponname = GetWeaponModel(self.weapon, 1);
	if (weaponname != "")
		precache_model (weaponname);
	
	precache_extra (self.weapon);

	if (!(self.spawnflags & SPAWNFLAG_BUYWEAPON_STARTINACTIVE))
		self.touch = WallWeapon_TouchTrigger;
	else
		self.use = WallWeapon_EnableTouch;
	
	self.think = WallWeapon_LinkChalk;
	self.message = "";
	self.nextthink = time + 0.2; 

	ach_tracker_col2++;
};
