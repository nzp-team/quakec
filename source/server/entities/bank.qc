/*
	server/entities/bank.qc

	Bank deposit and withdrawal triggers.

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

#define MAX_BANKS 8
#define BANK_BALANCE_LIMIT 1000000

.string bank_key;
.string ping_sound;
.string deposit_sound;
.string withdraw_sound;
.float deposit_amount;
.float withdraw_amount;
.float withdraw_fee;
.float max_balance;
.float bank_index;

string bank_keys[MAX_BANKS];
float bank_count;
float bank_balances[MAX_CLIENT_SLOTS * MAX_BANKS];

//
// Bank_ResetClient()
// Clears the bank session state when a client connects.
//
void() Bank_ResetClient =
{
	float first_bank = (etof(self) - 1) * MAX_BANKS;
	for (float i = 0; i < bank_count; i++)
		bank_balances[first_bank + i] = 0;
};

//
// Bank_ValidCharacters(value, alphabet)
// Checks that a nonempty string contains only allowed characters.
//
float(string value, string alphabet) Bank_ValidCharacters =
{
	for (float i = 0; i < strlen(value); i++) {
		if (strstrofs(alphabet, substring(value, i, 1), 0) < 0)
			return false;
	}
	return value != "";
};

//
// Bank_ReceiveBalance()
// Accepts the initial balance for a bank requested from this client.
//
void() Bank_ReceiveBalance =
{
	if (self.classname != "player" || argv(3) != "")
		return;

	string index_text = argv(1);
	string balance_text = argv(2);
	if (strlen(index_text) > 1 || strlen(balance_text) > 7 || !Bank_ValidCharacters(index_text, "0123456789") ||
		!Bank_ValidCharacters(balance_text, "0123456789"))
		return;

	float first_bank = (etof(self) - 1) * MAX_BANKS;
	float index = stof(index_text);
	float balance = stof(balance_text);
	if (index >= bank_count || balance > BANK_BALANCE_LIMIT || bank_balances[first_bank + index] != -1)
		return;

	bank_balances[first_bank + index] = balance + 1;
};

//
// Bank_SendBalance(player, index, balance)
// Sends a new balance to the client. A balance of -1 requests the saved value.
//
void(entity player, float index, float balance) Bank_SendBalance =
{
	msg_entity = player;
	WriteByte(MSG_ONE, SVC_BANKBALANCE);
	WriteByte(MSG_ONE, index);
	WriteLong(MSG_ONE, balance);
	WriteString(MSG_ONE, bank_keys[index]);
};

//
// Bank_SetBalance()
// Sets the requested bank balance and sends it to the client to save.
//
float() Bank_SetBalance =
{
	string amount = argv(1);
	if (self.classname != "player" || argv(3) != "" || strlen(amount) > 7 || !Bank_ValidCharacters(amount, "0123456789"))
		return false;

	float balance = stof(amount);
	if (balance > BANK_BALANCE_LIMIT)
		return false;

	string key = strtolower(argv(2));
	float index = 0;
	if (key != "") {
		for (index = 0; index < bank_count; index++) {
			if (bank_keys[index] == key)
				break;
		}
	} else if (bank_count > 1) {
		sprint(self, PRINT_HIGH, "Specify a bank key on maps with multiple banks.\n");
		return false;
	}
	if (index >= bank_count) {
		sprint(self, PRINT_HIGH, "Bank key not found on this map.\n");
		return false;
	}

	float first_bank = (etof(self) - 1) * MAX_BANKS;
	if (bank_balances[first_bank + index] == 0)
		Bank_SendBalance(self, index, -1);
	bank_balances[first_bank + index] = balance + 1;
	Bank_SendBalance(self, index, balance);
	sprint(self, PRINT_HIGH, sprintf("Bank %s balance set to %.0f.\n", bank_keys[index], balance));
	return true;
};

//
// Bank_Touch()
// Shows the use prompt and applies a deposit or withdrawal.
//
void() Bank_Touch =
{
	if (other.classname != "player" || !(other.flags & FL_CLIENT) || other.health <= 0 || other.downed ||
		other.is_spectator || other.isBuying || in_endgame_sequence ||
		(other.map_control_flags & PLAYER_CONTROL_FROZEN) || !PlayerIsLooking(other, self))
		return;

	float first_bank = (etof(other) - 1) * MAX_BANKS;
	float index = self.bank_index;
	if (bank_balances[first_bank + index] == 0) {
		bank_balances[first_bank + index] = -1;
		Bank_SendBalance(other, index, -1);
	}
	if (bank_balances[first_bank + index] < 1)
		return;

	float deposit = self.classname == "trigger_bank_deposit";
	float balance = bank_balances[first_bank + index] - 1;
	if (deposit ? balance + self.deposit_amount > self.max_balance : balance < self.withdraw_amount)
		return;

	Player_UseprintWithWait(other, self, self.useprint_index_1, deposit ? 0 : self.withdraw_fee);
	if (!Player_UseButtonPressed(other, self) || (other.semi_actions & SEMIACTION_USE))
		return;
	other.semi_actions |= SEMIACTION_USE;

	if (deposit) {
		if (other.points < self.deposit_amount) {
			Sound_PlaySound(other, "sounds/misc/denybuy.wav", SOUND_TYPE_ENV_CHING, SOUND_PRIORITY_PLAYALWAYS);
			return;
		}
		Player_RemoveScore(other, self.deposit_amount);
		balance += self.deposit_amount;
	} else {
		other.points += self.withdraw_amount - self.withdraw_fee;
		balance -= self.withdraw_amount;
	}

	bank_balances[first_bank + index] = balance + 1;
	Bank_SendBalance(other, index, balance);
	PLAYSOUND(other, CHAN_ITEM, self.ping_sound, 0.55, 1, 0);
	PLAYSOUND(other, CHAN_BODY, deposit ? self.deposit_sound : self.withdraw_sound, 0.55, 1, 0);
};

//
// Bank_Init()
// Registers the bank key and sets up the trigger brush.
//
float() Bank_Init =
{
	string key = strzone(strtolower(self.bank_key));

	if (strlen(key) > 32 || !Bank_ValidCharacters(key, "abcdefghijklmnopqrstuvwxyz0123456789_-")) {
		dprint("Bank trigger requires a valid bank_key\n");
		strunzone(key);
		remove(self);
		return false;
	}

	float index;
	for (index = 0; index < bank_count; index++) {
		if (bank_keys[index] == key)
			break;
	}
	if (index == bank_count) {
		if (bank_count == MAX_BANKS) {
			dprint("Too many bank keys on this map\n");
			strunzone(key);
			remove(self);
			return false;
		}
		bank_keys[index] = key;
		bank_count++;
	} else {
		strunzone(key);
	}

	self.bank_index = index;
	if (!self.ping_sound)
		self.ping_sound = "sounds/misc/bank/ping.wav";
	precache_sound(self.ping_sound);
	InitTrigger();
	self.touch = Bank_Touch;
	return true;
};

//
// trigger_bank_deposit()
// Spawns a bank deposit trigger.
//
void() trigger_bank_deposit =
{
	if (!Bank_Init())
		return;

	if (!self.deposit_sound)
		self.deposit_sound = "sounds/misc/bank/deposit.wav";

	self.classname = "trigger_bank_deposit";
	self.deposit_amount = clamp(floor(self.deposit_amount ? self.deposit_amount : 1000), 1, BANK_BALANCE_LIMIT);
	self.max_balance = clamp(floor(self.max_balance ? self.max_balance : 250000), 1, BANK_BALANCE_LIMIT);

	precache_sound(self.deposit_sound);

	self.useprint_index_1 = Useprint_Register(sprintf("Hold %%b to deposit %.0f", self.deposit_amount), self.useprint_color_1);
};

//
// trigger_bank_withdraw()
// Spawns a bank withdrawal trigger.
//
void() trigger_bank_withdraw =
{
	if (!Bank_Init())
		return;

	if (!self.withdraw_sound)
		self.withdraw_sound = "sounds/misc/bank/withdraw.wav";

	self.classname = "trigger_bank_withdraw";
	self.withdraw_amount = clamp(floor(self.withdraw_amount ? self.withdraw_amount : 1000), 1, BANK_BALANCE_LIMIT);
	self.withdraw_fee = clamp(floor(self.withdraw_fee), 0, 32767);

	if (self.withdraw_fee >= self.withdraw_amount)
		self.withdraw_fee = self.withdraw_amount - 1;

	precache_sound(self.withdraw_sound);
	self.useprint_index_1 = Useprint_Register("Hold %b to withdraw", self.useprint_color_1);
};
