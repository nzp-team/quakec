/*
	server/weapons/monkey_bomb.qc

	Monkey Bomb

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

#define MONKEY_WIND_TIME 2.35
#define MONKEY_WIND_HOLD_FRAME 35
#define MONKEY_THROW_TIME 0.2
#define MONKEY_FUSE 7.5
#define MONKEY_FRAME_TIME 0.05
#define MONKEY_ATTRACT_RANGE 1536
#define MONKEY_GREET_COUNT 12
#define MONKEY_DEATH_COUNT 13

float() Equipment_CanUse;
void() Betty_Stow;

void() Monkey_Precache =
{
	precache_sound("sounds/misc/giggle.wav");
	precache_sound("sounds/weapons/monkey/wind.wav");
	precache_sound("sounds/weapons/monkey/pain.wav");
	precache_sound("sounds/weapons/monkey/cymbal.wav");

	for (float i = 0; i < 3; i++) {
		precache_sound(sprintf("sounds/weapons/monkey/tune_%g.wav", i));
		precache_sound(sprintf("sounds/weapons/monkey/throw_%g.wav", i));
	}
	for (float i = 0; i < MONKEY_GREET_COUNT; i++)
		precache_sound(sprintf("sounds/weapons/monkey/greet_%g.wav", i));
	for (float i = 0; i < MONKEY_DEATH_COUNT; i++)
		precache_sound(sprintf("sounds/weapons/monkey/death_%g.wav", i));
};

void(entity monkey) Monkey_PlayCymbal =
{
	PLAYSOUND(monkey, CHAN_ITEM, "sounds/weapons/monkey/cymbal.wav", 0.24, 2, 0);
};

void(entity bomb) Monkey_Remove =
{
	Lure_Deactivate(bomb);
	remove(bomb);
};

void() Monkey_FloatAway =
{
	float elapsed = clamp(time - self.ltime, 0, 1);
	if (elapsed >= 1) {
		remove(self);
		return;
	}

	float rise;
	if (elapsed < 0.25)
		rise = 160 * elapsed * elapsed;
	else if (elapsed > 0.75)
		rise = 60 - 160 * (1 - elapsed) * (1 - elapsed);
	else
		rise = 80 * (elapsed - 0.125);

	vector position = self.oldorigin + [0, 0, rise];
	makevectors([0, elapsed * 900, 0]);
	position += self.movedir * v_forward_y * 1.5;
	setorigin(self, position);
	self.nextthink = clamp(time + MONKEY_FRAME_TIME, time, self.ltime + 1);
};

void() Monkey_OutOfBounds =
{
	Lure_Deactivate(self);
	self.classname = "monkey_stolen";
	self.touch = SUB_Null;
	self.solid = SOLID_NOT;
	self.movetype = MOVETYPE_NONE;
	self.velocity = self.avelocity = '0 0 0';
	self.flags &= ~FL_ONGROUND;
	self.oldorigin = self.origin;
	self.movedir = [self.origin_y, self.origin_x, 0];
	if (self.movedir_y < 0 || (self.movedir_x > 0 && self.movedir_y > 0))
		self.movedir_y = -self.movedir_y;
	else if (self.movedir_x < 0)
		self.movedir_x = -self.movedir_x;
	self.movedir = normalize(self.movedir);
	self.ltime = time;
	self.think = Monkey_FloatAway;
	self.nextthink = time + MONKEY_FRAME_TIME;

	for (float channel = CHAN_WEAPON; channel <= CHAN_ITEM; channel++)
		Sound_StopSound(MSG_BROADCAST, self, channel);
	Sound_PlaySound(world, "sounds/misc/giggle.wav", SOUND_TYPE_ENV_VOICE, SOUND_PRIORITY_PLAYALWAYS);
};

void(entity bomb) Monkey_Hurt =
{
	if (bomb.grenade_delay)
		Sound_StopSound(MSG_BROADCAST, bomb, CHAN_WEAPON);
	PLAYSOUND(bomb, CHAN_ITEM, "sounds/weapons/monkey/pain.wav", 0.66, 2, 0);
	Monkey_Remove(bomb);
};

void() Monkey_Touch =
{
	if (other == world && pointcontents(self.origin + normalize(self.velocity) * 4) == CONTENT_SKY) {
		Monkey_OutOfBounds();
		return;
	}

	self.velocity *= 0.5;
};

void() Monkey_Think =
{
	float contents = pointcontents(self.origin);
	if (contents == CONTENT_SKY || contents == CONTENT_SOLID ||
		(!self.grenade_delay && time >= self.ltime + 8)) {
		Monkey_OutOfBounds();
		return;
	}

	if (!self.grenade_delay && (self.flags & FL_ONGROUND)) {
		float in_zone = Lure_InZone(self.origin + '0 0 8');
		if ((!in_zone && self.monkey_check_zone) || !Lure_Reachable(self)) {
			Monkey_OutOfBounds();
			return;
		}
		self.grenade_delay = time + MONKEY_FUSE;
		self.avelocity = '0 0 0';
		PLAYSOUND(self, CHAN_WEAPON, sprintf("sounds/weapons/monkey/tune_%g.wav", floor(random() * 3)), 0.28, 3, 0);
	}

	if (self.grenade_delay) {
		if (time >= self.grenade_delay) {
			Sound_PlaySound(self, "sounds/weapons/grenade/explode.wav", SOUND_TYPE_WEAPON_EXPLODE, SOUND_PRIORITY_PLAYALWAYS);
			DamgageExplode(self, self.owner, 1200, 75, 256);
			CallExplosion(self.origin);
			Monkey_Remove(self);
			return;
		}

		if (self.frame >= 9)
			self.frame = 1;
		else
			self.frame += 1;
		self.angles_y += self.avelocity_y * MONKEY_FRAME_TIME;
		if (self.frame == 2)
			Monkey_PlayCymbal(self);
		if (self.frame == 3) {
			self.avelocity_y = 45 / ((8 - 3) * MONKEY_FRAME_TIME);
		} else if (self.frame == 8) {
			self.avelocity_y = 0;
		}
		if (!self.count && time >= self.grenade_delay - MONKEY_FUSE + 5.8) {
			self.count = 1;
			PLAYSOUND(self, CHAN_VOICE, sprintf("sounds/weapons/monkey/death_%g.wav", floor(random() * MONKEY_DEATH_COUNT)), 0.75, 2, 0);
		}
	}

	self.nextthink = time + MONKEY_FRAME_TIME;
};

void() Monkey_Cancel =
{
	if (self.equipment_action.item_id != EQUIPMENT_MONKEY)
		return;
	if (self.weapon_anim_type == GRENADE)
		Equipment_Finish(0);
	else
		self.equipment_action.item_id = self.equipment_action.state = self.equipment_action.input = 0;
};

void() Monkey_Release =
{
	if (self.equipment_action.item_id != EQUIPMENT_MONKEY)
		return;
	if (self.equipment[EQUIPMENT_SLOT_MONKEY].count < 1 || !Equipment_CanUse()) {
		Monkey_Cancel();
		return;
	}

	makevectors(self.v_angle);
	vector eye = self.origin + self.view_ofs;
	vector release = eye + v_forward * 12;
	traceline(eye, release, false, self);
	if (trace_fraction < 1 || trace_startsolid)
		release = eye;

	entity bomb = spawn();
	bomb.owner = self;
	bomb.classname = "monkey_bomb";
	bomb.ltime = time;
	bomb.monkey_check_zone = Lure_InZone(self.origin);
	bomb.movetype = MOVETYPE_BOUNCE;
	bomb.solid = SOLID_BBOX;
	bomb.velocity = v_forward * GRENADE_THROW_SPEED;
	bomb.angles_y = self.v_angle_y;
	bomb.touch = Monkey_Touch;
	bomb.think = Monkey_Think;
	bomb.nextthink = time + MONKEY_FRAME_TIME;
	setmodel(bomb, GetWeaponModel(W_MONKEY, 1));
	setsize(bomb, '0 0 0', '0 0 0');
	setorigin(bomb, release);
	PLAYSOUND(bomb, CHAN_VOICE, sprintf("sounds/weapons/monkey/throw_%g.wav", floor(random() * 3)), 0.78, 1, 0);
	Lure_Activate(bomb, MONKEY_ATTRACT_RANGE);

	self.equipment[EQUIPMENT_SLOT_MONKEY].count -= 1;
	SetUpdate(self, UT_HUD, 7, 0, 0);
	Equipment_Finish(0);
};

void() Monkey_Throw =
{
	if (self.equipment_action.item_id != EQUIPMENT_MONKEY)
		return;
	self.equipment_action.state = EQUIPMENT_RELEASING;
	Set_W_Frame(36, 39, MONKEY_THROW_TIME, 0, GRENADE, Monkey_Release, "models/weapons/monkey/v_monkey.mdl", true, S_RIGHT, true);
};

void(optional float hold_grenade) Monkey_Begin =
{
	if (self.equipment[EQUIPMENT_SLOT_MONKEY].count < 1 || !Equipment_CanUse() ||
		self.isBuying || self.zoom || self.throw_delay > time || self.grenade_delay > time ||
		(self.equipment_action.item_id && (self.equipment_action.item_id != EQUIPMENT_BETTY ||
		self.equipment_action.state != EQUIPMENT_READY)) || self.weapon_burst_count || self.switch_delay > time)
		return;

	if (self.equipment_action.item_id == EQUIPMENT_BETTY)
		Betty_Stow();
	W_SprintStop();
	W_HideCrosshair(self);

	self.isBuying = true;
	self.equipment_action.item_id = EQUIPMENT_MONKEY;
	self.equipment_action.state = EQUIPMENT_PRIMING;
	self.equipment_action.input = hold_grenade ? EQUIPMENT_INPUT_GRENADE : EQUIPMENT_INPUT_TACTICAL;
	self.reload_delay2 = self.fire_delay2 = self.throw_delay = self.reload_delay = self.fire_delay =
		time + MONKEY_WIND_TIME + MONKEY_THROW_TIME + 0.4;
	Set_W_Frame(1, MONKEY_WIND_HOLD_FRAME, MONKEY_WIND_TIME, 0, GRENADE, Monkey_Throw, "models/weapons/monkey/v_monkey.mdl", true, S_RIGHT, true);
	PLAYSOUND(self, CHAN_VOICE, sprintf("sounds/weapons/monkey/greet_%g.wav", floor(random() * MONKEY_GREET_COUNT)), 0.75, 2, 0);
};

float() Monkey_HoldFrame =
{
	return self.equipment_action.state == EQUIPMENT_PRIMING && self.weaponframe == MONKEY_WIND_HOLD_FRAME &&
		(self.equipment_action.input == EQUIPMENT_INPUT_GRENADE ? self.button3 : self.button_tactical);
};

void() Monkey_Frame =
{
	if (self.equipment_action.state != EQUIPMENT_PRIMING)
		return;
	if (self.weaponframe == 9)
		PLAYSOUND(self, CHAN_BODY, "sounds/weapons/monkey/wind.wav", 0.30, 2, 0);
	if (self.weaponframe == 10 || self.weaponframe == 16 || self.weaponframe == 19 ||
		self.weaponframe == 22 || self.weaponframe == 25)
		Monkey_PlayCymbal(self);
};
