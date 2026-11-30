/*
	server/weapons/zombie_lure.qc

	Zombie lure targeting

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

float(vector point) Lure_InZone =
{
	for (float i = 0; i < num_zones; i++) {
		for (float j = 0; j < stored_zones[i].num_brushes; j++) {
			vector mins = stored_zones[i].brush_mins[j];
			vector maxs = stored_zones[i].brush_maxs[j];
			if (point_x >= mins_x && point_x <= maxs_x &&
				point_y >= mins_y && point_y <= maxs_y &&
				point_z >= mins_z && point_z <= maxs_z)
				return true;
		}
	}
	return false;
};

entity active_lures;
float lure_next_update;

entity(entity zombie) Lure_FindTarget =
{
	entity best = world;
	float best_score = 99999999;
	for (entity lure = active_lures; lure; lure = lure.lure_next) {
		if (lure.aiment == zombie)
			continue;
		vector offset = zombie.origin - lure.origin;
		float score = offset * offset - 10000;
		if (score < best_score && score < lure.lure_range * lure.lure_range) {
			best = lure;
			best_score = score;
		}
	}
	return best;
};

void(entity zombie, entity target) Lure_SetTarget =
{
	if (zombie.goalentity == zombie.enemy)
		zombie.goalentity = zombie.goaldummy;
	zombie.enemy = target;
	zombie.enemy_timeout = 0;
	zombie.chase_enemy_time = 0;
	zombie.path_direct_retry_time = 0;
};

// All active projectiles share a single retarget pass.
void() Lure_UpdateTargets =
{
	if (!active_lures || time < lure_next_update)
		return;
	lure_next_update = time + 0.25;
	for (entity zombie = find(world, classname, "ai_zombie"); zombie;
		zombie = find(zombie, classname, "ai_zombie")) {
		if (zombie.outside || zombie.deadflag)
			continue;
		entity target = Lure_FindTarget(zombie);
		if (target != zombie.enemy && (target || zombie.enemy.lure_range))
			Lure_SetTarget(zombie, target);
	}
};

void(entity lure, float range) Lure_Activate =
{
	lure.lure_range = range;
	lure.lure_next = active_lures;
	active_lures = lure;
	lure_next_update = 0;
};

void(entity lure) Lure_Deactivate =
{
	entity previous = world;
	for (entity entry = active_lures; entry; entry = entry.lure_next) {
		if (entry == lure) {
			if (previous)
				previous.lure_next = entry.lure_next;
			else
				active_lures = entry.lure_next;
			break;
		}
		previous = entry;
	}
	lure.lure_next = world;
	lure.lure_range = 0;
	// Release references before the engine can reuse this edict.
	for (entity zombie = find(world, classname, "ai_zombie"); zombie;
		zombie = find(zombie, classname, "ai_zombie")) {
		if (zombie.enemy == lure)
			Lure_SetTarget(zombie, world);
	}
	lure_next_update = 0;
};

vector(entity bomb, optional entity zombie) Lure_TargetOrigin =
{
	vector position = bomb.origin;
	traceline(position, position - '0 0 256', true, bomb);
	if (!trace_startsolid && !trace_allsolid && trace_fraction < 1 && trace_plane_normal_z > 0.7)
		position = trace_endpos;
	position += '0 0 32';
	if (zombie != world && bomb.classname == "crossbow_bolt" && bomb.aiment == world) {
		vector offsets[] = { '36 0 0', '0 36 0', '-36 0 0', '0 -36 0' };
		vector approach = position + offsets[etof(zombie) & 3];
		traceline(position, approach, true, bomb);
		if (!trace_startsolid && trace_fraction == 1) {
			traceline(approach, approach - '0 0 64', true, bomb);
			if (!trace_startsolid && trace_fraction < 1 && trace_plane_normal_z > 0.7)
				return trace_endpos + '0 0 32';
		}
	}
	return position;
};

float(entity bomb) Lure_Reachable =
{
	entity player = bomb.owner;
	if (player.classname != "player" || player.health <= 0 || player.downed || player.is_spectator) {
		player = find(world, classname, "player");
		while (player != world && (player.health <= 0 || player.downed || player.is_spectator))
			player = find(player, classname, "player");
	}

	return player != world && Do_Pathfind_psp(player, bomb, false, true, Lure_TargetOrigin(bomb)) != 0;
};
