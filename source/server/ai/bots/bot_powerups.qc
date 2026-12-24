/*
	server/ai/bots/bot_powerups.qc

	Power-up timing and pickup routes.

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
// Bot_DropValue(bot, drop, low)
// Score a pickup based on ammunition and the remaining wave.
//
float(bot_state *bot, entity drop, float low) Bot_DropValue =
{
	if (drop.touch != PU_Touch)
		return 0;
	if (bot->skill && current_gamemode == GAMEMODE_GUNGAME && drop.walktype == PU_UPGRADEWEAPON)
		return 4100;
	if (bot->skill && Gamemode_IsPartyMode() && drop.walktype == PU_FREEPERK)
		return 3000;
	if (drop.walktype == PU_NUKE && BotChat_LeaveNuke()) {
		BotChat_SawNuke(drop);
		return 0;
	}
	if (drop.walktype == PU_MAXAMMO) {
		if (bot->skill && bot->contact > 4 && vlen(drop.origin - self.origin) < 230)
			BotChat_AmmoWindow(drop, self);
		if (BotChat_DelayAmmo(drop))
			return 0;
	}
	// Keep early kills for points. Pros also save timed bonuses for
	// the next wave, but take them before the last rapid flashes.
	if (bot->skill && drop.walktype == PU_NUKE && rounds <= 10 && Remaining_Zombies > 3)
		return 0;
	if (bot->skill == BOT_PRO && (drop.walktype == PU_INSTAKILL || drop.walktype == PU_DOUBLEPTS) &&
		Remaining_Zombies <= 5 && drop.hitcount < 25)
		return 0;
	if (drop.walktype == PU_MAXAMMO && low)
		return 3700;
	return 2000;
};

//
// Bot_ReachCombatDrop(bot)
// Only divert to a nearby drop along the escape route.
//
float(bot_state *bot) Bot_ReachCombatDrop =
{
	if (bot->skill != BOT_PRO || !bot->target || bot->move == '0 0 0')
		return false;
	if (time >= bot->next_combat_drop) {
		bot->next_combat_drop = time + 0.45;
		bot->combat_drop = world;
		float best = 0;
		float low = Bot_Ammo() < getWeaponAmmo(self.weapon) * 0.4;
		entity drop = world;
		while ((drop = find(drop, classname, "item_powerup"))) {
			if (drop.walktype != PU_NUKE && drop.walktype != PU_INSTAKILL &&
				(drop.walktype != PU_MAXAMMO || !low))
				continue;
			vector offset = drop.origin - self.origin;
			float distance = vlen(offset);
			if (distance > 140 || fabs(offset_z) > 48 || offset * bot->move < 0)
				continue;
			float score = Bot_DropValue(bot, drop, low);
			if (score <= 0 || score - distance <= best)
				continue;
			bot->combat_drop = drop;
			best = score - distance;
		}
	}
	entity target_drop = bot->combat_drop;
	if (target_drop.touch != PU_Touch)
		return false;
	vector heading = target_drop.origin - self.origin;
	heading_z = 0;
	if (vlen(heading) > 150 || heading * bot->move < 0)
		return false;
	heading = normalize(heading);
	if (Bot_CircuitEntry(bot, self.origin + heading * 64) < 40 || !Bot_CanStep(heading))
		return false;
	bot->move = heading;
	bot->action = "powerup";
	return true;
};
