/*
	server/weapons/crossbow.qc

	Explosive crossbow bolts

	Copyright (C) 2026 NZ:P Team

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

void() Zombie_BoltTaunt;

void() Crossbow_BoltThink =
{
	entity holder = self.aiment;
	if (holder != world) {
		if (holder.solid == SOLID_NOT || holder.deadflag || (holder.classname == "player" && holder.is_spectator)) {
			self.aiment = world;
		} else {
			makevectors([0, holder.angles_y, 0]);
			setorigin(self, holder.origin + v_forward * self.v_angle_x + v_right * self.v_angle_y + '0 0 1' * self.v_angle_z);
			self.angles_y = holder.angles_y + self.ideal_yaw;
		}
	}

	if (self.grenade_delay <= time) {
		if (self.lure_range)
			Lure_Deactivate(self);
		Sound_PlaySound(self, "sounds/weapons/grenade/explode.wav", SOUND_TYPE_WEAPON_EXPLODE, SOUND_PRIORITY_PLAYALWAYS);
		float damage = self.weapon == W_LAWTON ? 2500 : 400;
		DamgageExplode(self, self.owner, Gamemode_GetWeaponDamage(damage, self.weapon, self.boxstatus), self.weapon == W_LAWTON ? 225 : 75, 200);
		CallExplosion(self.origin);
		remove(self);
		return;
	}

	if (time >= self.lastsound_time) {
		PLAYSOUND(self, CHAN_WEAPON, "sounds/weapons/crossbow/fuse.wav", 0.35, 2, 0);
		self.lastsound_time = time + (self.grenade_delay - time < 1 ? 0.25 : 0.65);
	}

	holder = self.aiment;
	if (self.weapon == W_LAWTON && holder.classname == "ai_zombie" && holder.health > 0 && !holder.outside &&
		!holder.state && !holder.crawling && holder.bolt_taunt_until <= time) {
		entity bolt = self;
		self = holder;
		self.bolt_taunt_until = bolt.grenade_delay;
		Zombie_BoltTaunt();
		self = bolt;
	}

	self.nextthink = clamp(time + 0.05, time, self.grenade_delay);
};

void() Crossbow_BoltTouch =
{
	if (other == self.owner || (other != world && other.solid <= SOLID_TRIGGER))
		return;

	vector direction = normalize(self.velocity);
	if (direction != '0 0 0')
		self.angles = vectoangles(direction);
	if (pointcontents(self.origin + direction * 4) == CONTENT_SKY) {
		remove(self);
		return;
	}

	entity holder = other;
	float headshot = holder.classname == "ai_zombie_head";
	if (headshot || holder.classname == "ai_zombie_larm" || holder.classname == "ai_zombie_rarm")
		holder = holder.owner;

	self.movetype = MOVETYPE_NONE;
	self.solid = SOLID_NOT;
	self.velocity = '0 0 0';
	self.touch = SUB_Null;
	self.think = Crossbow_BoltThink;
	self.grenade_delay = time + (self.weapon == W_LAWTON ? 4 : 1.5);
	self.aiment = holder;

	if (holder != world) {
		vector offset = self.origin - holder.origin;
		makevectors([0, holder.angles_y, 0]);
		self.v_angle = [offset * v_forward, offset * v_right, offset_z];
		self.ideal_yaw = self.angles_y - holder.angles_y;
	} else {
		setorigin(self, self.origin - direction * 6);
	}

	if ((holder.flags & FL_MONSTER) && holder.health > 0) {
		float damage = getWeaponDamage(self.weapon, self.boxstatus);
		if (headshot && self.weapon == W_LAWTON)
			damage = Gamemode_GetWeaponDamage(3000, self.weapon, self.boxstatus);
		DamageHandler(holder, self.owner, damage, headshot ? DMG_TYPE_HEADSHOT : DMG_TYPE_UPPERTORSO);
	}

	Sound_PlaySound(self, "sounds/weapons/crossbow/impact.wav", SOUND_TYPE_WEAPON_OTHER, SOUND_PRIORITY_PLAYALWAYS);

	if (self.weapon == W_LAWTON && Lure_Reachable(self)) {
		Lure_Activate(self, 1536);
		self.effects |= EF_REDLIGHT;
	}

	Crossbow_BoltThink();
};

void() Crossbow_Fire =
{
	makevectors(self.v_angle);
	entity bolt = spawn();
	bolt.classname = "crossbow_bolt";
	bolt.owner = self;
	bolt.weapon = self.weapon;
	bolt.boxstatus = self.weapons[0].weapon_tier;
	bolt.movetype = MOVETYPE_TOSS;
	bolt.solid = SOLID_BBOX;
	bolt.velocity = v_forward * 4180 + '0 0 90';
	bolt.angles = vectoangles(bolt.velocity);
	bolt.touch = Crossbow_BoltTouch;
	bolt.think = SUB_Remove;
	bolt.nextthink = time + 5;
	setmodel(bolt, "models/weapons/crossbow/arrow.mdl");
	setsize(bolt, '0 0 0', '0 0 0');
	setorigin(bolt, self.origin + self.view_ofs);
};
