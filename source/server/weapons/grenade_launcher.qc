/*
	server/weapons/grenade_launcher.qc

	Core logic for grenade launchers.
	Modified from Unofficial Patch implementation.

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
void() GrenadeExplode;

//
// W_FireGrenade()
// Called by weapon_core for the Grenade firetype. Sets up the
// nade and prepares it for impact and force forward.
//
void(float side) W_FireGrenade = 
{
	entity nade = spawn();
	nade.owner = self;
	nade.movetype = MOVETYPE_BOUNCE;
	nade.solid = SOLID_BBOX;
	nade.classname = "projectile_grenade";

	makevectors (self.v_angle);

	nade.velocity = v_forward*3000;		
	nade.avelocity = '50 -50 50';

	nade.touch = GrenadeExplode;
	setsize(nade, '0 0 0', '0 0 0');
	nade.origin = self.origin + self.view_ofs;

	setorigin(nade, nade.origin);

#ifdef FTE

	FTE_RunParticleEffect(self, CSQC_PART_MUZZLEFLASH, '0 0 0', side, world);

#endif // FTE
}

float() Equipment_CanUse;
void() W_PutOut;

void() Underbarrel_Ready =
{
	self.equipment_action.state = EQUIPMENT_READY;
	self.weapon_anim_type = UNDERBARREL;
	self.weaponframe = self.weaponframe_end = self.weapon2frame = 59;
};

void() Underbarrel_Loaded =
{
	if (self.weapons[0].launcher_reserve > 0 && !self.weapons[0].launcher_loaded) {
		self.weapons[0].launcher_reserve--;
		self.weapons[0].launcher_loaded = 1;
	}
	Underbarrel_Ready();
};

void() Underbarrel_CheckReload =
{
	if (self.weapons[0].launcher_loaded || !self.weapons[0].launcher_reserve) {
		Underbarrel_Ready();
		return;
	}
	self.equipment_action.state = EQUIPMENT_PRIMING;
	Set_W_Frame(62, 84, 1.6, 0, UNDERBARREL, Underbarrel_Loaded, self.weaponmodel, true, S_RIGHT, false);
};

void() Underbarrel_Stowed =
{
	self.equipment_action.item_id = self.equipment_action.state = 0;
};

void() Underbarrel_SwitchWeapon =
{
	Underbarrel_Stowed();
	W_PutOut();
};

void() Underbarrel_Toggle =
{
	if (self.weapon != W_SKULL || !Equipment_CanUse() || self.isBuying)
		return;
	if (self.equipment_action.item_id == EQUIPMENT_UNDERBARREL) {
		if (self.equipment_action.state == EQUIPMENT_RELEASING)
			return;
		self.equipment_action.state = EQUIPMENT_RELEASING;
		Set_W_Frame(86, 88, 0.15, 0, UNDERBARREL, Underbarrel_Stowed, self.weaponmodel, true, S_RIGHT, false);
	} else {
		if (self.equipment_action.item_id || self.new_anim_stop || self.fire_delay > time || self.reload_delay > time || self.throw_delay > time || self.switch_delay > time)
			return;
		W_AimOut();
		W_SprintStop();
		self.ads_release = self.has_ads_toggle = false;
		self.equipment_attack_latched = self.button0;
		self.equipment_action.item_id = EQUIPMENT_UNDERBARREL;
		self.equipment_action.state = EQUIPMENT_DRAWING;
		Set_W_Frame(57, 59, 0.15, 0, UNDERBARREL, Underbarrel_CheckReload, self.weaponmodel, true, S_RIGHT, false);
	}
};

float() Underbarrel_Input =
{
	if (self.equipment_action.item_id != EQUIPMENT_UNDERBARREL)
		return false;
	if (!self.button7)
		self.semi_actions &= ~SEMIACTION_USE;
	if (!self.button3)
		self.semi_actions &= ~SEMIACTION_GRENADE;
	if (!self.button4)
		self.semi_actions &= ~SEMIACTION_WEAPONSWAP;
	if (self.button4 && !(self.semi_actions & SEMIACTION_WEAPONSWAP)) {
		self.semi_actions |= SEMIACTION_WEAPONSWAP;
		Underbarrel_Toggle();
		self.animend = Underbarrel_SwitchWeapon;
		return true;
	}
	if (self.button3 && !(self.semi_actions & SEMIACTION_GRENADE)) {
		self.semi_actions |= SEMIACTION_GRENADE;
		Underbarrel_Toggle();
		return true;
	}
	if (self.equipment_action.state != EQUIPMENT_READY)
		return true;
	if (!self.weapons[0].launcher_loaded) {
		Underbarrel_CheckReload();
		return true;
	}
	if (self.button0 && !(self.equipment_attack_latched & 1)) {
		self.equipment_attack_latched |= 1;
		self.weapons[0].launcher_loaded = 0;
		self.equipment_action.state = EQUIPMENT_PRIMING;
		W_FireGrenade(S_RIGHT);
		Sound_PlaySound(self, "sounds/weapons/m16/grenade_launch.wav", SOUND_TYPE_WEAPON_FIRE, SOUND_PRIORITY_PLAYALWAYS);
		self.punchangle_x -= 4;
		nzp_rumble(self, 6500, 5500, 120);
		Set_W_Frame(60, 61, 0.1, 0, UNDERBARREL, Underbarrel_CheckReload, self.weaponmodel, true, S_RIGHT, false);
	}
	return true;
};
