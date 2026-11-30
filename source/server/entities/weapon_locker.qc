/*
	server/entities/weapon_locker.qc

	Weapon locker trigger and inventory transfers.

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

#define MAX_LOCKERS 8
#define LOCKER_VALUE_LIMIT 1000000

.string locker_key;
.float locker_index;

var struct locker_struct
{
	float state;
	float weapon_id;
	float magazine;
	float magazine_left;
	float reserve;
	float tier;
};

string locker_keys[MAX_LOCKERS];
float locker_count;
locker_struct locker_contents[MAX_CLIENT_SLOTS * MAX_LOCKERS];
float locker_store_prompt;
float locker_get_prompt;
float locker_deny_prompt;

// Client edicts occupy slots 1 through MAX_CLIENT_SLOTS.
locker_struct *(entity player, float index) Locker_Record =
{
	return &locker_contents[(etof(player) - 1) * MAX_LOCKERS + index];
};

//
// Locker_ResetClient()
// Clears the locker session state when a client connects.
//
void() Locker_ResetClient =
{
	locker_struct empty = {};
	for (float i = 0; i < locker_count; i++)
		*Locker_Record(self, i) = empty;
};

//
// Locker_CanStore(weapon_id)
// Checks whether a weapon can be kept in the locker.
//
float(float weapon_id) Locker_CanStore =
{
	return weapon_id > W_NOWEP && weapon_id <= W_LAWTON && weapon_id != W_DEATH && weapon_id != W_BOWIE &&
		Equipment_WeaponSlot(weapon_id) < 0 && !WepDef_IsRayGun(weapon_id) && !WepDef_OnlyOneAllowed(weapon_id) &&
		GetWeaponModel(weapon_id, 0) != "";
};

//
// Locker_ReceiveWeapon()
// Accepts the initial locker contents requested from the client.
//
void() Locker_ReceiveWeapon =
{
	if (self.classname != "player" || argv(7) != "")
		return;

	for (float i = 1; i <= 6; i++) {
		if (strlen(argv(i)) > 7 || !Bank_ValidCharacters(argv(i), "0123456789") || stof(argv(i)) > LOCKER_VALUE_LIMIT)
			return;
	}

	float index = stof(argv(1));
	if (index >= locker_count)
		return;
	locker_struct *record = Locker_Record(self, index);
	if (record->state != -1)
		return;

	float weapon_id = stof(argv(2));
	if (weapon_id && !Locker_CanStore(weapon_id))
		weapon_id = W_NOWEP;
	record->weapon_id = weapon_id;
	record->magazine = weapon_id ? stof(argv(3)) : 0;
	record->magazine_left = (IsDualWeapon(weapon_id) || weapon_id == W_SKULL) ? stof(argv(4)) : 0;
	record->reserve = weapon_id ? stof(argv(5)) : 0;
	record->tier = weapon_id ? stof(argv(6)) - 1 : -1;
	record->state = 1;
};

//
// Locker_SendWeapon(player, index)
// Requests a save or sends the new locker contents after a transfer.
//
void(entity player, float index) Locker_SendWeapon =
{
	locker_struct *record = Locker_Record(player, index);
	msg_entity = player;
	WriteByte(MSG_ONE, SVC_LOCKERWEAPON);
	WriteByte(MSG_ONE, index);
	WriteLong(MSG_ONE, record->state == -1 ? -1 : record->weapon_id);
	WriteLong(MSG_ONE, record->magazine);
	WriteLong(MSG_ONE, record->magazine_left);
	WriteLong(MSG_ONE, record->reserve);
	WriteLong(MSG_ONE, record->tier + 1);
	WriteString(MSG_ONE, locker_keys[index]);
};

//
// Locker_StoreWeapon(player, index)
// Copies the held weapon and its ammo into the locker.
//
void(entity player, float index) Locker_StoreWeapon =
{
	locker_struct *record = Locker_Record(player, index);
	record->weapon_id = player.weapons[0].weapon_id;
	record->magazine = player.weapons[0].weapon_magazine;
	record->magazine_left = Weapon_SaveSecondaryAmmo(player);
	record->reserve = player.weapons[0].weapon_reserve;
	record->tier = player.weapons[0].weapon_tier;
};

//
// Locker_Touch()
// Handles storing, retrieving and swapping weapons.
//
void() Locker_Touch =
{
	if (other.classname != "player" || !(other.flags & FL_CLIENT) || other.health <= 0 || other.downed ||
		other.weapon == W_DEATH || other.is_spectator || other.isBuying || other.equipment_action.item_id ||
		other.weapon_burst_count || other.zoom || other.new_anim_stop || other.new_anim2_stop || in_endgame_sequence ||
		(other.map_control_flags & PLAYER_CONTROL_FROZEN) || !PlayerIsLooking(other, self))
		return;

	float index = self.locker_index;
	locker_struct *record = Locker_Record(other, index);
	if (!record->state) {
		record->state = -1;
		Locker_SendWeapon(other, index);
	}
	if (record->state < 1)
		return;

	float weapon_id = record->weapon_id;
	float held_weapon = other.weapons[0].weapon_id;
	float carried = 0;
	for (float i = 0; i < MAX_PLAYER_WEAPONS; i++) {
		if (other.weapons[i].weapon_id)
			carried++;
	}
	float capacity = (other.perks & P_MULE) ? MULEKICK_WEAPON_SLOT : MULEKICK_WEAPON_SLOT - 1;
	float swap = weapon_id && (carried >= capacity || weapon_id == held_weapon);
	float stored_base = EqualNonPapWeapon(weapon_id);
	if (((!weapon_id || swap) && !Locker_CanStore(held_weapon)) || (weapon_id &&
		EqualNonPapWeapon(held_weapon) != stored_base && Weapon_PlayerHasWeapon(other, stored_base, true))) {
		Player_UseprintWithWait(other, self, locker_deny_prompt, 0);
		return;
	}

	Player_UseprintWithWait(other, self, weapon_id ? locker_get_prompt : locker_store_prompt, 0);
	if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE))
		return;
	other.semi_actions |= SEMIACTION_USE;

	entity trigger = self;
	self = other;
	if (!weapon_id) {
		Locker_StoreWeapon(self, index);
		Weapon_RemoveWeapon(0);
		Weapon_SetActiveInSlot(0, false);
		if (!self.weapon)
			self.weaponmodel = "";
	} else {
		float magazine = record->magazine;
		float magazine_left = record->magazine_left;
		float reserve = record->reserve;
		float tier = record->tier;
		if (swap) {
			Locker_StoreWeapon(self, index);
			Weapon_AssignWeapon(0, weapon_id, magazine, reserve, tier);
		} else {
			record->weapon_id = W_NOWEP;
			record->magazine = record->magazine_left = record->reserve = 0;
			record->tier = -1;
			Weapon_GiveWeapon(weapon_id, magazine, reserve, tier);
		}
		self.weapons[0].weapon_magazine = magazine;
		Weapon_RestoreSecondaryAmmo(magazine_left);
		self.weapons[0].weapon_reserve = reserve;
	}
	Locker_SendWeapon(self, index);
	self = trigger;
};

//
// Locker_PrecacheWeapons()
// Loads the weapons that can be retrieved from a shared locker.
//
void() Locker_PrecacheWeapons =
{
	for (float weapon_id = W_COLT; weapon_id <= W_LAWTON; weapon_id++) {
		if (!Locker_CanStore(weapon_id))
			continue;

		precache_model(GetWeaponModel(weapon_id, 0));
		precache_model(GetWeaponModel(weapon_id, 1));
		string left_model = GetWeapon2Model(weapon_id, false);
		if (left_model != "")
			precache_model(left_model);
		precache_extra(weapon_id);
	}
};

//
// trigger_weapon_locker()
// Registers the locker key and sets up its brush.
//
void() trigger_weapon_locker =
{
	string key = strzone(strtolower(self.locker_key));
	if (strlen(key) > 32 || !Bank_ValidCharacters(key, "abcdefghijklmnopqrstuvwxyz0123456789_-")) {
		dprint("Weapon locker requires a valid locker_key\n");
		strunzone(key);
		remove(self);
		return;
	}

	float index;
	for (index = 0; index < locker_count; index++) {
		if (locker_keys[index] == key)
			break;
	}
	if (index == locker_count) {
		if (locker_count == MAX_LOCKERS) {
			dprint("Too many locker keys on this map\n");
			strunzone(key);
			remove(self);
			return;
		}
		if (locker_count == 0) {
			Locker_PrecacheWeapons();
			locker_store_prompt = Useprint_Register("Hold %b to Store Current Weapon", '1 1 1');
			locker_get_prompt = Useprint_Register("Hold %b to Get Stored Weapon", '1 1 1');
			locker_deny_prompt = Useprint_Register("Cannot store Weapon in Locker", '1 1 1');
		}
		locker_keys[index] = key;
		locker_count++;
	} else {
		strunzone(key);
	}

	self.locker_index = index;
	InitTrigger();
	self.touch = Locker_Touch;
};
