/*
	server/ai/bots/bot_explore.qc

	Door purchases and exploration.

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
// Bot_DoorAvailable(door)
// Door triggers forward use to their master brush.
//
float(entity door) Bot_DoorAvailable =
{
	return door.classname == "door_nzp_cost" && door.owner == door && door.trigger_field &&
		door.state == STATE_BOTTOM && !door.isopen && self.health > 20 &&
		(!(door.spawnflags & DOOR_POWER) || isPowerOn);
};

float(entity door) Bot_CanBuyDoor =
{
	return Bot_DoorAvailable(door) && self.points >= Door_Price(door);
};

float(entity item) Bot_IsMachine =
{
	return item.touch == MBOX_Touch || item.classname == "power_switch" || item.classname == "perk_pap" ||
		item.classname == "perk_wunderfizz" || item.touch == touch_perk || Bot_IsMapTask(item);
};

//
// Bot_SetDoorApproach(bot, door)
// Save both sides of the doorway before the brush moves.
//
void(bot_state *bot, entity door) Bot_SetDoorApproach =
{
	entity field = door.trigger_field;
	vector center = Bot_Center(field);
	vector size = (field.maxs - field.mins) * 0.5;
	vector offset = '0 0 0';
	// Debris can be wider along the corridor than across it.
	vector delta = self.origin - center;
	float along_x = size_x * 3 < size_y || (size_y * 3 >= size_x && fabs(delta_x) > fabs(delta_y));
	if (bot->door_face >= 2)
		along_x = !along_x;
	if (along_x)
		offset_x = self.origin_x < center_x ? -1 : 1;
	else
		offset_y = self.origin_y < center_y ? -1 : 1;
	if (bot->door_face & 1)
		offset = -offset;
	float depth = fabs(offset * size);
	center_z = clamp(self.origin_z, center_z - size_z + 32, center_z + size_z);
	bot->entry = center + offset * (depth + 28);
	bot->exit_point = center - offset * (depth + 96);
};

//
// Bot_Blocked(bot, goal)
// Keep the destination when a route to its entrance fails.
//
void(bot_state *bot, entity goal) Bot_Blocked =
{
	// On a route that doubles back, only the far side may be accessible.
	// Try the other axis as well for broad debris. Each attempt still
	// has to wait for the next shared pathfinding slot.
	if (goal.classname == "door_nzp_cost") {
		vector span = goal.trigger_field.maxs - goal.trigger_field.mins;
		float faces = (span_x * 3 >= span_y && span_y * 3 >= span_x) ? 4 : 2;
		if (++bot->door_face < faces) {
			Bot_SetDoorApproach(bot, goal);
			bot->route = world;
			return;
		}
	}
	if (Bot_IsMachine(goal) && goal == bot->objective && !goal.papState) {
		bot->destination = goal;
		bot->blocked = true;
	} else
		Bot_Avoid(bot, goal);
	if (goal == bot->objective)
		bot->objective = world;
	bot->next_plan = 0;
};

void(bot_state *bot) Bot_UpdateAccess =
{
	if (bot->map_revision == bot_map_revision)
		return;
	bot->map_revision = bot_map_revision;
	bot->trap_until = bot->next_escape = 0;
	bot->blocked = false;
	// Reconsider learned locations when another player changes the map.
	// Never reveal a location that this bot hasn't actually learned.
	float base = (self.bot_slot - 1) * BOT_PLACES;
	for (float i = 0; i < bot_place_count; i++) {
		if (bot_known[base + i])
			bot_known[base + i] = 1;
	}
	entity door = bot->objective;
	if (door.classname == "door_nzp_cost" && door.state != STATE_BOTTOM &&
		vlen(self.origin - bot->entry) < 120) {
		bot->cross_until = time + 2;
		bot->next_explore = time + 10;
		bot->anchor = world;
	}
	bot->route = bot->avoided = bot->objective = world;
	bot->next_plan = bot->next_path = 0;
};

//
// Bot_FindDoor(bot, destination, budget, range)
// Score remembered doors after the route to a destination fails.
//
entity(bot_state *bot, entity destination, float budget, optional float range) Bot_FindDoor =
{
	entity best = world;
	float score = 99999;
	float base = (self.bot_slot - 1) * BOT_PLACES;
	for (float i = 0; i < bot_place_count; i++) {
		entity door = bot_places[i];
		if (door.classname != "door_nzp_cost" || !Bot_Known(base + i))
			continue;
		if (!Bot_DoorAvailable(door) || Bot_Claimed(door) || Door_Price(door) > budget)
			continue;
		vector center = Bot_Center(door.trigger_field);
		float distance = vlen(center - self.origin);
		float cost = distance + Door_Price(door) * 0.2;
		if (destination) {
			vector beyond = Bot_Center(destination) - center;
			cost += vlen(beyond) * 0.7;
			if ((center - self.origin) * beyond > 0)
				cost -= 180;
		} else if (distance > (range ? range : 850))
			continue;
		if (door == bot->objective)
			cost -= 250;
		if (cost < score) {
			score = cost;
			best = door;
		}
	}
	return best;
};

float(bot_state *bot) Bot_FirstDoorGap =
{
	return bot->skill && !bot_map_revision && rounds > 1 && time >= bot->next_explore &&
		bot->contact > (bot->skill == BOT_PRO ? 1.8 : 2.6);
};

float(bot_state *bot, entity door) Bot_OpenDoor =
{
	if (!Bot_CanBuyDoor(door)) {
		bot->objective = world;
		bot->next_plan = 0;
		return false;
	}
	bot->action = "door";
	if (vlen(self.origin - bot->entry) > 56) {
		Bot_Approach(bot, door, bot->entry);
		return true;
	}
	Bot_Steer(bot, bot->exit_point - self.origin);
	if (Bot_Face(Bot_Center(door.trigger_field), 60) && !(self.semi_actions & SEMIACTION_USE)) {
		self.last_looked_ent = door;
		self.button7 = true;
	}
	return true;
};

//
// Bot_Scout(bot)
// Move to a known location to look for new routes.
//
float(bot_state *bot) Bot_Scout =
{
	if (time >= bot->next_scout) {
		bot->next_scout = time + 5 + bot->skill * 3;
		bot->scout = world;
		float base = (self.bot_slot - 1) * BOT_PLACES;
		float best = 0;
		for (float i = 0; i < bot_place_count; i++) {
			entity place = bot_places[i];
			if (!Bot_Known(base + i) || place.classname == "door_nzp_cost")
				continue;
			float distance = vlen(Bot_Center(place) - self.origin);
			if (distance < 210 || distance > (bot->skill == BOT_PRO ? 2400 : 840))
				continue;
			float value = distance * (0.5 + random());
			if (value > best) {
				best = value;
				bot->scout = place;
			}
		}
	}
	if (!bot->scout || bot->scout == bot->avoided)
		return false;
	vector point = Bot_Center(bot->scout);
	if (vlen(point - self.origin) < 120) {
		bot->scout = world;
		return false;
	}
	bot->action = "scout";
	Bot_Approach(bot, bot->scout, point);
	return true;
};
