/*
	server/tests/test_bot_loadout.qc

	Weapon, reload and client slot regression tests.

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

// Hold reload while the animation clock trails the input clock by one frame.
// This used to restart clip removal before the ammo callback could run.
void(float gun, float loaded, float reserve, float perk_mask) BotTest_ClipReload =
{
	entity host = self;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = gun;
	self.weapons[0].weapon_magazine = loaded;
	self.weapons[0].weapon_reserve = reserve;
	self.perks = perk_mask;
	W_Reload(S_BOTH);
	Test_Assert(self.animend == W_AdvanceAnim, "Missing clip removal animation.");
	for (float i = 0; i < 50 && self.weapons[0].weapon_magazine == loaded; i++) {
		self.anim_weapon_time = 0;
		W_Frame_Update();
		if (self.animend == W_AdvanceAnim && self.weaponframe == self.weaponframe_end) {
			self.reload_delay = time;
			W_Reload(S_BOTH);
			Test_Assert(self.weaponframe == self.weaponframe_end, "Held reload restarted clip removal.");
		}
	}
	float expected = clamp(loaded + reserve, 0, getWeaponMag(gun));
	Test_Assert(self.weapons[0].weapon_magazine == expected, "The second stage did not load the clip.");
	Test_Assert(self.weapons[0].weapon_reserve == loaded + reserve - expected, "Clip reload changed total ammunition.");
	remove(self);
	self = host;
};

void() Test_Bot_GarandEmpty =
{
	BotTest_ClipReload(W_M1, 0, 13, 0);
};

void() Test_Bot_GarandPartial =
{
	BotTest_ClipReload(W_M1, 3, 2, 0);
};

void() Test_Bot_GarandPacked =
{
	BotTest_ClipReload(W_M1000, 1, 24, P_SPEED);
};

void() Test_Bot_BrowningClip =
{
	BotTest_ClipReload(W_BROWNING, 0, 10, 0);
};

void() Test_Bot_ReloadWindow =
{
	entity host = self;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_M1;
	self.weapons[0].weapon_magazine = 2;
	self.weapons[0].weapon_reserve = 8;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 2.2;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button5, "The bot budgeted only the second half of a partial Garand reload.");
	bot_test_plan.contact = 5;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button5, "The bot missed a safe partial reload.");
	self.button5 = false;
	W_Reload(S_BOTH);
	self.reload_delay = time;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button5 && !self.button4 && !self.button0, "The bot interrupted the clip change.");
	remove(self);
	self = host;
};

void() Test_Bot_WonderWeaponRating =
{
	Test_Assert(Bot_BoxRating(W_RAY, 0) == 5000 && Bot_BoxRating(W_PORTER, 0) == 5000, "Ray Gun rating changed.");
	Test_Assert(Bot_BoxRating(W_RAYMK2, 0) == 5000 && Bot_BoxRating(W_PORTERMK2, 0) == 5000, "Mark II rating changed.");
	Test_Assert(Bot_BoxRating(W_TESLA, 0) == 5000 && Bot_BoxRating(W_DG3, 0) == 5000, "Wunderwaffe rating changed.");
	Test_Assert(!WepDef_IsWonderWeapon(W_THOMPSON) && !WepDef_IsWonderWeapon(W_M2), "Ordinary weapons received wonder weapon priority.");
};

void() Test_Bot_SpecialBoxRewards =
{
	Test_Assert(Bot_BoxRating(W_COLT, 0) == 0 && Bot_BoxRating(0, 0) == 0, "Missing and starter guns must have zero value.");
	Test_Assert(Bot_BoxRating(W_PANZER, 0) < 0 && Bot_BoxRating(W_BK, 0) < 0 &&
		Bot_BoxRating(W_CROSS, 0) < 0, "Specialist weapons lost their box penalty.");
	Test_Assert(Bot_BoxRating(W_M2, 0) == 300 && Bot_BoxRating(W_FIW, 0) > 300, "The base flame penalty carried over to the upgrade.");
	Test_Assert(Bot_BoxRating(W_LONGINUS, 0) > 0 && Bot_BoxRating(W_KRAUS, 0) > 0 &&
		Bot_BoxRating(W_LAWTON, 0) > 0, "The bot discarded a packed specialist weapon.");
};

void() Test_Bot_WeaponFiretype =
{
	entity player = spawn();
	Test_Assert(!Weapon_PlayerHasFiretype(player, FIRETYPE_FULLAUTO), "An empty slot matched automatic fire.");
	player.weapons[1].weapon_id = W_PORTER;
	Test_Assert(Weapon_PlayerHasFiretype(player, FIRETYPE_RAYBEAM), "Missed upgraded Ray Gun in reserve.");
	player.weapons[1].weapon_id = W_RAYMK2;
	Test_Assert(!Weapon_PlayerHasFiretype(player, FIRETYPE_RAYBEAM), "Mark II matched the original Ray Gun.");
	remove(player);
};

void() Test_Bot_WallEquipment =
{
	entity host = self;
	self = spawn();
	self.points = 5000;
	entity wall = spawn();
	wall.touch = WallWeapon_TouchTrigger;
	wall.weapon = W_MONKEY;
	Test_Assert(!Bot_WallValue(wall, true, 0), "The bot tried to replace an empty gun with equipment.");
	wall.weapon = W_BOWIE;
	Test_Assert(!Bot_WallValue(wall, true, 0), "The bot tried to refill from a melee upgrade.");
	remove(wall);
	remove(self);
	self = host;
};

void() Test_Bot_PackTiers =
{
	float saved = game_modifiers.gameplay.packapunch.packapunch_supports_upgrade_tiers;
	entity buyer = spawn();
	buyer.weapon = W_M1000;
	game_modifiers.gameplay.packapunch.packapunch_supports_upgrade_tiers = false;
	Test_Assert(!PAP_CanUpgrade(buyer), "A packed gun could be upgraded twice without tiers.");
	game_modifiers.gameplay.packapunch.packapunch_supports_upgrade_tiers = true;
	buyer.weapons[0].weapon_tier = 2;
	Test_Assert(PAP_CanUpgrade(buyer), "The machine refused the final tier.");
	buyer.weapons[0].weapon_tier = 3;
	Test_Assert(!PAP_CanUpgrade(buyer), "The machine accepted a max tier weapon.");
	game_modifiers.gameplay.packapunch.packapunch_supports_upgrade_tiers = saved;
	remove(buyer);
};

void() Test_Bot_ChatSlotReuse =
{
	entity actor = spawn();
	actor.playernum = MAX_CLIENT_SLOTS;
	bot_chat[MAX_CLIENT_SLOTS].kind = CHAT_DOWN;
	bot_chat[MAX_CLIENT_SLOTS].roll_streak = 2;
	bot_chat[MAX_CLIENT_SLOTS].hold_wait = time + 10;
	BotChat_Left(actor);
	Test_Assert(!bot_chat[MAX_CLIENT_SLOTS].kind && !bot_chat[MAX_CLIENT_SLOTS].roll_streak &&
		!bot_chat[MAX_CLIENT_SLOTS].hold_wait, "A reused client slot inherited the previous player's chat.");
	remove(actor);
};

void() Test_Bot_MuleKickSlots =
{
	entity host = self;
	self = spawn();
	self.weapons[0].weapon_id = W_TESLA;
	self.weapons[1].weapon_id = W_RAY;
	Test_Assert(Bot_WeaponChoice(W_THOMPSON, BOT_REGULAR, 0) == BOT_PASS, "A full loadout used a locked slot.");
	self.perks = P_MULE;
	Test_Assert(Bot_WeaponChoice(W_THOMPSON, BOT_REGULAR, 0) == BOT_TAKE, "Mule Kick did not unlock a spare slot.");
	remove(self);
	self = host;
};

void() Test_Bot_FizzPool =
{
	entity machine = spawn();
	entity player = spawn();
	machine.fizz_perks = P_SPEED | P_CHERRY;
	player.perks = P_SPEED;
	float available = Fizz_AvailablePerks(machine, player);
	Test_Assert(available == P_CHERRY && Fizz_RandomPerk(available) == P_CHERRY, "Wunderfizz offered a duplicate or missed the last perk.");
	player.perks |= P_CHERRY;
	Test_Assert(!Fizz_AvailablePerks(machine, player), "Wunderfizz offered an owned perk.");
	remove(machine);
	remove(player);
};

void() Test_Bot_DefaultPriorities =
{
	entity drop = spawn();
	drop.touch = PU_Touch;
	drop.walktype = PU_CARPENTER;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(Bot_DropValue(&bot_test_plan, drop, false) == 2000, "A utility pickup lost its default priority.");
	Test_Assert(Bot_PerkPriority(P_CHERRY) == 1200, "A standard perk lost its default priority.");
	remove(drop);
};
