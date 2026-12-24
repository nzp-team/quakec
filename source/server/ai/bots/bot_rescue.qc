/*
	server/ai/bots/bot_rescue.qc

	Revive assignments and cover.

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
// Bot_AssignRescues()
// Keep an active revive assigned to its current rescuer.
//
void() Bot_AssignRescues =
{
	bot_team_time = time + 0.3;
	entity previous[BOT_LIMIT];
	for (float i = 0; i < bot_count; i++) {
		previous[i] = bots[i].rescue;
		bots[i].rescue = bots[i].cover = world;
	}

	entity trigger = world;
	while ((trigger = find(trigger, classname, "revive_trigger"))) {
		entity patient = trigger.owner;
		if (!patient.downed || patient.classname != "player")
			continue;
		float best = 99999;
		float selected = -1;
		for (float i = 0; i < bot_count; i++) {
			entity actor = bots[i].actor;
			if (!Bot_Alive(actor))
				continue;
			if (!bots[i].cover || vlen(actor.origin - patient.origin) < vlen(actor.origin - bots[i].cover.origin))
				bots[i].cover = patient;
			if (patient.beingrevived) {
				if (patient.firer == actor)
					selected = i;
				continue;
			}
			if (actor.firer || actor.isBuying || WepDef_IsTemporary(actor.weapon) || bots[i].rescue ||
				bots[i].retry_rescue > time || (actor.map_control_flags & PLAYER_CONTROL_FROZEN))
				continue;
			float distance = vlen(actor.origin - patient.origin);
			// Include travel time when comparing Quick Revive to a closer player.
			float score = distance / 125 + LastStand_ReviveDuration(actor);
			if (actor.health < actor.max_health * 0.65)
				score += 3;
			if (bots[i].nearest < 155 && bots[i].contact < 1.5)
				score += 5;
			if (previous[i] == trigger)
				score -= 0.35;
			if (score < best) {
				best = score;
				selected = i;
			}
		}
		if (selected >= 0)
			bots[selected].rescue = trigger;
	}
	for (float i = 0; i < bot_count; i++) {
		if (bots[i].rescue)
			bots[i].cover = bots[i].rescue.owner;
	}
};

//
// Bot_SafeToRevive(bot)
// Compare time to contact at both ends of the revive.
//
float(bot_state *bot) Bot_SafeToRevive =
{
	entity trigger = bot->rescue;
	if (trigger.classname != "revive_trigger" || !trigger.owner.downed || self.isBuying || WepDef_IsTemporary(self.weapon))
		return false;
	if (trigger.owner.beingrevived) {
		// A moving platform or push can separate the pair without
		// another touch event. Release the link so bleed-out resumes.
		if (trigger.owner.firer != self || vlen(trigger.owner.origin - self.origin) > 52)
			return false;
		return bot->rescue_contact > trigger.ltime - time + 0.15;
	}
	float distance = vlen(trigger.owner.origin - self.origin);
	float travel = qc_max(0, distance - 43) / 180;
	float duration = LastStand_ReviveDuration(self);
	if (LASTSTAND_DEATH_TIMER - trigger.downed <= travel + duration)
		return false;
	// Get into position during a short gap. Check the full channel
	// before pressing use, especially when the rescuer is wounded.
	if (distance > 43)
		return bot->rescue_contact > travel + (bot->skill == BOT_PRO ? 0.8 : 1.25);
	float margin = self.health < self.max_health * 0.5 ? 0.65 : 0.35;
	return bot->rescue_contact > duration + margin;
};

float(bot_state *bot) Bot_Rescue =
{
	if (!bot->rescue && !self.firer)
		return false;
	if (!Bot_SafeToRevive(bot)) {
		if (self.firer && self.firer.downed && self.firer.firer == self) {
			BotChat_Rescue(self, self.firer, true);
			LastStand_UnlinkRevivee(self.firer);
			bot->rescue = world;
			bot->retry_rescue = time + 1;
		}
		return false;
	}

	entity patient = bot->rescue.owner;
	BotChat_Rescue(self, patient, false);
	vector point = Bot_Center(patient);
	if (vlen(patient.origin - self.origin) > 43) {
		bot->action = "rescue";
		Bot_Approach(bot, bot->rescue, patient.origin);
		Bot_Fight(bot);
		return true;
	}
	bot->action = "revive";
	if (Bot_Face(point, 60) && PlayerIsLooking(self, patient)) {
		self.last_looked_ent = bot->rescue;
		self.button7 = true;
	} else if (vlen(patient.origin - self.origin) > 18)
		Bot_Steer(bot, patient.origin - self.origin);
	return true;
};
