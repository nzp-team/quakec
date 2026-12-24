/*
	server/ai/bots/bot_circuit.qc

	Waypoint selection for kiting.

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

// All bots share the waypoint graph.
#define BOT_CIRCUIT_NODES 512
#define BOT_CIRCUIT_LINKS 8
#define BOT_CIRCUIT_CHOICES 5
float bot_circuit_link_bits[BOT_CIRCUIT_LINKS] = {1, 2, 4, 8, 16, 32, 64, 128};
var struct bot_circuit_node {
	vector point;
	float links[BOT_CIRCUIT_LINKS];
	float dead_ends;
	float count;
	float present;
	entity door;
	float gated;
	float through; // 1 is open, 2 is open until the end of this pruning pass.
} bot_kite_nodes[BOT_CIRCUIT_NODES];
float bot_circuit_loaded;
float bot_circuit_size;
var float bot_circuit_revision = -1;

void() Bot_LoadCircuit =
{
	bot_circuit_loaded = true;
	float file = fopen(strcat(strcat("maps/", mapname), ".way"), FILE_READ);
	if (file < 0)
		return;
	float node = -1;
	vector point = '0 0 0';
	float has_point = false;
	float count = 0;
	float links[BOT_CIRCUIT_LINKS];
	entity door = world;
	float gated = false;
	string line;
	// Empty lines are allowed. The null string handle marks EOF.
#pragma warning disable F322
	while ((line = fgets(file))) {
#pragma warning enable F322
		line = strtrim(line);
		if (line == "{") {
			node = -1;
			has_point = count = gated = false;
			door = world;
			continue;
		}
		if (line == "}") {
			if (node < 0 || node >= BOT_CIRCUIT_NODES || !has_point)
				continue;
			bot_kite_nodes[node].point = point;
			bot_kite_nodes[node].present = true;
			bot_kite_nodes[node].count = count;
			bot_kite_nodes[node].gated = gated;
			bot_kite_nodes[node].door = door;
			for (float i = 0; i < count; i++)
				bot_kite_nodes[node].links[i] = links[i];
			bot_circuit_size = qc_max(bot_circuit_size, node + 1);
			continue;
		}
		float equal = strstrofs(line, "=", 0);
		if (equal < 0)
			continue;
		// String builtins in Vril share a temporary buffer.
		string record = strzone(line);
		string key = strtrim(substring(record, 0, equal));
		float field = 0;
		if (key == "id")
			field = 1;
		else if (key == "origin")
			field = 2;
		else if (key == "special")
			field = 3;
		else if (substring(key, 0, 6) == "target")
			field = 4;
		string value = strtrim(substring(record, equal + 1, 128));
		strunzone(record);
		if (value == "")
			continue;
		if (field == 1)
			node = floor(stof(value));
		else if (field == 2) {
			// stov expects a space after each coordinate, including
			// the last. Padding also handles an incomplete line.
			point = stov(strcat(value, " 0 0 0 "));
			has_point = true;
		} else if (field == 3) {
			gated = true;
			door = find(world, wayTarget, value);
		} else if (field == 4 && count < BOT_CIRCUIT_LINKS) {
			float dest = floor(stof(value));
			if (dest >= 0 && dest < BOT_CIRCUIT_NODES)
				links[count++] = dest;
		}
	}
	fclose(file);
};

float(bot_state *bot, vector point) Bot_CircuitEntry;
float(vector point) Bot_CircuitVisible;

//
// Bot_SprintCircuit(bot)
// Face the next waypoint until the sprint ends.
//
float(bot_state *bot) Bot_SprintCircuit =
{
	if (bot->skill != BOT_PRO || bot->move == '0 0 0')
		return false;
	float on_route = bot->kite_route_until > time;
	float can_run = false;
	if (on_route) {
		can_run = vlen(bot_kite_nodes[bot->kite_node].point - self.origin) >= 80 &&
			(!bot->target || bot->nearest <= 175);
	} else if (bot->nearest < 175 && (!bot->target || !Bot_Ammo() || bot->bail_until > time) &&
		self.velocity * bot->move > 0) {
		vector end = self.origin + bot->move * 108;
		can_run = (bot->bail_until > time || bot->move * normalize(bot->pressure) > 0.25) &&
			Bot_CircuitEntry(bot, end) > 43 && Bot_CircuitVisible(end) && Bot_CanStep(bot->move);
	}
	if (!can_run) {
		if (self.sprinting) {
			self.sprintflag = false;
			W_SprintStop();
		}
		return false;
	}
	if (!self.sprinting) {
		if ((on_route && (bot->nearest > 165 || (bot->target && bot->kite_threat_count < 2))) ||
			self.weapon_anim_type == RELOAD || self.fire_delay > time)
			return false;
		Bot_Face(self.origin + self.view_ofs + bot->move * 128, on_route ? 110 : 180);
		if (!on_route && self.zoom)
			W_AimOut();
		self.sprintflag = true;
		W_SprintStart();
		if (!self.sprinting) {
			self.sprintflag = false;
			return false;
		}
		bot->kite_sprint_until = time + (on_route ? 1.15 : 0.6);
	}
	if (time >= bot->kite_sprint_until) {
		self.sprintflag = false;
		W_SprintStop();
		return false;
	}
	Bot_Face(self.origin + self.view_ofs + bot->move * 128, 110);
	bot->action = "sprint";
	return true;
};

float(float node) Bot_CircuitOpen =
{
	return bot_kite_nodes[node].present &&
		(!bot_kite_nodes[node].gated || (bot_kite_nodes[node].door && bot_kite_nodes[node].door.state != STATE_BOTTOM));
};

//
// Bot_CircuitDeadEnd(previous, node)
// Follow degree-two links to detect dead ends past the next turn.
//
float(float previous, float node) Bot_CircuitDeadEnd =
{
	for (float depth = 0; depth < 4; depth++) {
		if (!Bot_CircuitOpen(node))
			return true;
		float onward = -1;
		for (float i = 0; i < bot_kite_nodes[node].count; i++) {
			float link = bot_kite_nodes[node].links[i];
			if (link == node || link == previous || !Bot_CircuitOpen(link))
				continue;
			if (onward >= 0)
				return false;
			onward = link;
		}
		if (onward < 0)
			return true;
		previous = node;
		node = onward;
	}
	return false;
};

float circuit_cursor, circuit_phase, circuit_revision;

//
// Bot_UpdateCircuit()
// Rebuild route preferences in batches after a door opens. Movement
// still checks the live door state while the scores are being updated.
//
void() Bot_UpdateCircuit =
{
	if (circuit_revision != bot_map_revision) {
		circuit_revision = bot_map_revision;
		circuit_cursor = circuit_phase = 0;
	}
	float budget = circuit_phase ? 96 : 16;
	while (budget-- > 0 && circuit_cursor < bot_circuit_size) {
		float i = circuit_cursor++;
		if (!circuit_phase) {
			bot_kite_nodes[i].through = Bot_CircuitOpen(i);
			bot_kite_nodes[i].dead_ends = 0;
			if (bot_kite_nodes[i].present) {
				for (float j = 0; j < bot_kite_nodes[i].count; j++) {
					if (Bot_CircuitDeadEnd(i, bot_kite_nodes[i].links[j]))
						bot_kite_nodes[i].dead_ends |= bot_circuit_link_bits[j];
				}
			}
		} else if (circuit_phase & 1) {
			if (!bot_kite_nodes[i].through)
				continue;
			float exits = 0;
			for (float j = 0; j < bot_kite_nodes[i].count; j++) {
				float linked = bot_kite_nodes[i].links[j];
				if (linked != i && bot_kite_nodes[linked].through)
					exits++;
			}
			if (exits < 2)
				bot_kite_nodes[i].through = 2;
		} else if (bot_kite_nodes[i].through == 2)
			bot_kite_nodes[i].through = false;
	}

	if (circuit_cursor >= bot_circuit_size) {
		circuit_cursor = 0;
		if (++circuit_phase == 9) {
			bot_circuit_revision = circuit_revision;
			circuit_phase = 0;
		}
	}
};

inline float(vector offset, vector segment, float length_squared) Bot_CircuitDistance =
{
	float fraction = clamp((offset * segment) / length_squared, 0, 1);
	vector distance = offset - segment * fraction;
	return distance * distance;
};

//
// Bot_CircuitClearance(bot, start, end)
// Estimate when moving enemies will cross a route segment.
//
float(bot_state *bot, vector start, vector end) Bot_CircuitClearance =
{
	if (!bot->kite_threat_count)
		return 240;
	vector segment = end - start;
	float length_squared = qc_max(1, segment * segment);
	float horizon = clamp(sqrt(length_squared) / 195, 0, 0.7);
	float clearance = 240 * 240;
	for (float i = 0; i < bot->kite_threat_count; i++) {
		vector offset = bot->kite_threats[i] - start;
		float square = Bot_CircuitDistance(offset, segment, length_squared);
		vector motion = bot->kite_threat_velocity[i];
		if (motion != '0 0 0') {
			vector relative = segment - motion * horizon;
			float moving_square = Bot_CircuitDistance(offset, relative, qc_max(1, relative * relative));
			if (moving_square < square)
				square = moving_square;
		}
		if (square < clearance)
			clearance = square;
	}
	return sqrt(clearance);
};

float(vector point) Bot_CircuitVisible =
{
	tracebox(self.origin, self.mins, self.maxs, point, true, self);
	return trace_fraction > 0.96 && !trace_startsolid;
};

float(bot_state *bot, vector point) Bot_CircuitEntry =
{
	// Score the lane the bot is entering. Counting its current
	// position makes a zombie at its heels block every exit equally.
	vector delta = point - self.origin;
	vector ahead = self.origin + normalize(delta) * clamp(vlen(delta) * 0.5, 0, 36);
	return Bot_CircuitClearance(bot, ahead, point);
};

float(vector start, vector point) Bot_CircuitTraffic =
{
	vector heading = normalize(point - start);
	float penalty = 0;
	for (float i = 0; i < bot_count; i++) {
		entity ally = bots[i].actor;
		if (ally == self || !Bot_Alive(ally))
			continue;
		vector offset = ally.origin - start;
		float along = offset * heading;
		if (along < 0 || along > 220 || fabs(offset_z) > 48)
			continue;
		offset -= heading * along;
		if (offset * offset >= 72 * 72)
			continue;
		// Leave room for a teammate who's already surrounded.
		// Otherwise a locally clear turn can bring two trains together.
		if (bots[i].kite_threat_count >= 2 && bots[i].nearest < 100) {
			penalty += 115;
			continue;
		}
		float flow = bots[i].move * heading;
		if (flow < -0.3)
			penalty += 80;
		else if (along < 52)
			penalty += 60;
		else if (flow > 0.65 && bots[i].kite_route_until > time)
			penalty -= 28;
	}
	return penalty;
};

float(bot_state *bot, float node) Bot_CircuitRecent =
{
	for (float i = 0; i < 3; i++) {
		if (bot->kite_recent[i] == node && bot->kite_recent_until[i] > time)
			return true;
	}
	return false;
};

float(bot_state *bot) Bot_CircuitRefill =
{
	return bot->objective.touch == WallWeapon_TouchTrigger && Bot_Ammo() <= getWeaponMag(self.weapon) &&
		(bot->objective.weapon == WALL_WEAPON_AMMO || Weapon_PlayerHasWeapon(self, bot->objective.weapon, true));
};

float(bot_state *bot, float node, vector heading) Bot_CircuitNext =
{
	float best = -1;
	float best_score = -99999;
	vector start = bot_kite_nodes[node].point;
	float has_refill = Bot_CircuitRefill(bot);
	vector refill = Bot_Center(bot->objective);
	for (float i = 0; i < bot_kite_nodes[node].count; i++) {
		float next = bot_kite_nodes[node].links[i];
		if (next == node || next == bot->kite_previous || !Bot_CircuitOpen(next))
			continue;
		if (next == bot->kite_blocked && time < bot->kite_blocked_until)
			continue;
		if (Bot_CircuitRecent(bot, next))
			continue;
		vector point = bot_kite_nodes[next].point;
		float clearance = Bot_CircuitClearance(bot, start, point);
		// Reject branches that terminate before the next junction.
		float onward = -1;
		for (float j = 0; j < bot_kite_nodes[next].count; j++) {
			float beyond = bot_kite_nodes[next].links[j];
			if (beyond == node || beyond == next || !Bot_CircuitOpen(beyond))
				continue;
			onward = qc_max(onward, Bot_CircuitClearance(bot, point, bot_kite_nodes[beyond].point));
			if (onward >= 240)
				break;
		}
		float score = clearance + onward * 0.5;
		if (onward < 0)
			score -= 140;
		if (bot_kite_nodes[node].dead_ends & bot_circuit_link_bits[i])
			score -= 180;
		if (bot_kite_nodes[next].through)
			score += 95;
		if (has_refill)
			score += clamp(vlen(refill - start) - vlen(refill - point), -100, 100);
		score -= Bot_CircuitTraffic(start, point);
		score += normalize(point - start) * heading * 60;
		if (score > best_score) {
			best_score = score;
			best = next;
		}
	}
	return best;
};

float(bot_state *bot) Bot_FollowCircuit =
{
	if (!bot_circuit_size)
		return false;

	float node = bot->kite_node;
	if (bot->kite_route_until > time) {
		vector point = bot_kite_nodes[node].point;
		float distance_to_turn = vlen(point - self.origin);
		if (distance_to_turn < 42) {
			float next = Bot_CircuitNext(bot, node, bot->kite_heading);
			// Reach the corner before cutting across it. A clear link
			// from the node may still cross a wall from here.
			float cutting_corner = false;
			if (next >= 0 && distance_to_turn > 16)
				cutting_corner = !Bot_CircuitVisible(bot_kite_nodes[next].point);
			if (!cutting_corner) {
				bot->kite_recent[bot->kite_history_cursor] = node;
				bot->kite_recent_until[bot->kite_history_cursor] = time + 4;
				bot->kite_history_cursor = (bot->kite_history_cursor + 1) % 3;
				if (next >= 0) {
					bot->kite_previous = node;
					bot->kite_node = node = next;
					bot->kite_route_until = time + 3;
				} else
					bot->kite_route_until = 0;
			}
		}
		if (bot->kite_route_until > time) {
			point = bot_kite_nodes[node].point;
			vector heading = point - self.origin;
			heading_z = 0;
			heading = normalize(heading);
			// Check the next steps as other players and zombies move.
			float lookahead = clamp(vlen(point - self.origin), 0, 72);
			if (Bot_CircuitOpen(node) && Bot_CircuitEntry(bot, self.origin + heading * lookahead) > 35 &&
				Bot_CircuitVisible(point)) {
				bot->kite_heading = bot->move = heading;
				return true;
			}
			bot->kite_blocked = node;
			bot->kite_blocked_until = time + 1.6;
			bot->kite_route_until = 0;
		}
	}
	if (time < bot->next_kite_route)
		return false;
	bot->next_kite_route = time + 0.65;

	// Limit graph lookahead to nearby candidates that already have
	// a clear lead over most nodes. Only hull-test the finalists.
	float candidates[BOT_CIRCUIT_CHOICES];
	float scores[BOT_CIRCUIT_CHOICES];
	float has_refill = Bot_CircuitRefill(bot);
	vector refill = Bot_Center(bot->objective);
	float from_refill = vlen(refill - self.origin);
	for (float i = 0; i < BOT_CIRCUIT_CHOICES; i++) {
		candidates[i] = -1;
		scores[i] = -99999;
	}
	for (float i = 0; i < bot_circuit_size; i++) {
		vector candidate_point = bot_kite_nodes[i].point;
		vector delta = candidate_point - self.origin;
		float distance = delta * delta;
		if (fabs(delta_z) > 48 || distance < 48 * 48 || distance > 330 * 330)
			continue;
		if (!Bot_CircuitOpen(i) || i == bot->kite_previous || !bot_kite_nodes[i].count)
			continue;
		if (i == bot->kite_blocked && time < bot->kite_blocked_until)
			continue;
		if (Bot_CircuitRecent(bot, i))
			continue;
		float clearance = Bot_CircuitEntry(bot, candidate_point);
		if (clearance < 48)
			continue;
		float score = clearance - sqrt(distance) * 0.23 + normalize(delta) * bot->kite_heading * 48;
		if (bot_kite_nodes[i].through)
			score += 95;
		if (has_refill)
			score += clamp(from_refill - vlen(refill - candidate_point), -100, 100);
		score -= Bot_CircuitTraffic(self.origin, candidate_point);
		for (float j = 0; j < BOT_CIRCUIT_CHOICES; j++) {
			if (score <= scores[j])
				continue;
			for (float k = BOT_CIRCUIT_CHOICES - 1; k > j; k--) {
				candidates[k] = candidates[k - 1];
				scores[k] = scores[k - 1];
			}
			candidates[j] = i;
			scores[j] = score;
			break;
		}
	}
	for (float i = 0; i < BOT_CIRCUIT_CHOICES; i++) {
		float candidate = candidates[i];
		if (candidate < 0)
			break;
		vector entry_heading = normalize(bot_kite_nodes[candidate].point - self.origin);
		float exit_node = Bot_CircuitNext(bot, candidate, entry_heading);
		if (exit_node < 0)
			scores[i] = -99999;
		else {
			scores[i] += Bot_CircuitClearance(bot, bot_kite_nodes[candidate].point, bot_kite_nodes[exit_node].point) * 0.5;
			// A nearby waypoint isn't much of an escape if the only
			// continuation sends us back toward where we started.
			vector exit_heading = normalize(bot_kite_nodes[exit_node].point - bot_kite_nodes[candidate].point);
			if (entry_heading * exit_heading < -0.35)
				scores[i] -= 100;
		}
	}
	for (float attempt = 0; attempt < 3; attempt++) {
		float best = -1;
		float score = -99999;
		for (float i = 0; i < BOT_CIRCUIT_CHOICES; i++) {
			if (scores[i] > score) {
				score = scores[i];
				best = i;
			}
		}
		if (best < 0)
			break;
		node = candidates[best];
		scores[best] = -99999;
		if (!Bot_CircuitVisible(bot_kite_nodes[node].point))
			continue;
		bot->kite_node = node;
		bot->kite_route_until = time + 3;
		vector route_direction = bot_kite_nodes[node].point - self.origin;
		route_direction_z = 0;
		bot->kite_heading = bot->move = normalize(route_direction);
		return true;
	}
	return false;
};
