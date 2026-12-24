/*
	server/ai/bots/bot_box.qc

	Mystery Box purchases and weapon comparisons.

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
// Bot_OwnsRoll(box)
// Inspect the reward only after the box finishes rolling.
//
float(entity box) Bot_OwnsRoll =
{
	return box.touch == MBOX_Touch && box.owner == self && (box.boxstatus == 1 || box.boxstatus == 2);
};

//
// Bot_BoxRating(gun, tier)
// Compare box rewards and the guns already in the loadout.
//
float(float gun, float tier) Bot_BoxRating =
{
	if (!gun || gun == SPAWN_START_WEAPON)
		return 0;
	if (WepDef_IsWonderWeapon(gun))
		return 5000;

	// Only penalize unupgraded box rewards. Rate a packed gun by its
	// damage and capacity when choosing which weapon to replace.
	if (!IsPapWeapon(gun)) {
		switch (GetFiretype(gun)) {
			case FIRETYPE_FLAME:
				return 300;
			case FIRETYPE_ROCKET:
			case FIRETYPE_CROSSBOW:
			case FIRETYPE_BLADE:
				return -1;
		}
	}
	return clamp(Bot_Firepower(gun, tier), 0, 1200) + clamp(getWeaponMag(gun), 0, 50) * 32 +
		(IsPapWeapon(gun) ? 900 : 0);
};

// Weapon_GiveWeapon fills a free slot or replaces the held gun. Switch
// through player input first if the expendable weapon is holstered.
#define BOT_PASS 0
#define BOT_TAKE 1
#define BOT_SWAP 2
float(float gun, float other_gun) Bot_PairBonus =
{
	if (!gun || !other_gun)
		return 0;
	if (!W_SpreadAffectedByADS(gun) && getWeaponMag(other_gun) >= 16)
		return 900;
	if (!W_SpreadAffectedByADS(other_gun) && getWeaponMag(gun) >= 16)
		return 900;
	return 0;
};

float(float gun, float skill, float minimum_gain) Bot_WeaponChoice =
{
	float rating = Bot_BoxRating(gun, 0);
	if (rating <= 0)
		return BOT_PASS;
	float slots = Weapon_SlotLimit(self);
	float best_gain = minimum_gain;
	float slot = 0;
	for (float i = 0; i < slots; i++) {
		float held = self.weapons[i].weapon_id;
		if (!held)
			return BOT_TAKE;
		float gain = rating - Bot_BoxRating(held, self.weapons[i].weapon_tier);
		if (skill == BOT_PRO && slots == 2) {
			float companion = self.weapons[1 - i].weapon_id;
			gain += Bot_PairBonus(gun, companion) - Bot_PairBonus(held, companion);
		}
		if (gain > best_gain) {
			best_gain = gain;
			slot = i;
		}
	}
	if (best_gain <= minimum_gain || (skill == BOT_PRO && rating < 400 && Bot_Ammo()))
		return BOT_PASS;
	return slot ? BOT_SWAP : BOT_TAKE;
};

float(bot_state *bot, float gun) Bot_BoxChoice =
{
	if (!gun || !MBOX_CanPlayerReceiveWeapon(self, gun))
		return BOT_PASS;
	if (Equipment_WeaponSlot(gun) >= 0 || !bot->skill)
		return BOT_TAKE;
	return Bot_WeaponChoice(gun, bot->skill, 0);
};

void(entity buyer) Bot_OnBoxSpin =
{
	bot_state *bot = &bots[buyer.bot_slot - 1];
	bot->box_rolls++;
	bot->next_spin = time + 38 + bot->caution * 14;
	if (bot->skill == BOT_PRO && bot->caution <= 0 && Remaining_Zombies == 1) {
		bot->next_spin = time;
		bot->box_retry_until = time + (bot->caution < 0 ? 75 : 35);
		Bot_StartLastZombieHold(bot->caution);
	}
};

void(entity buyer, float gun) Bot_OnBoxReward =
{
	bot_state *bot = &bots[buyer.bot_slot - 1];
	if (bot->skill == BOT_PRO && Remaining_Zombies == 1 && Bot_BoxRating(gun, 0) >= 2200)
		bot->box_upgrade = gun;
};

float(bot_state *bot) Bot_BoxRetry =
{
	return Remaining_Zombies == 1 && bot->box_retry_until > time && bot_catchup_until > time + 7 &&
		(!bot->box_upgrade || bot->box_upgrade != self.weapon ||
		(bot->caution < 0 && Bot_BoxRating(self.weapon, self.weapons[0].weapon_tier) < 5000));
};

float() Bot_QuietWave =
{
	return Remaining_Zombies <= 0 || round_changetime > time || (!Current_Zombies && spawn_time > time);
};

float() Bot_NeedsAmmo =
{
	return Bot_Ammo() <= getWeaponMag(self.weapon) &&
		(self.weapons[1].weapon_id == SPAWN_START_WEAPON || self.weapons[1].weapon_magazine +
		self.weapons[1].weapon_magazine_left + self.weapons[1].weapon_reserve <= getWeaponMag(self.weapons[1].weapon_id));
};

//
// Bot_PurchaseWindow(bot, urgent)
// Urgent purchases allow a shorter gap between attacks.
//
float(bot_state *bot, float urgent) Bot_PurchaseWindow =
{
	if (Bot_QuietWave())
		return bot->contact > 2;
	if (!bot->skill)
		return bot->contact > 3;
	if (bot->skill == BOT_PRO && Remaining_Zombies <= 2 - bot->caution)
		return bot->contact > 3.5 + bot->caution;
	if (bot->skill == BOT_PRO && bot->contact > 8 + bot->caution * 2 && bot->nearest > 280)
		return true;
	return urgent && bot->contact > 3.5 + bot->caution * 1.5;
};

float(bot_state *bot) Bot_SavingForBox =
{
	return !Gamemode_IsPartyMode() && bot->skill && bot->caution < 0 && bot->knows_box && !bot->box_rolls &&
		rounds >= 2 && rounds <= 8 && self.weapon && self.weapon != SPAWN_START_WEAPON && Bot_Ammo();
};

float(bot_state *bot) Bot_BoxUpgradeValue =
{
	float primary = Bot_BoxRating(self.weapon, self.weapons[0].weapon_tier);
	float secondary = Bot_BoxRating(self.weapons[1].weapon_id, self.weapons[1].weapon_tier);
	float weaker = primary < secondary ? primary : secondary;
	// A good wall gun or a single upgraded gun can carry a wave, but
	// neither removes the benefit of replacing a weak second weapon.
	float priority = 2300 - bot->caution * 475;
	if (weaker < 1300)
		priority += 400;
	if (!bot->box_rolls)
		priority += 200;
	if (weaker < 1800 && Bot_PurchaseWindow(bot, false))
		priority += 550 - bot->caution * 150;
	if (Bot_BoxRetry(bot))
		priority += 900;
	if (Bot_SavingForBox(bot))
		priority += 450;
	if (weaker >= 2100)
		priority -= 850;
	if (bot->skill == BOT_REGULAR)
		priority -= 260;
	if (Bot_NeedsAmmo())
		priority += 450 - bot->caution * 350;
	return priority;
};

float(bot_state *bot, entity box, float distance) Bot_BoxValue =
{
	if (!BotChat_BoxAllowed(self, box))
		return 0;
	if (box.touch != MBOX_Touch || box.solid != SOLID_TRIGGER)
		return 0;
	if (Bot_OwnsRoll(box))
		return 6000;
	if (box.boxstatus || self.points < MBOX_Price())
		return 0;
	if (BotChat_WantsBox(box) || BotChat_OwnsBoxTurn(box))
		return 5100;
	if ((box.frame && !Bot_BoxRetry(bot)) || Bot_Claimed(box))
		return 0;
	if (fire_sale_finished > time)
		return bot->skill ? 3050 - bot->caution * 200 : 2450;
	if (box.fire_sale_spot || time < bot->next_spin)
		return 0;
	if (!bot->skill)
		return distance < 480 ? 1750 : 0;
	float reserve = Bot_SavingForBox(bot) || Bot_NeedsAmmo() || Remaining_Zombies == 1 ? 0 : (bot->caution > 0 ? 650 : 350);
	if ((rounds < 3 && !Bot_SavingForBox(bot)) || self.points < MBOX_Price() + reserve)
		return 0;
	return Bot_BoxUpgradeValue(bot);
};

float(bot_state *bot, entity box) Bot_PlayBox =
{
	vector point = Bot_Center(box);
	vector offset = point - self.origin;
	float vertical_gap = fabs(offset_z);
	offset_z = 0;
	float in_reach = (vertical_gap < 64) && (vlen(offset) <= 48);
	float paid = Bot_OwnsRoll(box);
	if (!paid && !Bot_BoxValue(bot, box, vlen(point - self.origin))) {
		bot->objective = world;
		bot->next_plan = 0;
		return false;
	}
	if (paid) {
		if (box.boxstatus == 2) {
			float choice = Bot_BoxChoice(bot, box.boxweapon.weapon);
			if (choice == BOT_PASS) {
				BotChat_BoxPassed(self, box, box.boxweapon.weapon);
				if (bot->box_retry_until <= time || Remaining_Zombies != 1 || bot_catchup_until <= time)
					Bot_Avoid(bot, box);
				bot->objective = world;
				return false;
			}
			if (choice == BOT_SWAP && in_reach && bot->contact > 2) {
				bot->action = "swap";
				self.button4 = !(self.semi_actions & SEMIACTION_WEAPONSWAP);
				return true;
			}
			if (choice == BOT_SWAP && in_reach)
				return false;
		}
	}
	if (bot->contact < 1.5)
		return false;
	bot->action = "box";
	if (!in_reach) {
		Bot_Approach(bot, box, point);
		return true;
	}
	// The spin takes a tap. Leave a stricter window for purchases
	// that take the equipped gun away.
	float can_spin = BotChat_OwnsBoxTurn(box) || BotChat_WantsBox(box) ||
		Bot_PurchaseWindow(bot, Bot_NeedsAmmo() || fire_sale_finished > time) ||
		(bot->skill == BOT_PRO && bot->nearest > 220 && bot->contact > 3.5 + bot->caution);
	if (box.boxstatus == 1 || (!paid && (box.frame || !can_spin)))
		return true;
	bot->action = "use box";
	if (Bot_Face(point, 55) && !(self.semi_actions & SEMIACTION_USE)) {
		self.last_looked_ent = box;
		self.button7 = true;
	}
	return true;
};
