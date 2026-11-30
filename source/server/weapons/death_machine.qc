/*
	server/weapons/death_machine.qc

	Death Machine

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

void(float shotcount, float sprd, float damage, float side) FireTrace;

//
// DeathMachine_Precache()
// Load the temporary weapon for maps that enable the pickup.
//
void() DeathMachine_Precache =
{
	precache_model(GetWeaponModel(W_DEATH, false));
	precache_model(GetWeapon2Model(W_DEATH, false));
	precache_sound("sounds/weapons/death/firstpull.wav");
	precache_sound("sounds/weapons/death/idle.wav");
	precache_sound("sounds/weapons/death/revup.wav");
	precache_sound("sounds/weapons/death/revup_fire.wav");
	precache_sound("sounds/weapons/death/revved.wav");
	precache_sound("sounds/weapons/death/shoot.wav");
};

//
// DeathMachine_SetSpin(speed)
// Send changes in barrel speed to the holder.
//
void(float speed) DeathMachine_SetSpin =
{
	if (speed == self.death_machine_spin)
		return;
	self.death_machine_spin = speed;
	msg_entity = self;
	WriteByte(MSG_ONE, SVC_UPDATESTAT);
	WriteByte(MSG_ONE, STAT_VIEWMODEL2_SPIN);
	WriteLong(MSG_ONE, speed < 0 ? 0 : 1 + rint(speed * 1080));
};

//
// DeathMachine_MotorSound(sample, duration)
// Keep the motor running between shots.
//
void(string sample, float duration) DeathMachine_MotorSound =
{
	if (self.death_machine_sound == sample && self.death_machine_sound_end > time)
		return;
	self.death_machine_sound = sample;
	self.death_machine_sound_end = time + duration;
	sound(self, CHAN_WEAPON_MOTOR, sample, 1, 1, 100, SOUNDFLAG_FOLLOW);
};

//
// DeathMachine_Stop()
// Release the temporary weapon before returning control to the inventory.
//
void() DeathMachine_Stop =
{
	if (!self.death_machine_finished)
		return;
	self.death_machine_finished = 0;
	DeathMachine_SetSpin(-1);
	self.death_machine_spin = 0;
	self.death_machine_sound = "";
	self.death_machine_sound_end = 0;
	Sound_StopSound(MSG_ALL, self, CHAN_WEAPON);
	Sound_StopSound(MSG_ALL, self, CHAN_WEAPON_MOTOR);
	self.ads_release = self.has_ads_toggle = false;
	if (self.weapon == W_DEATH) {
		self.weapon = self.weapons[0].weapon_id;
		self.Weapon_Name = GetWeaponName(self.weapon, self.weapons[0].weapon_tier);
		self.weaponframe = self.weaponframe_end = self.weapon2frame = self.weapon2frame_end = 0;
		self.animend = self.animend2 = SUB_Null;
		self.weapon2model = "";
	}
};

//
// DeathMachine_PullCord()
// Start the pull sound during the draw animation.
//
void() DeathMachine_PullCord =
{
	sound(self, CHAN_WEAPON, "sounds/weapons/death/firstpull.wav", 1, 1, 100, SOUNDFLAG_FOLLOW);
};

//
// DeathMachine_Equip()
// Draw the weapon or refresh a running pickup.
//
void() DeathMachine_Equip =
{
	if (self.death_machine_finished < time + game_modifiers.gameplay.powerups.powerup_death_machine.duration)
		self.death_machine_finished = time + game_modifiers.gameplay.powerups.powerup_death_machine.duration;
	if (self.weapon == W_DEATH)
		return;
	W_SprintStop();
	W_AimOut();
	if (self.stance == PLAYER_STANCE_PRONE)
		Player_SetStance(self, PLAYER_STANCE_CROUCH, false);
	self.weapon = W_DEATH;
	self.weapon_tier = self.weaponskin = self.weapon2skin = 0;
	self.viewmodel_effects = self.viewmodel2_effects = 0;
	self.Weapon_Name = GetWeaponName(W_DEATH, 0);
	self.ads_release = self.has_ads_toggle = self.sprintflag = false;
	self.weapon_burst_count = self.weapon_autoreload_pending = self.weapon2_autoreload_pending = 0;
	self.anim_weapon_time = self.anim_weapon2_time = time;
	self.animend2 = SUB_Null;
	self.weapon2model = GetWeapon2Model(W_DEATH, false);
	Set_W_Frame(1, 35, 1.55, 13, 0, DeathMachine_PullCord, GetWeaponModel(W_DEATH, false), false, S_BOTH, false);
	self.fire_delay = time + 1.55;
	self.Flash_Offset = '20500 -19500 113000';
	self.Flash_Size = GetWeaponFlash_Size(W_MG);
	W_ShowCrosshair(self);
};

//
// DeathMachine_Update()
// Spin the barrel and fire while the pickup is active.
//
void() DeathMachine_Update =
{
	if (self.weapon != W_DEATH || self.death_machine_finished <= time || self.health <= 0 || self.downed ||
		in_endgame_sequence) {
		float restore = self.weapon == W_DEATH && self.health > 0 && !self.downed && !in_endgame_sequence;
		DeathMachine_Stop();
		if (restore)
			Weapon_SetActiveInSlot(0, false);
		return;
	}
	if (self.weaponframe >= 1 && self.weaponframe <= 35)
		return;

	float fire = self.button0 && !(self.map_control_flags & PLAYER_CONTROL_FROZEN);
	float spin = (fire || self.button8 || self.ads_release) && !(self.map_control_flags & PLAYER_CONTROL_FROZEN);
	if (!spin)
		DeathMachine_MotorSound("sounds/weapons/death/idle.wav", 1.13);
	else if (!self.death_machine_spin || self.death_machine_sound == "sounds/weapons/death/idle.wav") {
		if (fire)
			DeathMachine_MotorSound("sounds/weapons/death/revup_fire.wav", 0.868);
		else
			DeathMachine_MotorSound("sounds/weapons/death/revup.wav", 1.089);
	} else if (self.death_machine_spin == 1 && time >= self.death_machine_sound_end)
		DeathMachine_MotorSound("sounds/weapons/death/revved.wav", 1.257);

	if (spin)
		DeathMachine_SetSpin(clamp(self.death_machine_spin + frametime * 4, 0, 1));
	else
		DeathMachine_SetSpin(clamp(self.death_machine_spin - frametime * 2, 0, 1));

	if (self.death_machine_spin == 1 && fire) {
		if (self.fire_delay <= time) {
			self.fire_delay = clamp(self.fire_delay + 0.05, time, time + 0.05);
			float spread = WepDef_WeaponSpread(W_DEATH, self.stance);
			if (self.perks & P_DEAD)
				spread *= game_modifiers.gameplay.perksacola.perk_deadshot_weapon_spread_reduction_multiplier;
			sound(self, CHAN_WEAPON, "sounds/weapons/death/shoot.wav", 1, 1, 100, SOUNDFLAG_FOLLOW);
			FireTrace(1, spread, getWeaponDamage(W_DEATH, 0), S_RIGHT);
			nzp_rumble(self, 1400, 2000, 200);
			self.effects |= EF_MUZZLEFLASH;
			if (self.stance == PLAYER_STANCE_STAND)
				PAnim_Fire();
			else
				PAnim_CrouchFire();
			if (self.weaponframe < 38 || self.weaponframe >= 40)
				Set_W_Frame(38, 40, 0.1, 0, FIRE, SUB_Null, self.weaponmodel, false, S_BOTH, false);
		}
	} else {
		self.fire_delay = time;
	}
};
