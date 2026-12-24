/*
	server/ai/bots/bot_navigation.qc

	Movement, obstacle avoidance and path requests.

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
// Bot_CanStep(direction)
// Check hull clearance and the floor at the proposed landing.
//
float(vector direction) Bot_CanStep =
{
	// Allow time for a turn before sliding along a dead end.
	vector end = self.origin + direction * 64;
	tracebox(self.origin, self.mins, self.maxs, end, true, self);
	if (trace_startsolid || trace_fraction < 0.6)
		return false;
	tracebox(end, self.mins, self.maxs, end - '0 0 28', true, self);
	return !trace_startsolid && trace_fraction < 1 && trace_plane_normal_z > 0.7;
};

void(bot_state *bot, vector delta) Bot_Steer =
{
	delta_z = 0;
	vector heading = normalize(delta);
	vector side = [-heading_y, heading_x, 0] * bot->side;
	if (time >= bot->check_progress) {
		if (bot->check_progress && vlen(self.origin - bot->previous_origin) < 10) {
			bot->sidestep = time + 0.35;
			bot->side = -bot->side;
			bot->next_path = 0;
		}
		bot->previous_origin = self.origin;
		bot->check_progress = time + 0.5;
	}
	bot->move = heading;
	if (time < bot->sidestep) {
		if (Bot_CanStep(side))
			bot->move = side;
	}
};

//
// Bot_LaneOccupied(side)
// Project teammate movement to avoid crossing retreat paths.
//
float(vector side) Bot_LaneOccupied =
{
	for (float i = 0; i < bot_count; i++) {
		entity ally = bots[i].actor;
		if (ally == self || !Bot_Alive(ally))
			continue;
		vector delta = ally.origin - self.origin;
		if (delta * delta > 192 * 192 || fabs(delta_z) > 64)
			continue;
		delta += bots[i].move * 72;
		if (delta * side > 16 && delta * side < 112)
			return true;
	}
	return false;
};

//
// Bot_BlindAlley(heading)
// Check both turns at the wall before rejecting a route.
//
float(vector heading) Bot_BlindAlley =
{
	tracebox(self.origin, self.mins, self.maxs, self.origin + heading * 152, true, self);
	if (trace_fraction == 1)
		return false;
	if (trace_startsolid || trace_fraction < 0.4)
		return true;
	vector corner = trace_endpos - heading * 24;
	vector turn = [-heading_y, heading_x, 0] * 88;
	tracebox(corner, self.mins, self.maxs, corner + turn, true, self);
	if (trace_fraction == 1 && !trace_startsolid)
		return false;
	tracebox(corner, self.mins, self.maxs, corner - turn, true, self);
	return trace_startsolid || trace_fraction < 1;
};

float(bot_state *bot, vector heading) Bot_RemembersTrap =
{
	if (!bot->skill || time >= bot->trap_until)
		return false;
	vector delta = bot->trap - self.origin;
	return delta * delta < 224 * 224 && normalize(delta) * heading > 0.78;
};

#include "bot_circuit.qc"

//
// Bot_BailFromCorner(bot)
// Commit to an exit before the nearest attacker blocks it.
//
float(bot_state *bot) Bot_BailFromCorner =
{
	if (bot->bail_until > time) {
		if (Bot_CanStep(bot->bail_heading)) {
			bot->move = bot->bail_heading;
			return true;
		}
		bot->bail_until = 0;
	}
	if (bot->kite_threat_count != 1 || bot->nearest > 200 || bot->contact > 2.5 || time < bot->next_bail)
		return false;
	vector away = self.origin - bot->kite_threats[0];
	away_z = 0;
	away = normalize(away);
	if (away == '0 0 0')
		return false;
	bot->next_bail = time + 0.35;
	tracebox(self.origin, self.mins, self.maxs, self.origin + away * 112, true, self);
	if (!trace_startsolid && trace_fraction > 0.8)
		return false;
	vector side = [-away_y, away_x, 0] * bot->side;
	vector exit_heading = '0 0 0';
	float best = 44;
	for (float i = 0; i < 4; i++) {
		vector step = i < 2 ? side : normalize(side + away * 0.55);
		vector next = self.origin + step * 108;
		float clearance = Bot_CircuitEntry(bot, next);
		if (clearance > best && Bot_CircuitVisible(next) && Bot_CanStep(step)) {
			exit_heading = step;
			best = clearance;
		}
		side = -side;
	}
	if (exit_heading == '0 0 0')
		return false;
	bot->kite_route_until = bot->kite_fire_until = 0;
	bot->bail_heading = bot->move = exit_heading;
	bot->bail_until = time + 0.65;
	return true;
};

//
// Bot_Kite(bot)
// Penalize turns back into the pursuit.
//
float(bot_state *bot) Bot_Kite =
{
	if (bot->skill != BOT_PRO || rounds <= 1 || bot->nearest > 310 || self.isBuying)
		return false;
	if (bot->kite_route_until <= time && Bot_BailFromCorner(bot))
		return true;
	// Yield to the ordinary purchase path at arm's reach. Farther
	// away, the circuit can take the bot toward its chosen refill.
	float empty = !Bot_Ammo();
	if (empty && bot->objective.touch == WallWeapon_TouchTrigger &&
		vlen(Bot_Center(bot->objective) - self.origin) < 90) {
		bot->kite_until = bot->kite_route_until = bot->kite_fire_until = 0;
		return false;
	}
	// Turn on a pursuing group when there is room for a short burst.
	// Keep the current waypoint so the next retreat resumes the route.
	if (bot->target && !self.sprinting && bot->nearest >= 175 && bot->contact > 1.4 &&
		self.weapons[0].weapon_magazine && bot->kite_route_until > time) {
		if (!bot->kite_fire_until)
			bot->kite_fire_until = time + 0.5;
		if (time < bot->kite_fire_until)
			return false;
	} else {
		bot->kite_fire_until = 0;
	}
	float emergency = bot->nearest < 125 && bot->kite_threat_count >= 3;
	if (bot->kite_route_until > time || emergency || (rounds >= 8 && bot->nearest < 235 && bot->kite_threat_count >= 2)) {
		if (Bot_FollowCircuit(bot)) {
			bot->kite_until = time + 0.45;
			return true;
		}
	}
	if (empty || rounds < 5)
		return false;
	vector away = bot->pressure;
	away_z = 0;
	away = normalize(away);
	if (away == '0 0 0')
		return false;
	vector heading = bot->kite_heading;
	vector tangent;
	if (time >= bot->kite_until) {
		if (bot->nearest > 160)
			return false;
		bot->kite_turn = bot->side;
		tangent = [-away_y, away_x, 0] * bot->kite_turn;
		if (Bot_LaneOccupied(tangent) && !Bot_LaneOccupied(-tangent)) {
			bot->kite_turn = -bot->kite_turn;
			tangent = -tangent;
		}
		heading = normalize(away + tangent * 0.8);
	} else {
		// Follow an arc as the horde moves, but turn gradually.
		tangent = [-away_y, away_x, 0] * bot->kite_turn;
		vector desired = normalize(away * 0.45 + tangent);
		if (desired * heading > 0)
			heading = normalize(heading + desired * 0.35);
	}
	vector turn = [-heading_y, heading_x, 0] * bot->kite_turn;
	for (float i = 0; i < 5; i++) {
		vector step = heading;
		if (i == 1)
			step = normalize(heading + turn);
		if (i == 2)
			step = turn;
		if (i == 3)
			step = normalize(heading - turn);
		if (i == 4)
			step = -turn;
		if (step * away < -0.35 || !Bot_CanStep(step))
			continue;
		bot->kite_heading = bot->move = step;
		bot->kite_until = time + 0.45;
		return true;
	}
	bot->kite_until = 0;
	return false;
};

void(bot_state *bot, vector supply) Bot_Evade =
{
	vector away = bot->pressure;
	if (away == '0 0 0' && bot->target)
		away = self.origin - bot->target.origin;
	if (away == '0 0 0' && bot->kite_threat_count)
		away = self.origin - bot->kite_threats[0];
	away_z = 0;
	away = normalize(away);
	vector side = [-away_y, away_x, 0] * bot->side;
	// Only bias the escape toward supplies on the safe side of
	// the horde. Keep a committed corner turn until it clears.
	if (supply != '0 0 0' && time >= bot->sidestep) {
		supply_z = 0;
		supply = normalize(supply);
		if (supply * away > 0.25) {
			if (Bot_CanStep(supply)) {
				bot->move = supply;
				return;
			}
		}
		if (supply * side < -0.4) {
			side = -side;
			bot->side = -bot->side;
		}
	}
	// Finish the sidestep before backing up again.
	if (time < bot->sidestep) {
		if (Bot_CanStep(side)) {
			bot->move = side;
			return;
		}
	}
	vector diagonal = normalize(away + side * 0.6);
	if (bot->skill && bot->nearest < 400 && time >= bot->next_escape) {
		bot->next_escape = time + 0.35;
		float flip = Bot_RemembersTrap(bot, diagonal);
		if (bot->skill == BOT_PRO && !flip) {
			if (Bot_LaneOccupied(side) && !Bot_LaneOccupied(-side))
				flip = true;
			else if (Bot_BlindAlley(diagonal)) {
				bot->trap = self.origin + diagonal * 112;
				bot->trap_until = time + 6;
				flip = true;
			}
		}
		if (flip) {
			side = -side;
			bot->side = -bot->side;
			diagonal = normalize(away + side * 0.6);
		}
	}
	if (Bot_CanStep(diagonal))
		bot->move = diagonal;
	else if (Bot_CanStep(side)) {
		if (bot->skill == BOT_REGULAR) {
			bot->trap = self.origin + diagonal * 64;
			bot->trap_until = time + 2;
		}
		bot->move = side;
		bot->sidestep = time + 0.45;
	} else if (Bot_CanStep(-side)) {
		bot->side = -bot->side;
		bot->move = -side;
		bot->sidestep = time + 0.45;
	} else if (Bot_CanStep(away))
		bot->move = away;
	else if (Bot_CanStep(normalize(side - away)))
		bot->move = normalize(side - away);
	else if (Bot_CanStep(normalize(-side - away)))
		bot->move = normalize(-side - away);
};

//
// Bot_Avoid(bot, goal)
// Keep separate retry times for destinations behind a locked door.
//
void(bot_state *bot, entity goal) Bot_Avoid =
{
	bot->avoided = goal;
	bot->avoid_until = time + 8;
	if (bot->anchor == goal)
		bot->anchor = world;
	for (float i = 0; i < bot_place_count; i++) {
		if (bot_places[i] == goal)
			bot_known[(self.bot_slot - 1) * BOT_PLACES + i] = time + 12;
	}
};

vector(vector point, optional entity interaction) Bot_InteractionStandingPoint =
{
	// Boxes can be placed against a wall or above a ledge. Route to
	// the floor inside the use trigger, with room for the standing hull.
	vector best = point;
	float best_distance = 9999999;
	vector offset = '32 0 0';
	for (float i = 0; i < 5; i++) {
		vector sample = point;
		if (i) {
			sample += offset;
			offset = [-offset_y, offset_x, 0];
		}
		tracebox(sample + '0 0 16', '-16 -16 -32', '16 16 40', sample - '0 0 72', true, self);
		if (trace_startsolid || trace_fraction == 1 || trace_plane_normal_z < 0.7)
			continue;
		vector stand = trace_endpos;
		if (interaction) {
			vector eye = stand + self.view_ofs;
			traceline(eye, point, true, self);
			if (trace_startsolid || (trace_fraction < 1 && vlen(trace_endpos - point) > 12))
				continue;
		}
		vector delta = stand - self.origin;
		float distance = delta * delta;
		if (distance < best_distance) {
			best_distance = distance;
			best = stand;
		}
	}
	return best;
};

//
// Bot_Approach(bot, goal, point)
// Copy the next two waypoints and release the shared path slot.
//
void(bot_state *bot, entity goal, vector point) Bot_Approach =
{
	// Revivees can be nearby in a straight line while separated by a
	// wall or a floor. Ask for a route before steering into the wall.
	float interaction = goal.touch == Craft_Touch || goal.touch == trigger_interact_touch ||
		goal.touch == Inventory_Touch;
	float direct_range = (goal.classname == "revive_trigger" || interaction) ? 43 : 96;
	float distance = vlen(point - self.origin);
	if (bot->route != goal) {
		bot->route = goal;
		bot->next_path = 0;
		bot->waypoint = bot->following = point;
	}
	// Keep walking a clear segment until the next turn. Moving goals,
	// door changes and failed progress still require a new route.
	if (time >= bot->next_path && bot->next_path && time >= bot_path_time &&
		distance > direct_range && bot->waypoint != point && !goal.iszomb &&
		goal.classname != "player" && goal.classname != "revive_trigger" &&
		vlen(bot->waypoint - self.origin) > 72 && Bot_CircuitVisible(bot->waypoint))
		bot->next_path = time + 0.3;

	if (time >= bot->next_path && time >= bot_path_time && distance > direct_range) {
		bot_path_time = time + 0.15;
		bot->next_path = time + 0.6;
		bot->waypoint = bot->following = point;
		// Chalk and machine origins are often in a wall at eye height.
		// Route to standing room in front, then close the gap by touch.
		vector approach = point;
		if (goal.classname == "buy_weapon" && goal.enemy.classname == "weapon_wall") {
			makevectors(goal.enemy.angles);
			approach += v_right * 34;
		} else if (goal.classname == "power_switch" || goal.classname == "perk_pap" ||
			goal.classname == "perk_wunderfizz" || goal.touch == touch_perk) {
			makevectors(goal.angles);
			approach = goal.origin + v_forward * (goal.classname == "perk_pap" ? 54 : 42);
		} else if (interaction)
			approach = Bot_InteractionStandingPoint(point, goal);
		else if (goal.touch == MBOX_Touch)
			approach = Bot_InteractionStandingPoint(point);
		else if (goal.classname == "window")
			approach = goal.hop_spot;
		else if (goal.classname != "revive_trigger" && goal.classname != "door_nzp_cost")
			approach += normalize(self.origin - point) * 24;
		tracebox(approach + '0 0 16', self.mins, self.maxs, approach - '0 0 80', true, self);
		if (!trace_startsolid && trace_fraction < 1)
			approach = trace_endpos;
		float result = Do_Pathfind_psp(self, goal, false, false, approach);
		if (result > 0) {
			bot->waypoint = Get_First_Waypoint(self, self.origin, self.mins, self.maxs, approach);
			// Cache the turn at a nearby corner before releasing the slot.
			if (vlen(bot->waypoint - self.origin) < 160)
				bot->following = Get_Next_Waypoint(self, bot->waypoint, self.mins, self.maxs, approach);
			nzp_pathfind_clear(self);
		} else if (!result) {
			Bot_Blocked(bot, goal);
			if (goal == bot->rescue) {
				bot->rescue = world;
				bot->retry_rescue = time + 2;
			}
			return;
		} else if (interaction || goal.touch == MBOX_Touch)
			bot->waypoint = bot->following = approach;
	}
	if (distance < direct_range)
		bot->waypoint = point;
	else if (vlen(bot->waypoint - self.origin) < 16) {
		// Use the cached turn only if we still have a clear approach.
		if (bot->next_path && bot->following != point && vlen(bot->following - self.origin) > 32 &&
			Bot_CircuitVisible(bot->following))
			bot->next_path = time + 0.3;
		else
			bot->next_path = 0;
		bot->waypoint = bot->following;
	}
	Bot_Steer(bot, bot->waypoint - self.origin);
};
