/*
	server/ai/bots/bot_perks.qc

	Perk priorities and Wunderfizz offers.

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
// Bot_PerkPriority(perk)
// Use the standard priority for perks without a specific role.
//
float(float perk) Bot_PerkPriority =
{
	if (perk == P_JUG)
		return cvar("sv_difficulty") == 3 ? 0 : 2100;
	if (perk == P_DOUBLE)
		return 1650;
	if (perk == P_SPEED || perk == P_STAMIN)
		return 1500;
	if (perk == P_REVIVE) {
		float need = 0;
		for (float i = 0; i < bot_count; i++) {
			entity teammate = bots[i].actor;
			if (teammate != self)
				need += teammate.downs + teammate.downed;
		}
		return 1300 + clamp(need * 125, 0, 750);
	}
	return 1200;
};

float(bot_state *bot, float perk, float reserve_jug) Bot_WantsPerk =
{
	if (!perk || (self.perks & perk))
		return false;
	float remaining = game_modifiers.gameplay.perksacola.perk_purchase_limit - Player_GetNumPerks(self);
	if (remaining <= 0)
		return false;
	if (!bot->skill)
		return true;
	float interest = Bot_PerkPriority(perk);
	if (perk == P_REVIVE && time < bot->recover_perks_until)
		return false;
	if (reserve_jug && !(self.perks & P_JUG) && cvar("sv_difficulty") != 3 && remaining <= 1)
		return perk == P_JUG;
	return interest >= (remaining <= 1 ? 1500 : 1200);
};

float(entity perk, optional float saving) Bot_PerkValue =
{
	if ((self.perks & perk.style) || (perk.requirespower && !isPowerOn) || !cvar("sv_magic") ||
		perk.perk_purchase_count >= perk.perk_purchase_limit_coop ||
		Player_GetNumPerks(self) >= game_modifiers.gameplay.perksacola.perk_purchase_limit ||
		(!saving && self.points < Bot_MachinePrice(perk)))
		return 0;
	return Bot_PerkPriority(perk.style);
};

//
// Bot_FizzValue(bot, machine)
// Compare desirable offers against all eligible perks.
//
float(bot_state *bot, entity machine) Bot_FizzValue =
{
	if (machine != fizz_active || !cvar("sv_magic") || (num_power_switches && !isPowerOn))
		return 0;
	float reserve_jug = bot->jug || (machine.fizz_perks & P_JUG);
	if (machine.enemy == self && machine.state == FIZZ_OFFER) {
		if (Bot_WantsPerk(bot, machine.fizz_result, reserve_jug))
			return 5000;
		bot->next_fizz = machine.ltime + 20;
		return 0;
	}
	if (machine.state == FIZZ_SPINNING && machine.enemy == self)
		return 2500;
	float price = Gamemode_GetPerkMachinePrice(self, floor(machine.cost * game_modifiers.gameplay.global.all_items_cost_multiplier));
	if (machine.state != FIZZ_IDLE || time < bot->next_fizz || self.points < price || Bot_Claimed(machine))
		return 0;
	float available = Fizz_AvailablePerks(machine, self);
	float wanted = 0;
	float offers = 0;
	for (float i = 0; i < perk_bottles.length; i++) {
		float perk = perk_bottles[i].perk;
		if (!(available & perk))
			continue;
		offers++;
		if (Bot_WantsPerk(bot, perk, reserve_jug))
			wanted++;
	}
	if (!wanted || (bot->skill == BOT_PRO && wanted * 3 < offers && self.points < price * 3))
		return 0;
	return 1600 + 500 * wanted / offers;
};
