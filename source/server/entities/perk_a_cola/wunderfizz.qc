/*
	server/entities/perk_a_cola/wunderfizz.qc

	Der Wunderfizz machine logic.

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

#define FIZZ_IDLE       0
#define FIZZ_SPINNING   1
#define FIZZ_OFFER      2
#define FIZZ_TEDDY      3

entity fizz_active;
entity fizz_ball;
float fizz_limit_prompt;

.entity fizz_bottle;
.entity fizz_spark;
.float fizz_perks;
.float fizz_result;
.float fizz_uses;
.float fizz_move_after;
.float fizz_price;
.float fizz_spin_sound;
.float fizz_vortex_sound;

float(entity machine, entity player) Fizz_AvailablePerks =
{
	float available = machine.fizz_perks & ~player.perks;
	if (cvar("sv_difficulty") == 3) {
		available &= ~P_JUG;
		if (player_count == 1)
			available &= ~P_REVIVE;
	}
	return available;
};

float(float mask) Fizz_RandomPerk =
{
	float count = 0;
	float selected = 0;
	for (float i = 0; i < perk_bottles.length; i++) {
		float perk = perk_bottles[i].perk;
		if (mask & perk) {
			count++;
			if (random() * count < 1)
				selected = perk;
		}
	}
	return selected;
};

entity(entity excluded) Fizz_RandomLocation =
{
	entity machine = world;
	entity selected = world;
	float count = 0;
	while ((machine = find(machine, classname, "perk_wunderfizz"))) {
		if (machine == excluded)
			continue;
		count++;
		if (random() * count < 1)
			selected = machine;
	}
	return selected;
};

vector(entity machine, vector offset) Fizz_Offset =
{
	makevectors(machine.angles);
	return machine.origin + v_forward * offset_x + v_right * offset_y + v_up * offset_z;
};

void(entity beam, vector start, vector end) Fizz_Lightning =
{
	WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte(MSG_BROADCAST, TE_LIGHTNING1);
	WriteEntity(MSG_BROADCAST, beam);
	WriteCoord(MSG_BROADCAST, start_x);
	WriteCoord(MSG_BROADCAST, start_y);
	WriteCoord(MSG_BROADCAST, start_z);
	WriteCoord(MSG_BROADCAST, end_x);
	WriteCoord(MSG_BROADCAST, end_y);
	WriteCoord(MSG_BROADCAST, end_z);
};

void() Fizz_Locator =
{
	vector orb = fizz_ball.origin;
	traceline(orb, orb + '0 0 384', true, fizz_ball);
	float height = floor((trace_endpos_z - orb_z - 8) / 30) * 30;
	if (height >= 30)
		Fizz_Lightning(fizz_ball, orb + [0, 0, height], orb);
	sound(fizz_ball, CHAN_AUTO, "sounds/machines/wunderfizz/locator.wav", 0.85, 0.6);
};

void() Fizz_Think;

void(entity machine) Fizz_Activate =
{
	fizz_active = machine;
	machine.frame = 0;
	machine.effects = 0;
	Light_Lime(machine);
	machine.fizz_uses = 0;
	machine.fizz_move_after = 4 + floor(random() * 3);
	machine.think = Fizz_Think;
	machine.nextthink = time + 0.1;

	setmodel(fizz_ball, "models/machines/hl_scale/fizz/fizz_ball.mdl");
	setorigin(fizz_ball, Fizz_Offset(machine, machine.box1));
	fizz_ball.angles = machine.angles;
};

void() Fizz_Start =
{
	Fizz_Activate(Fizz_RandomLocation(world));
};

void() Fizz_Land =
{
	Fizz_Activate(self.owner);
};

void() Fizz_Descend =
{
	vector position = Fizz_Offset(self.owner, self.owner.box1);
	setorigin(self, position + '0 0 384');
	setmodel(self, "models/machines/hl_scale/fizz/fizz_ball.mdl");
	self.angles = self.owner.angles;
	self.ltime = time;
	SUB_CalcMove(position, 256, Fizz_Land);
};

void() Fizz_AboveMachine =
{
	setmodel(self, "");
	self.think = Fizz_Descend;
	self.nextthink = time + 7;
};

void() Fizz_RemoveDisplay =
{
	if (self.fizz_spark) {
		remove(self.fizz_spark);
		self.fizz_spark = world;
	}
	if (self.fizz_bottle) {
		remove(self.fizz_bottle);
		self.fizz_bottle = world;
	}
	fizz_ball.avelocity = '0 0 0';
};

float(float channel, string sample, float volume, float duration, float repeat_at) Fizz_RepeatSound =
{
	if (time >= repeat_at) {
		sound(self, channel, sample, volume, 1, 100, SOUNDFLAG_KEEP_INAUDIBLE);
		repeat_at = time + duration;
	}
	if (repeat_at < self.nextthink)
		self.nextthink = repeat_at;
	return repeat_at;
};

void() Fizz_UpdateSounds =
{
	self.fizz_spin_sound = Fizz_RepeatSound(CHAN_BODY, "sounds/machines/wunderfizz/spin_loop.wav", 0.36, 17319 / 22050, self.fizz_spin_sound);
	self.fizz_vortex_sound = Fizz_RepeatSound(CHAN_ITEM, "sounds/machines/wunderfizz/vortex_loop.wav", 0.13, 22272 / 22050, self.fizz_vortex_sound);
};

void() Fizz_StopLoops =
{
	Sound_StopSound(MSG_ALL, self, CHAN_BODY);
	Sound_StopSound(MSG_ALL, self, CHAN_ITEM);
	self.fizz_spin_sound = self.fizz_vortex_sound = 0;
};

void() Fizz_StartSpin =
{
	self.state = FIZZ_SPINNING;
	self.ltime = time + 3;
	self.nextthink = time + 0.1;
	self.effects = 0;
	Light_Cyan(self);
	fizz_ball.avelocity = '240 0 0';
	sound(self, CHAN_WEAPON, "sounds/machines/wunderfizz/start.wav", 0.72, 1);
	sound(self, CHAN_VOICE, "sounds/machines/wunderfizz/vortex_sparks.wav", 0.24, 1);
	Fizz_UpdateSounds();

	self.fizz_bottle = spawn();
	setmodel(self.fizz_bottle, "models/props/perk_bottle.mdl");
	self.fizz_bottle.angles = self.angles + '0 90 0';
	self.fizz_bottle.skin = Perk_BottleSkin(Fizz_RandomPerk(self.fizz_perks));
	setorigin(self.fizz_bottle, Fizz_Offset(self, '-6 0 16'));
	self.fizz_spark = spawn();
	setmodel(self.fizz_spark, "models/sprites/lightning.spr");
	self.fizz_spark.effects = EF_FULLBRIGHT;
	setorigin(self.fizz_spark, self.fizz_bottle.origin);
};

void() Fizz_Reset =
{
	if (self.state == FIZZ_OFFER)
		sound(self, CHAN_WEAPON, "sounds/machines/wunderfizz/stop.wav", 0.45, 1);
	Fizz_RemoveDisplay();
	self.enemy = world;
	self.state = FIZZ_IDLE;
	self.effects = 0;
	Light_Lime(self);
	self.nextthink = time + 0.1;
};

void() Fizz_Think =
{
	self.nextthink = time + 0.1;
	switch (self.state) {
		case FIZZ_IDLE:
			Fizz_Locator();
			self.nextthink = time + 6;
			break;
		case FIZZ_SPINNING:
			float elapsed = 1 - clamp((self.ltime - time) / 3, 0, 1);
			vector position = Fizz_Offset(self, [-6 + 9 * elapsed, 0, 16]);
			setorigin(self.fizz_bottle, position);
			setorigin(self.fizz_spark, position);
			self.fizz_spark.frame = (self.fizz_spark.frame + 1) % 3;
			Fizz_Lightning(self.fizz_spark, Fizz_Offset(self, '1 0 29'), Fizz_Offset(self, '4 0 11'));
			self.fizz_bottle.angles_y = self.angles_y + 90 + 720 * elapsed;
			if (time < self.ltime) {
				Fizz_UpdateSounds();
				self.fizz_bottle.skin = Perk_BottleSkin(Fizz_RandomPerk(self.fizz_perks));
				return;
			}

			Fizz_StopLoops();
			sound(self, CHAN_VOICE, "sounds/machines/wunderfizz/vortex_sparks.wav", 0.24, 1);
			remove(self.fizz_spark);
			self.fizz_spark = world;
			fizz_ball.avelocity = '0 0 0';
			if (!self.fizz_result) {
				sound(self, CHAN_WEAPON, "sounds/machines/wunderfizz/leave.wav", 0.46, 1);
				setmodel(self.fizz_bottle, "models/props/teddy.mdl");
				self.fizz_bottle.skin = 0;
				self.fizz_bottle.scale = 0.65;
				self.fizz_bottle.angles = self.angles;
				setorigin(self.fizz_bottle, self.fizz_bottle.origin + '0 0 3');
				self.state = FIZZ_TEDDY;
				self.ltime = time + 2;
			} else {
				self.fizz_bottle.skin = Perk_BottleSkin(self.fizz_result);
				self.fizz_bottle.angles_y = self.angles_y + 90;
				self.state = FIZZ_OFFER;
				self.effects = 0;
				Light_Lime(self);
				self.ltime = time + 10;
			}
			break;
		case FIZZ_OFFER:
			if (!self.enemy || self.enemy.downed || self.enemy.health <= 0 || time >= self.ltime)
				Fizz_Reset();
			break;
		case FIZZ_TEDDY:
			if (time < self.ltime)
				return;
			if (self.enemy)
				Player_AddScore(self.enemy, self.fizz_price, false);
			entity destination = Fizz_RandomLocation(self);
			Fizz_Reset();
			if (!destination)
				break;
			self.frame = 3;
			self.effects = 0;
			Light_Red(self);
			self.nextthink = -1;
			fizz_active = world;
			fizz_ball.owner = destination;
			fizz_ball.ltime = time;
			SUB_CalcMoveEnt(fizz_ball, fizz_ball.origin + '0 0 384', 256, Fizz_AboveMachine);
			break;
	}
};

void(entity player) Wunderfizz_Disconnect =
{
	if (fizz_active && fizz_active.enemy == player)
		fizz_active.enemy = world;
};

void() Fizz_Touch =
{
	if (other.classname != "player" || other.downed || other.is_spectator || other.health <= 0 || other.isBuying ||
		other.weapon == W_DEATH || other.stance == PLAYER_STANCE_PRONE || !PlayerIsLooking(other, self))
		return;
	if (!cvar("sv_magic"))
		return;
	if (self != fizz_active) {
		Player_UseprintWithWait(other, self, self.useprint_index_4, 0);
		return;
	}
	if (self.state != FIZZ_IDLE && (self.state != FIZZ_OFFER || self.enemy != other))
		return;
	if (num_power_switches && !isPowerOn) {
		Player_UseprintWithWait(other, self, self.useprint_index_3, 0);
		return;
	}
	if (other.fire_delay > time || other.fire_delay2 > time || other.reload_delay > time ||
		other.reload_delay2 > time || other.switch_delay > time || other.knife_delay > time ||
		other.equipment_action.item_id)
		return;

	entity player = other;
	float can_buy = Player_GetNumPerks(player) < game_modifiers.gameplay.perksacola.perk_purchase_limit;
	if (self.state == FIZZ_OFFER) {
		if (!can_buy || (player.perks & self.fizz_result)) {
			Player_AddScore(player, self.fizz_price, false);
			Fizz_Reset();
			if (!can_buy)
				Player_UseprintWithWait(player, self, fizz_limit_prompt, 0);
			return;
		}
		if (self.fizz_bottle.name == "")
			self.fizz_bottle.name = Perk_OfferName(self.fizz_result);
		player.useprint_touch = self.fizz_bottle.name;
		Player_UseprintWithWait(player, self, self.useprint_index_2, 0);
		if (!Player_UseButtonPressed(player, self) || player.semi_actions & SEMIACTION_USE)
			return;
		player.semi_actions |= SEMIACTION_USE;
		self.sequence = Perk_BottleSkin(self.fizz_result) + 1;
		if (self.fizz_result == P_DOUBLE)
			player.has_doubletap_damage_buff = true;
		Perk_StartDrink(player, self, self.fizz_result);
		Fizz_Reset();
		return;
	}

	float available = Fizz_AvailablePerks(self, player);
	if (!can_buy) {
		Player_UseprintWithWait(player, self, fizz_limit_prompt, 0);
		return;
	}
	if (!available)
		return;

	float price = Gamemode_GetPerkMachinePrice(player, floor(self.cost * game_modifiers.gameplay.global.all_items_cost_multiplier));
	Player_UseprintWithWait(player, self, self.useprint_index_1, price);
	if (!Player_UseButtonPressed(player, self) || player.semi_actions & SEMIACTION_USE)
		return;
	player.semi_actions |= SEMIACTION_USE;
	if (player.points < price) {
		centerprint(player, STR_NOTENOUGHPOINTS);
		return;
	}

	Player_RemoveScore(player, price);
	self.fizz_price = price;
	self.enemy = player;
	self.fizz_uses++;
	self.fizz_result = Fizz_RandomPerk(available);
	if (self.fizz_uses >= self.fizz_move_after && Fizz_RandomLocation(self))
		self.fizz_result = 0;
	Fizz_StartSpin();
};

void() perk_wunderfizz =
{
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_QUICKREVIVE)
		self.fizz_perks |= P_REVIVE;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_JUGGERNOG)
		self.fizz_perks |= P_JUG;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_SPEEDCOLA)
		self.fizz_perks |= P_SPEED;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_DOUBLETAP)
		self.fizz_perks |= P_DOUBLE;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_PHDFLOPPER)
		self.fizz_perks |= P_FLOP;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_STAMINUP)
		self.fizz_perks |= P_STAMIN;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_DEADSHOT)
		self.fizz_perks |= P_DEAD;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_MULEKICK)
		self.fizz_perks |= P_MULE;
	if (self.spawnflags & SPAWNFLAG_PERKRANDOM_CHERRY)
		self.fizz_perks |= P_CHERRY;
	if (!self.fizz_perks)
		objerror("perk_wunderfizz: No perks selected");

	if (self.model == "")
		self.model = "models/machines/hl_scale/fizz/fizz.mdl";
	if (!self.cost)
		self.cost = 1500;
	if (!self.box1)
		self.box1 = '4 0 64';
	self.weapon2model = "models/machines/v_perk.mdl";
	self.weapon2_animduration = 31;
	self.oldmodel = "sounds/machines/perk_drink.wav";
	precache_sound(self.oldmodel);
	if (self.fizz_perks & P_CHERRY)
		precache_sound("sounds/machines/cherry.wav");
	precache_sound("sounds/machines/wunderfizz/locator.wav");
	precache_sound("sounds/machines/wunderfizz/start.wav");
	precache_sound("sounds/machines/wunderfizz/spin_loop.wav");
	precache_sound("sounds/machines/wunderfizz/vortex_loop.wav");
	precache_sound("sounds/machines/wunderfizz/vortex_sparks.wav");
	precache_sound("sounds/machines/wunderfizz/stop.wav");
	precache_sound("sounds/machines/wunderfizz/leave.wav");

	precache_model(self.model);
	precache_model(self.weapon2model);
	precache_model("models/machines/hl_scale/fizz/fizz_ball.mdl");
	precache_model("models/props/perk_bottle.mdl");
	precache_model("models/props/teddy.mdl");
	precache_model("models/sprites/lightning.spr");
	precache_model("models/misc/bolt.mdl");

	self.solid = SOLID_TRIGGER;
	self.touch = Fizz_Touch;
	setmodel(self, self.model);
	setsize(self, VEC_HULL2_MIN, VEC_HULL2_MAX);
	self.useprint_index_1 = Useprint_Register("Hold %b to buy Perk-a-Cola", '1 1 1');
	self.useprint_index_2 = Useprint_Register("Hold %b to drink %s", '1 1 1');
	self.useprint_index_3 = Useprint_Register("The Power must be Activated first", '1 1 1');
	self.useprint_index_4 = Useprint_Register("Wunderfizz Orb at another location", '1 1 1');
	fizz_limit_prompt = Useprint_Register(sprintf("You may carry only %d perks", game_modifiers.gameplay.perksacola.perk_purchase_limit), '1 1 1');
	self.frame = 3;
	Light_Red(self);
	if (!fizz_ball) {
		fizz_ball = spawn();
		fizz_ball.movetype = MOVETYPE_NOCLIP;
		self.think = Fizz_Start;
		self.nextthink = time + 0.1;
	}
};
