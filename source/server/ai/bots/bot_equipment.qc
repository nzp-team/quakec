/*
	server/ai/bots/bot_equipment.qc

	Grenade throws and Monkey Bomb distractions.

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

float bot_monkey_time;

float(vector offset) Bot_ThrowDrop =
{
	float flight = vlen(offset) / GRENADE_THROW_SPEED;
	return 0.5 * cvar("sv_gravity") * flight * flight;
};

//
// Bot_ThrowClear(point, radius)
// Allow room for a bounce and for players moving into the blast.
//
float(vector point, float radius) Bot_ThrowClear =
{
	entity player = world;
	while ((player = find(player, classname, "player"))) {
		if (player.is_spectator)
			continue;
		vector gap = player.origin - point;
		if (gap * gap < radius * radius)
			return false;
		gap += player.velocity * 0.6;
		if (gap * gap < radius * radius)
			return false;
	}
	return true;
};

float(vector point, float radius) Bot_GroupSize =
{
	float count = 0;
	for (float i = 0; i < bot_hostile_count; i++) {
		entity enemy = bot_hostiles[i];
		if (!Bot_Hostile(enemy) || enemy.outside || enemy.classname != "ai_zombie")
			continue;
		vector gap = enemy.origin - point;
		if (gap * gap <= radius * radius)
			count++;
	}
	return count;
};

//
// Bot_Throw(bot)
// Aim low so the first bounce is inside the room. The weapon code
// samples v_angle at release, several frames after the button press.
//
float(bot_state *bot) Bot_Throw =
{
	if (self.equipment_action.item_id) {
		if (self.weapon_anim_type != GRENADE)
			return false;
		if (bot->contact < 2)
			Bot_Evade(bot, '0 0 0');
		Bot_Face(bot->throw_point, 90);
		return true;
	}

	if (time < bot->next_throw || !bot->target || bot->target.outside ||
		bot->target.classname != "ai_zombie" ||
		!Equipment_CanUse() || self.isBuying || self.firer || self.craft.station ||
		self.new_anim_stop || self.weapon_burst_count || self.sprinting || self.switch_delay > time ||
		self.throw_delay > time || self.grenade_delay > time || self.reload_delay > time ||
		self.knife_delay > time || BotChat_Holding() || Remaining_Zombies <= 2 ||
		rounds <= 1 || cvar("sv_headshotonly") || instakill_finished > time)
		return false;

	bot->next_throw = time + 0.45;
	if (Bot_HasUpgrade(bot->objective) || Bot_OwnsRoll(bot->objective) || (bot->rescue && Bot_SafeToRevive(bot)))
		return false;
	float rescue = bot->rescue && bot->rescue.owner.downed && bot->rescue_contact < 4;
	float monkey = self.equipment[EQUIPMENT_SLOT_MONKEY].count > 0 && !active_lures &&
		time >= bot_monkey_time && bot->contact > MONKEY_WIND_TIME + 0.4 &&
		(rescue || (Bot_NeedsAmmo() && bot_hostile_count >= 5) || bot_hostile_count >= 10);
	if (!monkey && (self.equipment[EQUIPMENT_SLOT_FRAG].count < 1 || bot->rescue ||
		bot->contact < 1.6 || (bot->skill && rounds < 4 && !game_modifier_grenades_explode_on_contact)))
		return false;

	vector target = bot->target.origin;
	float distance = vlen(target - self.origin);
	if (distance < (monkey ? 215 : 340) || distance > 820 || fabs(target_z - self.origin_z) > 80)
		return false;
	if (monkey && !rescue && Bot_GroupSize(target, 240) < 4)
		return false;
	if (!monkey) {
		float needed = game_modifier_grenades_explode_on_contact || Bot_NeedsAmmo() ? 2 : 3;
		if (Bot_GroupSize(target, 165) < needed || Grenade_TossbackTarget())
			return false;
	}
	if (bot->skill != BOT_PRO && random() > (bot->skill ? 0.65 : 0.25))
		return false;

	float bounce = monkey ? 0.65 : 0.8;
	if (!monkey && (game_modifier_grenades_explode_on_contact ||
		self.equipment[EQUIPMENT_SLOT_FRAG].item_id == EQUIPMENT_STICKY))
		bounce = 1;
	vector point = self.origin + (target - self.origin) * bounce;
	traceline(point + '0 0 24', point - '0 0 90', true, self);
	if (trace_fraction == 1 || trace_startsolid || trace_plane_normal_z < 0.7)
		return false;
	point = trace_endpos + '0 0 6';
	if (rescue && vlen(point - bot->rescue.owner.origin) < 260)
		return false;
	if (bot->skill && (!Bot_ThrowClear(point, monkey ? 125 : 260) ||
		(monkey && Lure_InZone(self.origin) && !Lure_InZone(point))))
		return false;
	// Check the arc in two segments. At half the flight time the
	// projectile is a quarter of the total drop above the chord.
	vector eye = self.origin + self.view_ofs;
	float drop = Bot_ThrowDrop(point - eye);
	vector middle = (eye + point) * 0.5;
	middle_z += drop * 0.25;
	traceline(eye, middle, false, self);
	if (trace_startsolid || trace_fraction < 1)
		return false;
	traceline(middle, point, false, self);
	if (trace_startsolid || (trace_fraction < 1 && trace_ent != bot->target))
		return false;

	point_z += drop;
	bot->throw_point = point;
	if (self.zoom)
		W_AimOut();
	if (!Bot_Face(point, 60) || self.zoom)
		return true;
	if (monkey) {
		self.button_tactical = true;
		bot_monkey_time = time + MONKEY_WIND_TIME + 2;
		bot->action = "monkey";
	} else {
		Equipment_Select(EQUIPMENT_SLOT_FRAG);
		self.button3 = true;
		bot->action = "grenade";
	}
	bot->next_throw = time + 7 + bot->caution + random() * 4;
	return true;
};

void(entity grenade) Bot_ReleasedGrenade =
{
	if (self.bot_slot > 0 && self.bot_slot <= bot_count)
		bots[self.bot_slot - 1].grenade = grenade;
};

//
// Bot_AvoidGrenade(bot)
// A bounce off a zombie can put the grenade back in the escape lane.
// Only the thrower takes blast damage. Keep shooting while moving away.
//
void(bot_state *bot) Bot_AvoidGrenade =
{
	entity grenade = bot->grenade;
	if (grenade.owner != self || grenade.grenade_delay <= time ||
		(grenade.classname != "grenade" && grenade.classname != "sticky_grenade")) {
		bot->grenade = world;
		return;
	}
	if (self.downed || (self.perks & P_FLOP) || (self.map_control_flags & PLAYER_CONTROL_FROZEN))
		return;
	float remaining = grenade.grenade_delay - time;
	if (remaining > (bot->skill == BOT_PRO ? 2.5 : (bot->skill ? 2 : 1.25)))
		return;
	vector away = self.origin - grenade.origin;
	away_z = 0;
	float distance = vlen(away);
	if (distance > 345 || (distance > 265 && bot->move * away >= 0))
		return;
	if (distance < 1)
		away = [bot->side, 0, 0];
	away = normalize(away);
	if (bot->move * away > 0.7)
		return;
	vector side = [-away_y, away_x, 0] * bot->side;
	if (Bot_CanStep(away))
		bot->move = away;
	else if (Bot_CanStep(side))
		bot->move = side;
	else if (Bot_CanStep(-side))
		bot->move = -side;
	else if (distance > 265)
		bot->move = '0 0 0';
};
