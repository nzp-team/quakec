/*
	server/ai/bots/bot_goals.qc

	Map memory and objective selection.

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

#include "bot_interact.qc"

float(entity item) Bot_IsPlace =
{
	return item.classname == "window" || item.classname == "buy_weapon" || item.touch == touch_perk ||
		item.classname == "zapper_switch" || item.classname == "mystery" || item.classname == "mystery_box_tp_spot" ||
		item.classname == "mystery_sale" ||
		item.classname == "door_nzp_cost" || item.classname == "power_switch" ||
		item.classname == "perk_pap" || item.classname == "perk_wunderfizz" ||
		(item.touch != Inventory_Touch && Bot_IsMapTask(item));
};

//
// Bot_Known(slot)
// Zero marks an unknown location. Values above one are retry times.
//
float(float slot) Bot_Known =
{
	float known = bot_known[slot];
	return known == 1 || (known > 1 && known <= time);
};

void(bot_state *bot, float index) Bot_Remember =
{
	float slot = (self.bot_slot - 1) * BOT_PLACES + index;
	if (!bot_known[slot]) {
		bot_known[slot] = true;
		bot->familiar++;
		if (bot_places[index].touch == touch_perk && bot_places[index].style == P_JUG)
			bot->jug = bot_places[index];
		if (bot_places[index].classname == "perk_pap")
			bot->pack = bot_places[index];
		if (bot_places[index].classname == "mystery" || bot_places[index].classname == "mystery_box_tp_spot")
			bot->knows_box = true;
	}
};

//
// Bot_LearnMap(bot)
// Build the shared location list and seed each bot's map memory.
//
void(bot_state *bot) Bot_LearnMap =
{
	if (bot_count == 1) {
		bot_trap_count = bot_place_count = 0;
		entity item = world;
		while (bot_place_count < BOT_PLACES && (item = nextent(item))) {
			if (item.classname == "zapper_switch")
				Bot_IndexTrap(item);
			if (Bot_IsPlace(item))
				bot_places[bot_place_count++] = item;
		}
	}
	for (float i = 0; i < bot_place_count; i++) {
		bot_known[(self.bot_slot - 1) * BOT_PLACES + i] = false;
		if (bot->skill == BOT_PRO || (bot->skill == BOT_REGULAR && random() < 0.5))
			Bot_Remember(bot, i);
	}
};

float(entity goal) Bot_Claimed =
{
	for (float i = 0; i < bot_count; i++) {
		bot_state *ally = &bots[i];
		if (ally->objective != goal && ally->anchor != goal && (ally->destination != goal || ally->blocked))
			continue;
		if (ally->actor != self && Bot_Alive(ally->actor))
			return true;
	}
	return false;
};

#include "bot_opening.qc"

#include "bot_explore.qc"

float(float weapon, float tier) Bot_Firepower =
{
	float delay = getWeaponDelay(weapon, FIRE) + WeaponCore_RechamberDelay(weapon);
	return getWeaponDamage(weapon, tier) * GetWeaponShotcount(weapon) / clamp(delay, 0.08, 3);
};

#include "bot_box.qc"

#include "bot_wall.qc"

float(entity machine) Bot_MachinePrice =
{
	if (Bot_IsMapTask(machine))
		return floor(machine.cost * game_modifiers.gameplay.global.all_items_cost_multiplier);
	if (machine.touch == MBOX_Touch)
		return MBOX_Price();
	if (machine.touch == WallWeapon_TouchTrigger) {
		if (WepDef_IsMeleeUpgrade(machine.weapon))
			return floor(machine.cost2 * game_modifiers.gameplay.global.all_items_cost_multiplier);
		float owned = machine.weapon == WALL_WEAPON_AMMO ? 1 : Weapon_PlayerHasWeapon(self, machine.weapon, true);
		if (owned)
			return WallWeapon_AmmoCost(machine, self, owned, IsPapWeapon(self.weapons[owned - 1].weapon_id));
		return floor(machine.cost * game_modifiers.gameplay.global.all_items_cost_multiplier);
	}
	if (machine.classname == "power_switch")
		return 0;
	if (machine.classname == "perk_pap")
		return PAP_GetCost(machine, self);
	return Gamemode_GetPerkMachinePrice(self, floor(machine.cost2 * game_modifiers.gameplay.global.all_items_cost_multiplier));
};

#include "bot_perks.qc"

float(entity machine, optional float saving) Bot_MachineValue =
{
	if (machine.classname == "power_switch") {
		if (isPowerOn || machine.activated || machine.touch != Power_Touch || Bot_Claimed(machine))
			return 0;
		return self.weapon == SPAWN_START_WEAPON ? 950 : 2050;
	}
	if (machine.classname != "perk_pap")
		return Bot_PerkValue(machine, saving);
	if (machine.papState)
		return machine.host == self ? 5000 : 0;
	if (!game_modifier_can_packapunch || !cvar("sv_magic") || (machine.requirespower && !isPowerOn) ||
		!self.weapon || self.weapon == SPAWN_START_WEAPON || Bot_Claimed(machine) || (!saving && self.points < Bot_MachinePrice(machine)))
		return 0;
	return PAP_CanUpgrade(self) ? 1950 : 0;
};

#include "bot_powerups.qc"

float(bot_state *bot, entity window, float distance) Bot_WindowValue =
{
	if (window.health == -10 || window.owner || Bot_YieldWindow(bot, window) || distance > 360 + bot->skill * 140 || Bot_Claimed(window))
		return 0;
	if (Bot_Alive(bot_host) && vlen(Bot_Center(window) - bot_host.origin) > 880 - bot->caution * 160)
		return 0;
	if (bot->skill && (!bot->anchor || bot->anchor == bot->avoided || vlen(bot->anchor.origin - self.origin) > 800 ||
		(rounds <= 1 && distance + 80 < vlen(bot->anchor.origin - self.origin))))
		bot->anchor = window;
	if (window.health < window.health_delay) {
		if (bot->contact <= 1 + bot->skill * 0.5)
			return 0;
		return 600 + bot->skill * 30 * (window.health_delay - window.health);
	}
	if (rounds <= 1 && Remaining_Zombies > 1 && window == bot->anchor &&
		Bot_CanGuard(bot) && vlen(window.hop_spot - self.origin) > 40)
		return 1000;
	if (window == bot->anchor && bot->skill && distance > 170)
		return 400;
	return 0;
};

//
// Bot_Plan(bot)
// Check up to two unknown locations for visibility per planning pass.
//
void(bot_state *bot) Bot_Plan =
{
	bot->next_plan = time + 0.75;
	float low = Bot_Ammo() <= (getWeaponAmmo(self.weapon) + getWeaponMag(self.weapon)) * 0.35;
	float save_opening_points = Bot_KeepStarter(bot);
	float power = Bot_Firepower(self.weapon, self.weapons[0].weapon_tier);
	float saving_box = Bot_SavingForBox(bot);
	float needs_ammo = Bot_NeedsAmmo();
	float shop_now = bot->skill && Bot_PurchaseWindow(bot, needs_ammo);
	float defer_refill = shop_now && !needs_ammo;
	// Leave room for the cost of a door on the way to Juggernog.
	float save = bot->skill && bot->jug && !(self.perks & P_JUG) &&
		cvar("sv_difficulty") != 3 && bot->jug.perk_purchase_count < bot->jug.perk_purchase_limit_coop &&
		Player_GetNumPerks(self) < game_modifiers.gameplay.perksacola.perk_purchase_limit;
	float saving_pack = bot->skill == BOT_PRO && bot->pack && game_modifier_can_packapunch &&
		isPowerOn && (self.perks & P_JUG) && !IsPapWeapon(self.weapon) && self.weapon != SPAWN_START_WEAPON &&
		self.points < Bot_MachinePrice(bot->pack) + 1500;
	float best = 0;
	entity choice = world;
	float traces = 2;
	float reserve = 0;
	entity short_goal = world;
	float shortfall = 501;
	entity repair_window = world;
	float repair_distance = 850;
	float repair_available = 0;
	float repair_budget = barricade_reward_maximum - self.barricade_reward;
	float can_scrounge = bot->skill == BOT_PRO && Remaining_Zombies == 1 && bot->contact > 4 &&
		(bot_catchup_round != rounds || bot_catchup_until > time + 4) && repair_budget >= 10 &&
		game_modifiers.gameplay.player.can_earn_score_from_sources_other_than_ai;
	bot->repair_for = world;
	float memory_start = (self.bot_slot - 1) * BOT_PLACES;
	float start = bot->cursor;
	for (float i = 0; i < bot_place_count; i++) {
		float index = start + i;
		if (index >= bot_place_count)
			index -= bot_place_count;
		entity item = bot_places[index];
		if (item.classname == "mystery_box_tp_spot") {
			if (!item.fire_sale_box)
				continue;
			item = item.fire_sale_box;
		}
		if (!Bot_IsPlace(item) || (item.classname == "window" && Bot_YieldWindow(bot, item)))
			continue;
		if (item.classname == "buy_weapon" && item.solid == SOLID_NOT && Gamemode_IsPartyMode())
			continue;
		vector point = Bot_Center(item);
		float distance = vlen(point - self.origin);
		if (distance > 1500 && !Bot_IsMachine(item))
			continue;
		float slot = memory_start + index;
		if (!bot_known[slot]) {
			if (!traces || distance > (low ? 1200 : 700))
				continue;
			// Chalk can sit flush with a solid brush. Look at the
			// near face of the trigger instead of inside the wall.
			vector eye = self.origin + self.view_ofs;
			traceline(eye, point + normalize(eye - point) * 8, true, self);
			traces--;
			bot->cursor = index + 1;
			if (trace_ent != item && trace_fraction < 1 && vlen(trace_endpos - point) > 12)
				continue;
			Bot_Remember(bot, index);
		}

		// A failed approach delays the route, not the savings plan.
		// Only budget for wall guns this bot has already discovered.
		if (!saving_box && item.classname == "buy_weapon" && bot_map_revision && power < 400 &&
			(bot->skill == BOT_PRO || (bot->skill == BOT_REGULAR && low))) {
			float price = Bot_UpgradeReserve(item, power);
			if (price && (!reserve || price < reserve))
				reserve = price;
		}
		if (item.classname == "door_nzp_cost" || !Bot_Known(slot) ||
			(item == bot->avoided && time < bot->avoid_until))
			continue;
		if (can_scrounge) {
			if (item.classname == "window" && item.health >= 0 && item.health < item.health_delay &&
				distance < 850 && !item.owner && !Bot_Claimed(item)) {
				repair_available += (item.health_delay - item.health) * 10;
				if (distance < repair_distance) {
					repair_window = item;
					repair_distance = distance;
				}
			} else if (distance < 850 && (item.touch == touch_perk || item.touch == PAP_Touch || item.touch == MBOX_Touch)) {
				float missing = Bot_MachinePrice(item) - self.points;
				if (missing > 0 && missing < shortfall && missing <= repair_budget &&
					(item.touch == MBOX_Touch ? (!item.boxstatus && !item.frame && time >= bot->next_spin) : Bot_MachineValue(item, true))) {
					short_goal = item;
					shortfall = missing;
				}
			}
		}
		float value = 0;
		if (item.touch == touch_perk && item.style == P_REVIVE && bot->skill && time < bot->recover_perks_until)
			continue;
		if (saving_pack && item.touch == touch_perk && item.style != P_DOUBLE)
			continue;
		if (save && item != bot->jug && item.touch == touch_perk &&
			self.points < Bot_MachinePrice(bot->jug) + 1000 + Bot_MachinePrice(item))
			continue;
		if (item.classname == "zapper_switch")
			value = (distance < 620 && !Bot_Claimed(item)) ? Bot_TrapValue(bot, item) : 0;
		else if (item.touch == MBOX_Touch)
			value = Bot_BoxValue(bot, item, distance);
		else if (item.classname == "perk_wunderfizz")
			value = Bot_FizzValue(bot, item);
		else if (Bot_IsMapTask(item))
			value = Bot_Claimed(item) ? 0 : Bot_MapTaskValue(bot, item, distance);
		else if (item.classname == "window")
			value = Bot_WindowValue(bot, item, distance);
		else if (item.classname == "buy_weapon") {
			// Keep the starting pistol for the opening wave while it
			// still has enough rounds to cover a breach at the window.
			if (save_opening_points && item.weapon != WALL_WEAPON_AMMO && !Weapon_PlayerHasWeapon(self, item.weapon, true))
				continue;
			// Keep the first wall gun fed while saving for a route and
			// a spin. Resume upgrades if it is close to running dry.
			if (saving_box && !low && item.weapon != WALL_WEAPON_AMMO && !Weapon_PlayerHasWeapon(self, item.weapon, true))
				continue;
			value = Bot_WallValue(item, low, power, bot->skill == BOT_PRO, defer_refill);
		} else if (item.touch != touch_perk || Bot_WantsPerk(bot, item.style, bot->jug != world))
			value = Bot_MachineValue(item);
		if (!value) {
			if (item == bot->destination) {
				bot->destination = world;
				bot->blocked = false;
			}
			continue;
		}
		if (bot->skill == BOT_PRO && item == bot->pack && !Bot_HasUpgrade(item)) {
			value += 650 + bot->caution * 250;
			// A shotgun can be worth upgrading even while looking for
			// a better gun for the other slot.
			if (!W_SpreadAffectedByADS(self.weapon))
				value += 240;
			else if (bot->box_rolls && Bot_BoxRating(self.weapon, self.weapons[0].weapon_tier) >= 2200)
				value += 850;
			if (self.weapon == bot->box_upgrade && (Remaining_Zombies <= 1 || Bot_QuietWave()))
				value += 1050;
			if (!Bot_Ammo() && Bot_BoxRating(self.weapon, self.weapons[0].weapon_tier) >= 1000)
				value += 1050;
		}
		if (bot->skill && item.touch == PAP_Touch && !Bot_HasUpgrade(item) &&
			Bot_BoxRating(self.weapon, self.weapons[0].weapon_tier) >= 1250 && shop_now)
			value += 750;
		if (save && item.touch == MBOX_Touch && !saving_box && !Bot_OwnsRoll(item) &&
			fire_sale_finished <= time && self.points < Bot_MachinePrice(bot->jug) + Bot_MachinePrice(item))
			value -= 400 + bot->caution * 250;
		if (save && item == bot->jug)
			value += 1200 + bot->caution * 250;
		if (save && item.touch == Power_Touch && !saving_box && !low && self.weapon != SPAWN_START_WEAPON)
			value += 750 + bot->caution * 250;
		if (bot->skill && Remaining_Zombies > 6 && !Bot_QuietWave() && !needs_ammo &&
			((item.touch == MBOX_Touch && !Bot_OwnsRoll(item)) || item.touch == touch_perk ||
			(item.touch == PAP_Touch && !Bot_HasUpgrade(item))))
			value -= bot->skill == BOT_REGULAR ? 1100 : 600 + bot->caution * 200;
		if (item == bot->destination)
			value += 350;
		value -= clamp(distance * 0.6, 0, 600);
		if (item == bot->objective)
			value += 100;
		if (value > best) {
			best = value;
			choice = item;
		}
	}
	// Dropped parts are recreated as new edicts. Consult the live
	// inventory instead of putting those edicts in the map cache.
	if (bot->skill && inventory_part_count) {
		for (float i = 1; i <= inventory_part_count; i++) {
			entity part = inventory_parts[i].pickup;
			if (!part || Bot_Claimed(part))
				continue;
			float distance = vlen(part.origin - self.origin);
			if (distance > 360)
				continue;
			float value = Bot_MapTaskValue(bot, part, distance) - distance;
			if (value > best && Bot_TaskVisible(part, part.origin)) {
				best = value;
				choice = part;
			}
		}
	}
	if (best < 1450 && short_goal && repair_window && shortfall <= repair_available) {
		choice = repair_window;
		bot->repair_for = short_goal;
		best = 1450;
	}
	float repair_earnings = clamp(repair_available, 0, clamp(repair_budget, 0, 500));

	entity drop = world;
	while ((drop = find(drop, classname, "item_powerup"))) {
		float range = vlen(drop.origin - self.origin);
		if (drop.touch != PU_Touch || range > 480 || Bot_Claimed(drop) ||
			(drop == bot->avoided && time < bot->avoid_until))
			continue;
		float priority = Bot_DropValue(bot, drop, low) - range;
		if (priority > best) {
			traceline(self.origin + self.view_ofs, drop.origin, true, self);
			if (trace_fraction < 1)
				continue;
			best = priority;
			choice = drop;
		}
	}
	// After a lull, send one idle teammate toward each nearby noise.
	// Outside attackers are approached from inside their window. Never
	// aim or shoot at an unseen enemy based on this estimate.
	if (time >= bot->search_after && best < 800 && Bot_Ammo()) {
		for (float i = 0; i < bot_hostile_count; i++) {
			entity noise = bot_hostiles[i];
			if (!Bot_Hostile(noise) || (noise == bot->avoided && time < bot->avoid_until))
				continue;
			float distance = vlen(noise.origin - self.origin);
			float interest = 900 - distance * 0.4;
			if (interest <= best || distance > 960 + bot->skill * 128 || Bot_Claimed(noise))
				continue;
			if (human_count && bot->skill && noise.outside == true && Bot_YieldWindow(bot, Bot_OutdoorPost(noise, bot->skill)))
				continue;
			best = interest;
			choice = noise;
		}
	}
	// Save enough for the intended purchase. Never trade a necessary
	// refill for a speculative opening. Unfamiliar bots can explore
	// a doorway they have seen without knowing what is behind it.
	entity nearby_door = world;
	if (!low && Bot_FirstDoorGap(bot) && choice.classname != "item_powerup" &&
		!Bot_HasUpgrade(choice) && !Bot_OwnsRoll(choice))
		nearby_door = Bot_FindDoor(bot, world, self.points - reserve, bot->skill == BOT_PRO ? 240 : 144);
	if (nearby_door) {
		choice = nearby_door;
	} else if (bot->destination && choice == bot->destination && bot->blocked) {
		float budget = self.points - Bot_MachinePrice(choice) - reserve;
		// An armed bot can earn the rest of the purchase price after
		// opening the first route to a major upgrade.
		float first_upgrade_route = !low && bot->skill && !bot_map_revision &&
			(choice.touch == MBOX_Touch || choice == bot->jug || choice.touch == PAP_Touch);
		if (first_upgrade_route)
			budget = self.points - reserve;
		else if (saving_box && !low && choice.touch == MBOX_Touch)
			budget = self.points - 350;
		entity gate = Bot_FindDoor(bot, choice, budget);
		if (!gate && first_upgrade_route && repair_window) {
			entity saving_gate = Bot_FindDoor(bot, choice, budget + repair_earnings);
			if (saving_gate) {
				gate = repair_window;
				bot->repair_for = saving_gate;
			}
		}
		if (gate)
			choice = gate;
		else {
			Bot_Avoid(bot, choice);
			bot->destination = choice = world;
			bot->blocked = false;
		}
	} else if (bot->objective.classname == "door_nzp_cost" && !low && Bot_CanBuyDoor(bot->objective)) {
		// Finish the approach after interruptions. A fresh search or
		// repair job can wait once this bot has committed to the door.
		choice = bot->objective;
	} else if ((best < 850 || (bot->skill && choice.classname == "window" && !bot->repair_for)) &&
		!low && time >= bot->next_explore &&
		!bot->target && bot->contact > 3 && (bot->skill ? rounds > 1 : self.weapon != SPAWN_START_WEAPON)) {
		// A loaded gun can carry us through the first opening. Keep
		// some cash for resupply once more of the map is accessible.
		float explore_budget = self.points - (bot->skill && !bot_map_revision ? reserve : qc_max(300, reserve));
		entity entrance = Bot_FindDoor(bot, world, explore_budget);
		if (entrance) {
			choice = entrance;
		} else if (can_scrounge && repair_window && !bot->repair_for) {
			entrance = Bot_FindDoor(bot, world, explore_budget + repair_earnings);
			if (entrance) {
				choice = repair_window;
				bot->repair_for = entrance;
			}
		}
	}
	if (choice != bot->objective) {
		bot->objective = choice;
		bot->give_up = time + 8;
		bot->goal_origin = self.origin;
		if (choice.classname == "door_nzp_cost") {
			bot->door_face = 0;
			Bot_SetDoorApproach(bot, choice);
		}
	}
	BotChat_Shop(bot);
};

float(bot_state *bot) Bot_PursueGoal =
{
	if (self.isBuying || WepDef_IsTemporary(self.weapon))
		return false;
	// Screen the downed player from a little way out. Leave the
	// trigger clear and keep shooting until a rescue window opens.
	if (bot->cover && bot->cover.downed && vlen(bot->cover.origin - self.origin) < (bot->skill == BOT_PRO ? 460 : 750) && !bot->target && bot->contact > 2 && Bot_Ammo() &&
		!Bot_HasUpgrade(bot->objective) && !Bot_OwnsRoll(bot->objective) &&
		(bot->cover != bot->avoided || time >= bot->avoid_until)) {
		bot->action = "cover";
		if (vlen(bot->cover.origin - self.origin) > 300 + bot->caution * 40)
			Bot_Approach(bot, bot->cover, bot->cover.origin);
		return true;
	}
	if (bot->cross_until > time && vlen(bot->exit_point - self.origin) > 26) {
		bot->action = "explore";
		Bot_Steer(bot, bot->exit_point - self.origin);
		return true;
	}
	bot->cross_until = 0;
	entity promised = BotChat_DoorGoal(bot);
	if (promised) {
		if (BotChat_DoorPaused())
			return true;
		if (bot->objective != promised) {
			bot->objective = promised;
			bot->door_face = 0;
			Bot_SetDoorApproach(bot, promised);
		}
		return Bot_OpenDoor(bot, promised);
	}
	entity turn_box = BotChat_BoxGoal();
	if (turn_box && bot->contact > 2.8 && !Bot_OwnsRoll(bot->objective)) {
		bot->objective = turn_box;
		return Bot_PlayBox(bot, turn_box);
	}
	if (time >= bot->next_plan)
		Bot_Plan(bot);
	entity item = bot->objective;
	if (item.classname == "window" && Bot_YieldWindow(bot, item))
		item = bot->objective = world;
	// Rejoin the host after a room change. Ammo and upgrades can
	// justify a detour, an old window assignment cannot.
	if (!item || item.classname == "window") {
		// A quiet last enemy can be beyond hearing range on a large map.
		// Sweep known rooms instead of repeatedly regrouping at spawn.
		if (bot->skill == BOT_PRO && Remaining_Zombies > 0 && Remaining_Zombies <= 3 &&
			!bot->target && time > bot->search_after + 12 && bot->contact > 4) {
			if (Bot_Scout(bot))
				return true;
		}
		if (bot->next_explore <= time && Bot_Alive(bot_host) && vlen(bot_host.origin - self.origin) > 880 - bot->caution * 160 &&
			(bot_host != bot->avoided || time >= bot->avoid_until)) {
			bot->action = "regroup";
			bot->anchor = bot->objective = world;
			Bot_Approach(bot, bot_host, bot_host.origin);
			return true;
		}
	}
	if (!item) {
		if (!bot->target && bot->skill != BOT_PRO && bot->contact > 4)
			return Bot_Scout(bot);
		return false;
	}
	if (item.iszomb && (!Bot_Hostile(item) || bot->target ||
		(human_count && bot->skill && item.outside && Bot_YieldWindow(bot, Bot_OutdoorPost(item, bot->skill))))) {
		bot->objective = world;
		return false;
	}
	if (item.classname == "item_powerup" && !Bot_DropValue(bot, item, false)) {
		bot->objective = world;
		return false;
	}
	// A long but valid route can take multiple planning periods. Only
	// an actual failed route query warrants spending money on a door.
	if (time > bot->give_up && vlen(self.origin - bot->goal_origin) > 192) {
		bot->goal_origin = self.origin;
		bot->give_up = time + 8;
	}
	// Travel is finished once our weapon is in the machine. Its own
	// pickup expiry now determines how long the claim is valid.
	float fizz = item.classname == "perk_wunderfizz";
	float paid = Bot_HasUpgrade(item) || Bot_OwnsRoll(item) || (fizz && item.enemy == self);
	if ((!paid && time > bot->give_up) || (!item.iszomb && !Bot_IsPlace(item) &&
		item.touch != Inventory_Touch && item.classname != "item_powerup")) {
		Bot_Avoid(bot, item);
		if (bot->destination == item)
			bot->destination = world;
		bot->objective = world;
		bot->next_plan = 0;
		return false;
	}
	if (Bot_IsMapTask(item))
		return Bot_DoMapTask(bot, item);
	if (item.classname == "zapper_switch") {
		bot->action = "trap";
		if (vlen(item.origin - self.origin) > 42) {
			Bot_Approach(bot, item, item.origin);
			return true;
		}
		if (!Bot_TrapValue(bot, item)) {
			bot->objective = world;
			return false;
		}
		Bot_Steer(bot, item.origin - self.origin);
		if (Bot_Face(item.origin, 65) && !(self.semi_actions & SEMIACTION_USE)) {
			self.last_looked_ent = item;
			self.button7 = true;
		}
		return true;
	}
	if (item.touch == MBOX_Touch)
		return Bot_PlayBox(bot, item);
	if (fizz && (!Bot_FizzValue(bot, item) || (paid && item.state == FIZZ_SPINNING)))
		return false;
	if (item.iszomb) {
		bot->action = "search";
		vector source = item.origin;
		if (item.outside && item.goalentity.classname == "window")
			source = item.goalentity.hop_spot;
		Bot_Approach(bot, item, source);
		return true;
	}
	if (item.classname == "door_nzp_cost") {
		if (bot->target && bot->contact < 3 && !(Bot_FirstDoorGap(bot) && vlen(bot->entry - self.origin) < 120))
			return false;
		return Bot_OpenDoor(bot, item);
	}
	if (item.classname == "perk_pap" && !Bot_MachineValue(item)) {
		bot->objective = world;
		bot->next_plan = 0;
		return false;
	}
	if (paid && item.papState == 1) {
		bot->action = "upgrading";
		return true;
	}
	vector point = Bot_Center(item);
	float distance = vlen(point - self.origin);
	if (bot->target && Bot_Ammo() && !(paid && distance < 64)) {
		if ((item.classname == "window" && !bot->repair_for) || bot->contact < 2)
			return false;
		// A small magazine can strand us in a long reload. Keep
		// moving toward a better wall gun while firing at distant threats.
		float upgrade = bot->repair_for || fizz || item.classname == "perk_pap" || (bot->skill == BOT_PRO && (item == bot->jug || item.style == P_DOUBLE)) ||
			(item.classname == "buy_weapon" && (getWeaponMag(self.weapon) <= 8 ||
			(bot->skill == BOT_PRO && !Weapon_PlayerHasWeapon(self, item.weapon, true))));
		if (!upgrade && distance > 80 && self.weapon != SPAWN_START_WEAPON &&
			self.weapons[0].weapon_reserve > getWeaponAmmo(self.weapon) * 0.35)
			return false;
	}
	if (item.classname == "window" && item.health >= item.health_delay &&
		rounds <= 1 && Remaining_Zombies > 1 && !bot->target && Bot_CanGuard(bot)) {
		if (vlen(item.hop_spot - self.origin) > 32) {
			bot->action = "guard";
			Bot_Approach(bot, item, item.hop_spot);
			return true;
		}
		return false;
	}
	if (item.classname == "window" && (bot->contact <= 1 + bot->skill * 0.5 ||
		(item.health >= item.health_delay && distance < 160)))
		return false;
	// Approach while fighting, but wait for a gap before depositing
	// the gun. Otherwise the walk itself uses up the intermission.
	float urgent_purchase = (item.touch == PAP_Touch && Bot_NeedsAmmo()) ||
		(item.touch == touch_perk && item.style == P_JUG && self.health < self.max_health * 0.65);
	if (distance < 64 && ((!paid && (item.touch == PAP_Touch || item.touch == touch_perk || fizz)) ||
		(fizz && bot->contact < 2)) && !Bot_PurchaseWindow(bot, urgent_purchase))
		return false;
	bot->action = item.classname == "window" ? "barricade" : "supply";
	if (distance < 64 && item.classname != "item_powerup") {
		if (item.touch == WallWeapon_TouchTrigger) {
			if (Bot_UseWall(bot, item, point, 55) && self.button4)
				return true;
		} else if (Bot_Face(point, 55)) {
			self.last_looked_ent = item;
			self.button7 = true;
		}
		if (distance <= 24 || (self.semi_actions & SEMIACTION_USE))
			return true;
	}
	Bot_Approach(bot, item, point);
	return true;
};
