/*
	server/ai/bots/bot_wall.qc

	Wall weapon purchases and ammo refills.

	Copyright (C) 2021-2026 NZ:P Team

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

//
// Bot_UpgradeReserve(wall, power)
// Reserve the cost of a faster wall gun beyond the first door.
//
float(entity wall, float power) Bot_UpgradeReserve =
{
	if (wall.touch != WallWeapon_TouchTrigger || !wall.weapon || wall.weapon == WALL_WEAPON_AMMO)
		return 0;
	if (getWeaponMag(wall.weapon) < 10 || Bot_Firepower(wall.weapon, 0) <= power * 1.35)
		return 0;
	return floor(wall.cost * game_modifiers.gameplay.global.all_items_cost_multiplier);
};

float(entity wall) Bot_WallChoice =
{
	if (WepDef_IsMeleeUpgrade(wall.weapon) || wall.weapon == WALL_WEAPON_AMMO || Weapon_PlayerHasWeapon(self, wall.weapon, true))
		return BOT_TAKE;
	if (!MBOX_CanPlayerReceiveWeapon(self, wall.weapon))
		return BOT_PASS;
	return Bot_WeaponChoice(wall.weapon, BOT_PRO, 250);
};

float(bot_state *bot) Bot_KeepStarter =
{
	if (!bot->skill || rounds > (bot->skill == BOT_PRO ? 3 : 2) || self.weapon != SPAWN_START_WEAPON ||
		!game_modifiers.gameplay.player.can_use_melee || cvar("sv_headshotonly"))
		return false;
	// Reserve one magazine for opening round melee setups.
	return Bot_Ammo() >= getWeaponMag(SPAWN_START_WEAPON) &&
		(bot->skill == BOT_PRO || rounds <= 1 || bot->caution < 0);
};

//
// Bot_CanBuyWallWeapon(buyer, wall)
// Recheck the equipped slot when the purchase trigger fires.
//
float(entity buyer, entity wall) Bot_CanBuyWallWeapon =
{
	if (!buyer.bot_slot)
		return true;
	bot_state *bot = &bots[buyer.bot_slot - 1];
	if (bot->skill != BOT_PRO)
		return true;
	if (buyer.switch_delay > time || buyer.new_anim_stop)
		return false;
	entity saved_self = self;
	self = buyer;
	float upgrade = wall.weapon != WALL_WEAPON_AMMO && !Weapon_PlayerHasWeapon(self, wall.weapon, true);
	float ready = (!upgrade || !Bot_KeepStarter(bot)) && Bot_WallChoice(wall) == BOT_TAKE;
	self = saved_self;
	return ready;
};

//
// Bot_UseWall(bot, wall, point, turn)
// Draw the weapon to replace before pressing use.
//
float(bot_state *bot, entity wall, vector point, float turn) Bot_UseWall =
{
	if (bot->skill == BOT_PRO) {
		if (self.switch_delay > time || self.new_anim_stop)
			return false;
		float choice = Bot_WallChoice(wall);
		if (choice == BOT_PASS)
			return false;
		if (choice == BOT_SWAP) {
			if (bot->contact < 2.5)
				return false;
			self.button4 = !(self.semi_actions & SEMIACTION_WEAPONSWAP);
			return self.button4;
		}
	}
	if (!Bot_Face(point, turn))
		return false;
	self.last_looked_ent = wall;
	self.button7 = true;
	return true;
};

float(entity wall, float low, float power, optional float skilled, optional float defer_refill) Bot_WallValue =
{
	if (wall.touch != WallWeapon_TouchTrigger)
		return 0;
	float gun = wall.weapon;
	if (current_gamemode == GAMEMODE_STICKSNSTONES && WepDef_IsMeleeUpgrade(gun))
		return !self.has_bowie_knife && self.points >= floor(wall.cost2 * game_modifiers.gameplay.global.all_items_cost_multiplier) ? 2600 : 0;
	float multiplier = game_modifiers.gameplay.global.all_items_cost_multiplier;
	float owned = gun == WALL_WEAPON_AMMO ? 1 : Weapon_PlayerHasWeapon(self, gun, true);
	// The primary may be holstered because it ran dry. Refill it
	// while holding the backup, then switch back through normal input.
	if (owned) {
		float refill_value = defer_refill ? 2200 : 3100;
		if (owned == 1) {
			if (!low) {
				if (skilled && rounds >= 5 && gun != SPAWN_START_WEAPON &&
					Bot_Ammo() < getWeaponAmmo(self.weapon) * 0.6 &&
					self.points >= WallWeapon_AmmoCost(wall, self, owned, IsPapWeapon(self.weapon)))
					return 1200;
				return 0;
			}
		} else {
			if (owned != 2)
				return 0;
			float backup = self.weapons[1].weapon_reserve + self.weapons[1].weapon_magazine +
				self.weapons[1].weapon_magazine_left;
			if (skilled && gun != SPAWN_START_WEAPON) {
				float backup_gun = self.weapons[1].weapon_id;
				float refill_at = qc_max(getWeaponMag(backup_gun), getWeaponAmmo(backup_gun) * 0.25);
				if (backup >= refill_at)
					return 0;
				if (!low && backup)
					refill_value = 1750;
			} else if ((self.weapon != SPAWN_START_WEAPON && !low) || backup)
				return 0;
		}
		float pap = IsPapWeapon(self.weapons[owned - 1].weapon_id);
		return self.points >= WallWeapon_AmmoCost(wall, self, owned, pap) ? refill_value : 0;
	}
	if (!gun || WepDef_IsMeleeUpgrade(gun) || Equipment_WeaponSlot(gun) >= 0 ||
		self.points < floor(wall.cost * multiplier))
		return 0;
	if (skilled) {
		if (Bot_WallChoice(wall) == BOT_PASS)
			return 0;
		if (rounds >= 3 && Bot_BoxRating(gun, 0) >= 1000 && (self.weapon != SPAWN_START_WEAPON || self.weapons[1].weapon_id))
			return 2380;
	}

	if (Bot_Ammo() && (IsPapWeapon(self.weapon) || WepDef_IsWonderWeapon(self.weapon) ||
		(getWeaponMag(self.weapon) >= 20 && getWeaponMag(gun) < 10)))
		return 0;
	float upgrade = Bot_Firepower(gun, 0);
	// A bolt-action rifle can leave a crowd closing for over a second
	// between shots. Save for a faster gun while the pistol has ammo.
	float ammo = Bot_Ammo();
	if ((self.weapon == SPAWN_START_WEAPON && ammo <= 6) || upgrade > power * 1.35 || (!ammo && upgrade >= power * 0.6))
		return 1450 + clamp(upgrade * 0.55, 0, 850);
	return 0;
};
