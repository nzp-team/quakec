/*
	server/ai/bots/bot_opening.qc

	Early round melee and barricade defense.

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

float(bot_state *bot) Bot_CanGuard =
{
	return bot->skill && !bot->inside_danger && !bot->rescue &&
		!self.firer && !self.isBuying && self.health >= self.max_health * 0.6 &&
		self.weapon && !WepDef_IsTemporary(self.weapon) && game_modifiers.gameplay.player.can_use_melee &&
		!cvar("sv_headshotonly");
};

float(bot_state *bot) Bot_OpeningEconomy =
{
	if (bot->skill && current_gamemode == GAMEMODE_STICKSNSTONES && self.weapons[0].weapon_reserve < 3)
		return true;
	return bot->skill && (rounds <= 1 || (rounds <= (bot->skill == BOT_PRO ? 3 : 2) &&
		instakill_finished <= time));
};

float(entity enemy) Bot_KnifeInReach =
{
	vector eye = self.origin + self.view_ofs;
	makevectors(self.v_angle);
	traceline(eye, eye + v_forward * WepDef_GetWeaponMeleeRange(self.weapon), 0, self);
	return (trace_ent == enemy || trace_ent.owner == enemy) && trace_endpos_z <= eye_z + 15;
};

float(bot_state *bot) Bot_RetreatFromWindow =
{
	entity enemy = bot->window_threat;
	if (time >= bot->window_safe_after || !Bot_Hostile(enemy) || enemy.outside != true)
		return false;
	bot->action = "window retreat";
	vector gap = Bot_Center(self) - enemy.origin;
	float safe_distance = ZOMBIE_WINDOW_SWIPE_RADIUS + 16;
	if (gap * gap < safe_distance * safe_distance || bot->inside_danger) {
		gap_z = 0;
		bot->pressure += normalize(gap) * 200;
		Bot_Evade(bot, '0 0 0');
	}
	return true;
};

float(bot_state *bot) Bot_OpeningKnife =
{
	entity enemy = bot->target;
	float first_wave = Bot_RoundOneMelee(bot);
	if (!Bot_OpeningEconomy(bot) || !enemy || enemy.classname != "ai_zombie" ||
		enemy.outside || bot->rescue || self.firer || self.isBuying || !self.weapon || WepDef_IsTemporary(self.weapon) ||
		(!first_wave && self.health < self.max_health * 0.85) || !game_modifiers.gameplay.player.can_use_melee ||
		cvar("sv_headshotonly") || vlen(enemy.origin - self.origin) > 120)
		return false;
	float lethal_knife = enemy.health <= WepDef_CalculateMeleeDamage(self.weapon, self.has_bowie_knife);
	for (float i = 0; i < bot_hostile_count; i++) {
		entity other_enemy = bot_hostiles[i];
		if (other_enemy == enemy || !Bot_Hostile(other_enemy) || other_enemy.outside == true)
			continue;
		float distance = vlen(other_enemy.origin - self.origin);
		if (first_wave) {
			float followup = Bot_ContactTime(other_enemy, distance);
			if (followup < (bot->skill == BOT_PRO ? 1.35 : 1.75))
				return false;
		} else if (distance < 240)
			return false;
	}
	if (!lethal_knife) {
		if (!first_wave && self.weapon == SPAWN_START_WEAPON && bot->nearest > 98 && Bot_ClearShot(enemy, false, true)) {
			bot->headshot = false;
			bot->action = "soften";
			self.button0 = Bot_Face(Bot_AimPoint(enemy, false), 60) && time >= bot->fire_after;
			return true;
		}
		return false;
	}
	if (self.knife_delay > time || self.new_anim_stop || self.new_anim2_stop)
		return false;
	if (self.zoom)
		W_AimOut();
	if (self.zoom || !Bot_Face(Bot_AimPoint(enemy, false), 60))
		return false;
	if (!Bot_KnifeInReach(enemy)) {
		// Step back if the blade is obstructed at swipe range. Give
		// a single slow walker time to close the last few steps.
		if (bot->nearest <= 86 || Bot_ThreatSpeed(enemy) > 60 || !Bot_ClearShot(enemy, false, true))
			return false;
		bot->action = "guard";
		return true;
	}
	bot->action = "knife";
	self.button6 = !(self.semi_actions & SEMIACTION_MELEE);
	return true;
};

//
// Bot_GuardPost(bot, enemy)
// A zombie climbing through a window has outside set to 2.
//
entity(bot_state *bot, entity enemy) Bot_GuardPost =
{
	if (!enemy || enemy.outside != true || !Bot_CanGuard(bot))
		return world;
	entity window = Bot_OutdoorPost(enemy, bot->skill);
	if (!window || window.health <= 0 || Bot_YieldWindow(bot, window) ||
		(enemy.health > WepDef_CalculateMeleeDamage(self.weapon, self.has_bowie_knife) &&
		(rounds <= 1 || self.weapon != SPAWN_START_WEAPON || window.health < 3 || !Bot_Ammo())))
		return world;
	if (window == bot->avoided && time < bot->avoid_until)
		return world;
	float distance = vlen(window.hop_spot - self.origin);
	float range = bot->skill == BOT_PRO ? 600 : 400;
	if (rounds > 1)
		range = bot->skill == BOT_PRO ? 260 : 150;
	if (distance >= range)
		return world;
	for (float i = 0; i < bot_count; i++) {
		bot_state *teammate = &bots[i];
		if (teammate->actor != self && Bot_Alive(teammate->actor) && teammate->anchor == window &&
			teammate->knife_until > time && Bot_Hostile(teammate->knife_target))
			return world;
	}
	return window;
};

float(bot_state *bot) Bot_GuardWindow =
{
	if (!Bot_CanGuard(bot))
		return false;
	entity enemy = world;
	entity window = world;
	float best = 99999;
	// Include the gun target and the current assignment, even when
	// line of sight through the boards temporarily drops.
	for (float i = -2; i < bot_hostile_count; i++) {
		entity attacker = i == -2 ? bot->target : (i == -1 ? bot->knife_target : bot_hostiles[i]);
		if ((!Bot_Hostile(attacker) && attacker != bot->target) || !attacker ||
			(attacker == bot->knife_target && bot->knife_until <= time) ||
			vlen(attacker.origin - self.origin) > (rounds <= 1 ? 800 : 380))
			continue;
		entity post = Bot_GuardPost(bot, attacker);
		if (!post)
			continue;
		float cost = vlen(post.hop_spot - self.origin) + vlen(post.origin - attacker.origin) * 0.65;
		// The first zombie in the queue can actually be reached
		// through the opening. The others can take its place.
		if (post.box1owner == attacker)
			cost -= 110;
		if (attacker == bot->knife_target)
			cost -= 65;
		if (cost < best) {
			best = cost;
			enemy = attacker;
			window = post;
		}
	}
	if (!window)
		return false;
	if (bot->knife_target != enemy) {
		bot->knife_target = enemy;
		bot->knife_until = time + (bot->skill == BOT_REGULAR ? 5 : 10) +
			vlen(window.hop_spot - self.origin) / 120;
	}
	if (time >= bot->knife_until)
		return false;

	bot->action = "guard";
	bot->anchor = window;
	bot->target = enemy;
	if (self.zoom)
		W_AimOut();
	vector point = Bot_AimPoint(enemy, false);
	float facing = Bot_Face(point, 23 + bot->skill * 19);
	float reach = WepDef_GetWeaponMeleeRange(self.weapon);
	vector eye = self.origin + self.view_ofs;
	float lethal_knife = enemy.health <= WepDef_CalculateMeleeDamage(self.weapon, self.has_bowie_knife);
	if (facing && lethal_knife && vlen(point - eye) < reach + 24) {
		if (Bot_KnifeInReach(enemy)) {
			if (!self.zoom && !self.new_anim_stop && !self.new_anim2_stop &&
				time >= bot->fire_after && time >= self.knife_delay && !(self.semi_actions & SEMIACTION_MELEE)) {
				bot->action = "knife";
				self.button6 = true;
				return true;
			}
		}
	}
	vector gap = Bot_Center(self) - enemy.origin;
	if (gap * gap <= ZOMBIE_WINDOW_SWIPE_RADIUS * ZOMBIE_WINDOW_SWIPE_RADIUS) {
		bot->window_threat = enemy;
		bot->window_safe_after = time + (bot->skill == BOT_REGULAR ? 0.9 : 0.6);
		return Bot_RetreatFromWindow(bot);
	}
	if (!lethal_knife && facing && vlen(point - eye) < 190 && Bot_ClearShot(enemy, false, false)) {
		bot->headshot = false;
		bot->action = "soften";
		self.button0 = time >= bot->fire_after;
		return true;
	}
	// Stay on the player side even if the target is still walking in.
	vector landing = window.hop_spot;
	if (vlen(landing - self.origin) < 42) {
		vector offset = window.origin - landing;
		offset_z = 0;
		vector closer = landing + normalize(offset) * 20;
		tracebox(self.origin, self.mins, self.maxs, closer, true, self);
		if (!trace_startsolid && trace_fraction > 0.9)
			landing = closer;
	}
	if (vlen(landing - self.origin) > 16)
		Bot_Approach(bot, window, landing);
	return true;
};
