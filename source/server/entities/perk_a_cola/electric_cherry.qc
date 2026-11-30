/*
	server/entities/perk_a_cola/electric_cherry.qc

	Electric Cherry discharge and stun

	Copyright (C) 2021-2024 NZ:P Team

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

.float cherry_stun_until;
.float cherry_reload_weapon;
.float cherry_chain;
.float cherry_chain_until;

//
// Cherry_StunThink()
// Keeps the zombie in place until the shock wears off.
//
void() Cherry_StunThink =
{
	if (time >= self.cherry_stun_until) {
		self.th_walk();
		return;
	}

	if (self.classname == "ai_dog")
		self.frame = 19 + floor(random() * 6);
	else if (self.crawling != true)
		self.frame = 2 + floor(random() * 5);
	self.nextthink = time + 0.08;
};

//
// Cherry_Hit(enemy, client, damage)
// Sparks and damages the enemy, stunning it if it can move freely.
//
void(entity enemy, entity client, float damage) Cherry_Hit =
{
	vector spark = enemy.origin + '0 0 13';
	if (enemy.classname == "ai_dog")
		spark = enemy.origin;
	else if (enemy.crawling == true)
		spark = enemy.origin - '0 0 18';
	tesla_spark(spark);
	DamageHandler(enemy, client, damage, DMG_TYPE_TESLA);

	if (enemy.health <= 0 || enemy.deadflag || enemy.outside || enemy.state || enemy.electro_targeted || !(enemy.flags & FL_ONGROUND))
		return;

	enemy.is_attacking = false;
	enemy.velocity_x = 0;
	enemy.velocity_y = 0;
	enemy.cherry_stun_until = time + 2;
	enemy.think = Cherry_StunThink;
	enemy.nextthink = time + 0.05;
};

//
// Cherry_SendPulse(client, radius)
// Places the particle effect at the player's feet.
//
void(entity client, float radius) Cherry_SendPulse =
{
	vector feet = client.origin;
	feet_z += client.mins_z;
	traceline(feet + '0 0 2', feet - '0 0 24', TRUE, client);
	if (trace_fraction < 1 && !trace_startsolid)
		feet = trace_endpos;

	WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte(MSG_BROADCAST, TE_ELECTRIC_CHERRY);
	WriteCoord(MSG_BROADCAST, feet_x);
	WriteCoord(MSG_BROADCAST, feet_y);
	WriteCoord(MSG_BROADCAST, feet_z);
	WriteShort(MSG_BROADCAST, radius);
	WriteEntity(MSG_BROADCAST, client);
	WriteCoord(MSG_BROADCAST, feet_z - client.origin_z);
};

//
// Cherry_Discharge(client, radius, damage, limit)
// Shocks nearby enemies, closest first when capped.
//
void(entity client, float radius, float damage, float limit) Cherry_Discharge =
{
	Cherry_SendPulse(client, radius);

	entity enemy, targets[8];
	float distances[8], count = 0;

	for (enemy = nextent(world); enemy != world; enemy = nextent(enemy)) {
		if (enemy.classname != "ai_zombie" && enemy.classname != "ai_dog")
			continue;
		if (enemy.health <= 0 || enemy.deadflag || (enemy.classname == "ai_zombie" && cvar("sv_headshotonly") == 1))
			continue;

		float distance = vlen(enemy.origin - client.origin);
		if (distance > radius || !CanDamage(enemy, client))
			continue;

		if (!limit) {
			Cherry_Hit(enemy, client, damage);
			continue;
		}

		float index = count;
		if (index == limit)
			index--;
		if (count == limit && distance >= distances[index])
			continue;
		while (index > 0) {
			if (distance >= distances[index - 1])
				break;
			targets[index] = targets[index - 1];
			distances[index] = distances[index - 1];
			index--;
		}
		targets[index] = enemy;
		distances[index] = distance;
		if (count < limit)
			count++;
	}

	for (float i = 0; i < count; i++)
		Cherry_Hit(targets[i], client, damage);
};

//
// Cherry_Reload(side, delay)
// Charges the pulse from the magazine before the reload adds ammo.
//
void(float side, float delay) Cherry_Reload =
{
	if (!(self.perks & P_CHERRY) || self.downed || self.cherry_reload_weapon == self.weapon)
		return;

	float capacity = getWeaponMag(self.weapon);
	if (capacity <= 0)
		return;

	float rounds_left = self.weapons[0].weapon_magazine;
	if (side == S_LEFT)
		rounds_left = self.weapons[0].weapon_magazine_left;

	self.cherry_reload_weapon = self.weapon;
	if (time >= self.cherry_chain_until)
		self.cherry_chain = 0;
	self.cherry_chain_until = time + delay + 3;
	self.cherry_chain++;

	if (self.cherry_chain > 4)
		return;

	float charge = clamp(1 - rounds_left / capacity, 0, 1);
	float limit = 0;
	switch (self.cherry_chain) {
		case 2:
			limit = 8;
			break;
		case 3:
			limit = 4;
			break;
		case 4:
			limit = 2;
			break;
	}

	PLAYSOUND(self, CHAN_AUTO, "sounds/machines/cherry.wav", 0.45, 1, 100);
	Cherry_Discharge(self, 32 + 96 * charge, 1 + 1044 * charge, limit);
};

//
// Cherry_Downed(client)
// Releases a final discharge before the perk is lost.
//
void(entity client) Cherry_Downed =
{
	if (client.perks & P_CHERRY)
		Cherry_Discharge(client, 500, 1000, 0);

	client.cherry_reload_weapon = 0;
	client.cherry_chain = 0;
	client.cherry_chain_until = 0;
};
