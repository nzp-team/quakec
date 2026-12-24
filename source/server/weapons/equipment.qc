/*
	server/weapons/equipment.qc

	Core logic for player equipment.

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
float(float weapon_id) Equipment_WeaponSlot =
{
	switch (weapon_id) {
		case W_GRENADE:
		case W_STICKY: return EQUIPMENT_SLOT_FRAG;
		case W_BETTY: return EQUIPMENT_SLOT_BETTY;
		case W_MONKEY: return EQUIPMENT_SLOT_MONKEY;
	}
	return -1;
};

float(entity player, float weapon_id) Equipment_CanReceive =
{
	if (!game_modifiers.gameplay.player.can_use_equipment)
		return false;
	if (weapon_id == W_STICKY)
		return player.equipment[EQUIPMENT_SLOT_FRAG].item_id != EQUIPMENT_STICKY;
	return player.equipment[Equipment_WeaponSlot(weapon_id)].count < 0;
};

float(float slot) Equipment_MaxAmmo =
{
	switch (slot) {
		case EQUIPMENT_SLOT_FRAG: return 4;
		case EQUIPMENT_SLOT_BETTY: return 2;
		case EQUIPMENT_SLOT_MONKEY: return 3;
	}
	return 0;
};

void(float item, string name) Equipment_SendName =
{
	WriteByte(MSG_INIT, SVC_EQUIPMENTNAME);
	WriteByte(MSG_INIT, item - 1);
	WriteString(MSG_INIT, name);
};

void() Equipment_SendNames =
{
	Equipment_SendName(EQUIPMENT_FRAG, GetWeaponName(W_GRENADE, 0));
	Equipment_SendName(EQUIPMENT_BETTY, GetWeaponName(W_BETTY, 0));
	Equipment_SendName(EQUIPMENT_MONKEY, GetWeaponName(W_MONKEY, 0));
	Equipment_SendName(EQUIPMENT_STICKY, GetWeaponName(W_STICKY, 0));
	Equipment_SendName(EQUIPMENT_UNDERBARREL, "Grenade Launcher");
};

float() Equipment_CanUse =
{
	return self.weapon != W_DEATH && self.health > 0 && !self.downed && !self.is_spectator &&
		!(self.map_control_flags & PLAYER_CONTROL_FROZEN) &&
		game_modifiers.gameplay.player.can_use_equipment;
};

void() Equipment_UpdateHUD =
{
	float slots = EQUIPMENT_SLOT_UNDERBARREL;
	self.equipment[EQUIPMENT_SLOT_UNDERBARREL].item_id = EQUIPMENT_UNDERBARREL;
	if (self.weapon == W_SKULL && game_modifiers.gameplay.player.can_use_equipment) {
		slots++;
		self.equipment[EQUIPMENT_SLOT_UNDERBARREL].count = self.weapons[0].launcher_loaded + self.weapons[0].launcher_reserve;
	} else {
		self.equipment[EQUIPMENT_SLOT_UNDERBARREL].count = -1;
		if (self.equipment_selected == EQUIPMENT_SLOT_UNDERBARREL)
			self.equipment_selected = EQUIPMENT_SLOT_FRAG;
	}
	// Pack a bot's inventory only while a spectator needs it.
	if (self.bot_slot && self.watched_until <= time)
		return;
	self.equipment_state = (self.equipment_state & EQUIPMENT_UNDERBARREL_HINT) | EQUIPMENT_SUPPORTED | (self.equipment_selected * 256) | (slots * 65536);
	if (self.equipment_action.item_id == EQUIPMENT_UNDERBARREL)
		self.equipment_state |= EQUIPMENT_UNDERBARREL_ACTIVE;
	if (Equipment_CanUse() && !self.isBuying && self.grenade_delay <= time &&
		(!self.equipment_action.item_id || self.equipment_action.state == EQUIPMENT_READY))
		self.equipment_state |= EQUIPMENT_ALLOWED;

	for (float i = 0; i < MAX_PLAYER_EQUIPMENT; i++)
		self.equipment_hud[i] = self.equipment[i].item_id | ((clamp(self.equipment[i].count, -1, 254) + 1) * 256);

	self.primary_grenades = self.equipment[EQUIPMENT_SLOT_FRAG].count;
	self.secondary_grenades = self.equipment[EQUIPMENT_SLOT_BETTY].count;
	self.grenades = 0;
	float mask = 1;
	for (float i = 0; i < MAX_PLAYER_EQUIPMENT; i++) {
		if (self.equipment[i].count >= 0)
			self.grenades |= mask;
		mask *= 2;
	}
};

void() Equipment_Reset =
{
	self.equipment[EQUIPMENT_SLOT_FRAG].item_id = EQUIPMENT_FRAG;
	self.equipment[EQUIPMENT_SLOT_FRAG].count = rounds ? 2 : 0;
	self.equipment[EQUIPMENT_SLOT_BETTY].item_id = EQUIPMENT_BETTY;
	self.equipment[EQUIPMENT_SLOT_BETTY].count = -1;
	self.equipment[EQUIPMENT_SLOT_MONKEY].item_id = EQUIPMENT_MONKEY;
	self.equipment[EQUIPMENT_SLOT_MONKEY].count = -1;
	self.equipment_selected = EQUIPMENT_SLOT_FRAG;
	self.equipment_action.item_id = self.equipment_action.state = self.equipment_action.input = 0;
	self.tossback_grenade = world;
	self.grenade_returning = false;
	self.grenade_delay = self.throw_delay = 0;
	self.equipment_attack_latched = 0;
	Equipment_UpdateHUD();
};

void(float delay) Equipment_Finish =
{
	self.equipment_action.item_id = self.equipment_action.state = self.equipment_action.input = 0;
	self.animend = SUB_Null;
	self.callfuncat = 0;
	self.isBuying = false;
	self.new_anim_stop = false;
	if (delay >= 0)
		self.reload_delay2 = self.fire_delay2 = self.throw_delay = self.reload_delay = self.fire_delay = time + delay;
	if (self.health > 0 && !self.downed && !self.is_spectator)
		Set_W_Frame(GetFrame(self.weapon, TAKE_OUT_START), GetFrame(self.weapon, TAKE_OUT_END),
			0, 0, 0, ReturnWeaponModel, GetWeaponModel(self.weapon, 0), false, S_BOTH, false);
};

void(entity player, float new_round) Equipment_Refill =
{
	for (float i = 0; i < MAX_PLAYER_EQUIPMENT; i++) {
		if (i == EQUIPMENT_SLOT_UNDERBARREL || player.equipment[i].count < 0)
			continue;
		if (new_round && player.equipment[i].item_id == EQUIPMENT_MONKEY)
			continue;
		float amount = Equipment_MaxAmmo(i);
		player.equipment[i].count = new_round ? clamp(player.equipment[i].count + 2, 0, amount) : amount;
	}
};

void(float selection) Equipment_Select =
{
	if (selection < 0 || selection >= MAX_PLAYER_EQUIPMENT || selection != floor(selection))
		return;
	if (!Equipment_CanUse() || self.isBuying || self.grenade_delay > time ||
		(self.equipment_action.item_id && self.equipment_action.state != EQUIPMENT_READY))
		return;
	if (!self.equipment[selection].item_id || self.equipment[selection].count < 0 ||
		(!self.equipment[selection].count && self.equipment_action.item_id != EQUIPMENT_UNDERBARREL))
		return;
	if (selection != self.equipment_selected && self.equipment_action.item_id == EQUIPMENT_BETTY)
		Betty_Stow();
	if (selection != EQUIPMENT_SLOT_UNDERBARREL && self.equipment_action.item_id == EQUIPMENT_UNDERBARREL)
		Underbarrel_Toggle();
	self.equipment_selected = selection;
	Equipment_UpdateHUD();
};

void() Equipment_UseSelected =
{
	switch (self.equipment[self.equipment_selected].item_id) {
		case EQUIPMENT_FRAG:
		case EQUIPMENT_STICKY:
			W_Grenade();
			break;
		case EQUIPMENT_BETTY:
			Betty_Toggle();
			break;
		case EQUIPMENT_UNDERBARREL:
			Underbarrel_Toggle();
			break;
		case EQUIPMENT_MONKEY:
			Monkey_Begin(true);
			break;
	}
};

float() Equipment_HoldFrame =
{
	if (self.equipment_action.item_id == EQUIPMENT_BETTY || self.equipment_action.item_id == EQUIPMENT_UNDERBARREL)
		return self.equipment_action.state == EQUIPMENT_READY;
	if (self.equipment_action.item_id == EQUIPMENT_MONKEY)
		return Monkey_HoldFrame();
	return false;
};

void() Equipment_Frame =
{
	switch (self.equipment_action.item_id) {
		case EQUIPMENT_STICKY:
			Sticky_Frame();
			break;
		case EQUIPMENT_BETTY:
			Betty_Frame();
			break;
		case EQUIPMENT_MONKEY:
			Monkey_Frame();
			break;
	}
};

void() Equipment_Update =
{
	if (self.equipment_action.item_id == EQUIPMENT_UNDERBARREL && (self.weapon != W_SKULL || !Equipment_CanUse() || self.weapon_anim_type != UNDERBARREL || self.isBuying)) {
		self.equipment_action.item_id = self.equipment_action.state = 0;
		if (self.weapon_anim_type == UNDERBARREL) {
			self.animend = SUB_Null;
			self.new_anim_stop = self.new_anim2_stop = false;
			self.weaponframe = self.weaponframe_end = GetFrame(self.weapon, BASE_FRAME);
			self.weapon_anim_type = 0;
		}
	}
	if (self.equipment_action.item_id == EQUIPMENT_STICKY) {
		if (self.weapon_anim_type != GRENADE)
			self.equipment_action.item_id = self.equipment_action.state = self.equipment_action.input = 0;
		else if (!Equipment_CanUse())
			Equipment_Finish(0);
	}
	if (self.equipment_action.item_id == EQUIPMENT_MONKEY &&
		(!Equipment_CanUse() || self.weapon_anim_type != GRENADE))
		Monkey_Cancel();
	if (!self.button_tactical) {
		self.semi_actions &= ~SEMIACTION_TACTICAL;
	} else if (!(self.semi_actions & SEMIACTION_TACTICAL)) {
		self.semi_actions |= SEMIACTION_TACTICAL;
		Monkey_Begin();
	}
	if (!self.button0) self.equipment_attack_latched &= ~1;
	if (!self.button8) self.equipment_attack_latched &= ~2;
	if (self.equipment_action.item_id == EQUIPMENT_BETTY) {
		if (self.health <= 0 || self.downed || self.is_spectator) {
			Betty_Clear();
			self.weaponmodel = "";
		} else if (!Equipment_CanUse()) {
			if (self.map_control_flags & PLAYER_CONTROL_FROZEN)
				Betty_Ready();
			else
				Betty_Stow();
		} else if (self.isBuying) {
			Betty_Clear();
		}
	}
	Equipment_UpdateHUD();
	if (!Equipment_CanUse())
		return;
	entity grenade = Grenade_TossbackTarget();
	if (grenade != world)
		Player_UseprintWithWait(self, grenade, useprint_grenade_tossback, 0);
};
