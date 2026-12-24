/*
	server/ai/bots/bot_traps.qc

	Electric trap switches and damage volumes.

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

// Cache one hazard per circuit. Opposite switches share the same field.
#define BOT_TRAPS 16
var struct bot_circuit {
	entity control;
	vector low;
	vector high;
} bot_traps[BOT_TRAPS];
float bot_trap_count;

void(entity control) Bot_IndexTrap =
{
	if (!control.zappername || bot_trap_count >= BOT_TRAPS)
		return;
	for (float i = 0; i < bot_trap_count; i++)
		if (bot_traps[i].control.zappername == control.zappername)
			return;
	entity node = world;
	vector low = '99999 99999 99999';
	vector high = '-99999 -99999 -99999';
	while ((node = find(node, zappername, control.zappername))) {
		if (node.classname != "zapper_node" && node.classname != "zapper_field")
			continue;
		vector a = node.origin - '20 20 20';
		vector b = node.origin + '20 20 20';
		if (node.classname == "zapper_field") {
			a = node.origin + node.mins;
			b = node.origin + node.maxs;
		}
		low_x = -qc_max(-low_x, -a_x);
		low_y = -qc_max(-low_y, -a_y);
		low_z = -qc_max(-low_z, -a_z);
		high_x = qc_max(high_x, b_x);
		high_y = qc_max(high_y, b_y);
		high_z = qc_max(high_z, b_z);
	}
	if (low_x > high_x)
		return;
	bot_traps[bot_trap_count].control = control;
	bot_traps[bot_trap_count].low = low - '20 20 32';
	bot_traps[bot_trap_count].high = high + '20 20 24';
	bot_trap_count++;
};

float(float index, vector point) Bot_InField =
{
	vector a = point - bot_traps[index].low;
	vector b = bot_traps[index].high - point;
	return a_x >= 0 && a_y >= 0 && a_z >= 0 && b_x >= 0 && b_y >= 0 && b_z >= 0;
};

float(bot_state *bot, float index) Bot_TrapClear =
{
	if (!bot->skill)
		return true;
	entity player = world;
	while ((player = find(player, classname, "player"))) {
		if (player.is_spectator)
			continue;
		if (Bot_InField(index, player.origin) || Bot_InField(index, player.origin + player.velocity * 0.35))
			return false;
	}
	return true;
};

float(bot_state *bot, entity control) Bot_TrapValue =
{
	if (control.touch != zapper_touch || control.state || (control.requirespower && !isPowerOn) ||
		self.points < Zapper_Price(control) || rounds < 5 || Remaining_Zombies < 5)
		return 0;
	for (float i = 0; i < bot_trap_count; i++) {
		if (bot_traps[i].control.zappername != control.zappername)
			continue;
		vector center = (bot_traps[i].low + bot_traps[i].high) * 0.5;
		float count = 0;
		for (float j = 0; j < bot_hostile_count; j++) {
			entity enemy = bot_hostiles[j];
			if (!Bot_Hostile(enemy) || enemy.outside || enemy.electro_targeted)
				continue;
			vector delta = enemy.origin - center;
			if (delta * delta < 560 * 560 && fabs(delta_z) < 100)
				count++;
		}
		if (count < (rounds >= 10 ? 2 : 3))
			return 0;
		if (Bot_TrapClear(bot, i))
			return 2850;
	}
	return 0;
};

//
// Bot_UsePassingTrap(bot)
// Check nearby switches while following a retreat route.
//
float(bot_state *bot) Bot_UsePassingTrap =
{
	if (!bot_trap_count || bot->skill != BOT_PRO || bot->nearest < 105 ||
		bot->move == '0 0 0' || self.isBuying)
		return false;
	if (time >= bot->next_combat_switch) {
		bot->next_combat_switch = time + 0.45;
		bot->combat_switch = world;
		float best_distance = 72;
		for (float i = 0; i < bot_place_count; i++) {
			entity candidate = bot_places[i];
			if (candidate.touch != zapper_touch || !bot_known[(self.bot_slot - 1) * BOT_PLACES + i])
				continue;
			vector to_candidate = candidate.origin - self.origin;
			float candidate_distance = vlen(to_candidate);
			if (candidate_distance >= best_distance ||
				(candidate_distance > 24 && to_candidate * bot->move < candidate_distance * 0.5))
				continue;
			if (!Bot_TrapValue(bot, candidate))
				continue;
			bot->combat_switch = candidate;
			best_distance = candidate_distance;
		}
	}
	entity control = bot->combat_switch;
	if (!control || control.touch != zapper_touch || control.state)
		return false;
	vector offset = control.origin - self.origin;
	float distance = vlen(offset);
	if (distance > 72)
		return false;
	if (distance <= 25) {
		if (!(self.semi_actions & SEMIACTION_USE) && Bot_TrapValue(bot, control)) {
			if (Bot_Face(control.origin, 80)) {
				self.last_looked_ent = control;
				self.button7 = true;
				bot->action = "trap";
				return true;
			}
		}
		return false;
	}
	offset_z = 0;
	vector heading = normalize(offset);
	if (heading * bot->move > 0.55 && Bot_CircuitEntry(bot, self.origin + heading * 64) > 52) {
		if (Bot_CanStep(heading))
			bot->move = heading;
	}
	return false;
};

void(bot_state *bot) Bot_AvoidFields =
{
	for (float i = 0; i < bot_trap_count; i++) {
		entity control = bot_traps[i].control;
		if (!control.state)
			continue;
		vector ahead = self.origin + bot->move * 48;
		if (!Bot_InField(i, ahead) || Bot_InField(i, self.origin))
			continue;
		if (bot->encounter != control) {
			bot->encounter = control;
			bot->risk_trap = !bot->skill && random() < 0.3;
		}
		if (bot->risk_trap)
			return;
		vector heading = bot->move;
		vector side = [-heading_y, heading_x, 0] * bot->side;
		bot->move = '0 0 0';
		if (!Bot_InField(i, self.origin + side * 48) && Bot_CanStep(side))
			bot->move = side;
		bot->action = "avoid trap";
		return;
	}
	if (bot->encounter) {
		if (!bot->encounter.state || vlen(self.origin - bot->encounter.origin) > 360)
			bot->encounter = world;
	}
};
