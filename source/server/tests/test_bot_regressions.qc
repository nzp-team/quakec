/*
	server/tests/test_bot_regressions.qc

	Co-op bot regression tests.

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

void() Test_Bot_WeaponLookups =
{
	for (float weapon_id = -1; weapon_id <= W_CUSTOM4; weapon_id++) {
		float collision = weapon_id + WEAPON_LOOKUP_SLOTS;
		GetFiretype(collision);
		getWeaponMag(collision);
		EqualNonPapWeapon(collision);
		for (float pass = 0; pass < 2; pass++) {
			Test_Assert(GetFiretype(weapon_id) == WepDef_LookupFireType(weapon_id), "Cached fire type changed.");
			Test_Assert(getWeaponMag(weapon_id) == WepDef_LookupMagazineSize(weapon_id), "Cached magazine size changed.");
			Test_Assert(EqualNonPapWeapon(weapon_id) == WepDef_LookupBaseWeapon(weapon_id), "Cached base weapon changed.");
		}
	}
};

void() Test_Bot_DeathMachineSpin =
{
	entity host = self;
	self = spawn();
	self.bot_slot = 1;
	DeathMachine_SetSpin(0.5);
	Test_Assert(self.viewmodel2_spin == 541, "Spectators lost the bot's barrel speed.");
	DeathMachine_SetSpin(0);
	Test_Assert(self.viewmodel2_spin == 1, "Idle barrel lost its orientation.");
	DeathMachine_SetSpin(-1);
	Test_Assert(!self.viewmodel2_spin, "Barrel rotation persisted after holstering.");
	remove(self);
	self = host;
};

void(float first, float last) BotTest_WeaponFrames =
{
	for (float id = first; id <= last; id++) {
		for (float anim = BASE_FRAME; anim <= MELEE_LUNGED_END; anim++) {
			float frame = WepDef_LookupFrame(id, anim);
			GetFrame(id + WEAPON_FRAME_SLOTS, anim);
			Test_Assert(GetFrame(id, anim) == frame, "Weapon frame changed after a slot collision.");
			Test_Assert(GetFrame(id, anim) == frame, "Repeated weapon frame lookup changed.");
		}
	}
};

void() Test_Bot_WeaponFrames =
{
	BotTest_WeaponFrames(0, 24);
};

void() Test_Bot_WeaponFramesMiddle =
{
	BotTest_WeaponFrames(25, 49);
};

void() Test_Bot_WeaponFramesUpper =
{
	BotTest_WeaponFrames(50, W_CUSTOM4);
};

void() Test_Bot_OpeningWallPurchase =
{
	entity host = self;
	bot_test_saved_bot = bots[0];
	float saved_round = rounds;
	self = spawn();
	self.bot_slot = 1;
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[0].weapon_magazine = getWeaponMag(W_COLT);
	self.weapons[0].weapon_reserve = 20;
	entity wall = spawn();
	wall.weapon = W_M1;
	bots[0].skill = BOT_PRO;
	bots[0].inside_danger = true;
	rounds = 2;
	Test_Assert(!Bot_CanBuyWallWeapon(self, wall), "A stale Garand objective bypassed the round-two Colt plan at the wall.");
	self.weapons[0].weapon_reserve = 0;
	self.weapons[0].weapon_magazine = 2;
	Test_Assert(Bot_CanBuyWallWeapon(self, wall), "A pro running out of Colt ammunition must be allowed to buy a rifle.");
	self.weapons[0].weapon_reserve = 20;
	rounds = 4;
	Test_Assert(Bot_CanBuyWallWeapon(self, wall), "Early Colt savings carried into round four.");
	rounds = saved_round;
	bots[0] = bot_test_saved_bot;
	remove(wall);
	remove(self);
	self = host;
};

void() Test_Bot_FinalPerkSlot =
{
	entity host = self;
	float saved_limit = game_modifiers.gameplay.perksacola.perk_purchase_limit;
	game_modifiers.gameplay.perksacola.perk_purchase_limit = 2;
	self = spawn();
	self.perks = P_DOUBLE;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(!Bot_WantsPerk(&bot_test_plan, P_DEAD, true), "A pro filled the Juggernog slot with Deadshot.");
	Test_Assert(Bot_WantsPerk(&bot_test_plan, P_JUG, true), "A pro passed up the Juggernog it was saving a slot for.");
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_WantsPerk(&bot_test_plan, P_FLOP, true), "A regular wasted the last slot on a low priority perk.");
	bot_test_plan.skill = BOT_NOOB;
	Test_Assert(Bot_WantsPerk(&bot_test_plan, P_DEAD, true), "A noob used the trained bot's perk ranking.");
	Test_Assert(!Bot_WantsPerk(&bot_test_plan, P_DOUBLE, true), "A noob accepted a duplicate perk.");
	self.perks |= P_JUG;
	Test_Assert(!Bot_WantsPerk(&bot_test_plan, P_SPEED, true), "A noob exceeded the perk limit.");
	game_modifiers.gameplay.perksacola.perk_purchase_limit = saved_limit;
	remove(self);
	self = host;
};

void() Test_Bot_QuickRevivePriority =
{
	entity host = self;
	bot_test_saved_bot = bots[0];
	float saved_count = bot_count;
	self = spawn();
	entity teammate = spawn();
	bot_count = 1;
	bots[0].actor = teammate;
	Test_Assert(Bot_PerkPriority(P_JUG) > Bot_PerkPriority(P_REVIVE),
		"Quick Revive outranked Juggernog before the squad was having trouble.");
	teammate.downs = 6;
	Test_Assert(Bot_PerkPriority(P_REVIVE) > Bot_PerkPriority(P_SPEED),
		"Repeated teammate downs did not increase Quick Revive's value.");
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.recover_perks_until = time + 30;
	Test_Assert(!Bot_WantsPerk(&bot_test_plan, P_REVIVE, false), "The pro wanted Quick Revive immediately after respawning.");
	bot_count = saved_count;
	bots[0] = bot_test_saved_bot;
	remove(teammate);
	remove(self);
	self = host;
};

void() Test_Bot_WunderfizzOffer =
{
	entity host = self;
	entity saved_active = fizz_active;
	float saved_power = isPowerOn;
	float saved_switches = num_power_switches;
	float saved_limit = game_modifiers.gameplay.perksacola.perk_purchase_limit;
	self = spawn();
	self.perks = P_DOUBLE;
	self.points = 7500;
	self.health = self.max_health = 100;
	self.weapon = W_COLT;
	entity machine = spawn();
	machine.classname = "perk_wunderfizz";
	machine.fizz_perks = P_JUG | P_DEAD;
	machine.cost = 1500;
	machine.origin = '24 0 0';
	fizz_active = machine;
	num_power_switches = 1;
	isPowerOn = false;
	game_modifiers.gameplay.perksacola.perk_purchase_limit = 2;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(!Bot_FizzValue(&bot_test_plan, machine), "An unpowered Wunderfizz became a purchase objective.");
	isPowerOn = true;
	Test_Assert(Bot_FizzValue(&bot_test_plan, machine) > 0, "The pro ignored an affordable active Wunderfizz.");
	machine.state = FIZZ_OFFER;
	machine.enemy = host;
	machine.fizz_result = P_JUG;
	Test_Assert(!Bot_FizzValue(&bot_test_plan, machine), "The pro tried to take another player's bottle.");
	machine.enemy = self;
	bot_test_plan.objective = machine;
	bot_test_plan.next_plan = time + 1;
	bot_test_plan.give_up = time - 1;
	bot_test_plan.contact = 99;
	machine.fizz_result = P_DEAD;
	machine.ltime = time + 10;
	Test_Assert(!Bot_PursueGoal(&bot_test_plan) && !self.button7 && bot_test_plan.next_fizz > machine.ltime,
		"The pro tried to take Deadshot with only its Juggernog slot free.");
	machine.fizz_result = P_JUG;
	Test_Assert(Bot_PursueGoal(&bot_test_plan) && self.button7 && self.last_looked_ent == machine,
		"The pro abandoned its paid Juggernog offer or failed to use the machine.");
	fizz_active = world;
	Test_Assert(!Bot_FizzValue(&bot_test_plan, machine), "The pro pursued the old Wunderfizz location after it moved.");
	fizz_active = saved_active;
	num_power_switches = saved_switches;
	isPowerOn = saved_power;
	game_modifiers.gameplay.perksacola.perk_purchase_limit = saved_limit;
	remove(machine);
	remove(self);
	self = host;
};

void() Test_Bot_LastZombieHoldExpiry =
{
	entity host = self;
	bot_test_saved_bot = bots[0];
	float saved_count = bot_count;
	float saved_round = rounds;
	float saved_left = Remaining_Zombies;
	float saved_hold_round = bot_catchup_round;
	float saved_until = bot_catchup_until;
	self = spawn();
	self.classname = "player";
	self.health = 100;
	entity box = spawn();
	box.touch = MBOX_Touch;
	bot_count = 1;
	BotTest_ClearPlan();
	bot_test_plan.actor = self;
	bot_test_plan.skill = BOT_REGULAR;
	bot_test_plan.objective = box;
	bots[0] = bot_test_plan;
	rounds = 7;
	Remaining_Zombies = 1;
	bot_catchup_round = 0;
	Test_Assert(!Bot_SaveLastZombie(), "A regular ordered the whole squad to hold the wave.");
	bots[0].skill = BOT_PRO;
	bots[0].caution = -1;
	Test_Assert(Bot_SaveLastZombie() && bot_catchup_until >= time + 180, "A pro did not hold the wave for a box trip.");
	bot_catchup_until = time - 1;
	Test_Assert(!Bot_SaveLastZombie(), "The same shopping objective restarted an expired last-zombie hold.");
	rounds++;
	Test_Assert(Bot_SaveLastZombie(), "The previous wave's timeout blocked the next hold.");
	Remaining_Zombies = 2;
	Test_Assert(!Bot_SaveLastZombie(), "The squad tried to hold a wave with more than one zombie left.");
	bots[0] = bot_test_saved_bot;
	bot_count = saved_count;
	rounds = saved_round;
	Remaining_Zombies = saved_left;
	bot_catchup_round = saved_hold_round;
	bot_catchup_until = saved_until;
	remove(box);
	remove(self);
	self = host;
};

void() Test_Bot_BoxRerollAndUpgrade =
{
	entity host = self;
	bot_test_saved_bot = bots[0];
	float saved_round = rounds;
	float saved_left = Remaining_Zombies;
	float saved_hold_round = bot_catchup_round;
	float saved_until = bot_catchup_until;
	self = spawn();
	self.bot_slot = 1;
	self.weapon = self.weapons[0].weapon_id = W_TRENCH;
	rounds = 8;
	Remaining_Zombies = 1;
	bot_catchup_round = 0;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_REGULAR;
	bots[0] = bot_test_plan;
	Bot_OnBoxSpin(self);
	Test_Assert(bots[0].next_spin > time && !Bot_BoxRetry(&bots[0]),
		"A regular should not immediately repeat spins with the last zombie alive.");
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.caution = -1;
	bots[0] = bot_test_plan;
	Bot_OnBoxSpin(self);
	Test_Assert(bots[0].next_spin == time && Bot_BoxRetry(&bots[0]),
		"An aggressive pro lost its chance to roll again during a safe hold.");
	Bot_OnBoxReward(self, W_RAY);
	Test_Assert(bots[0].box_upgrade == W_RAY, "A good box reward did not become a Pack-a-Punch candidate.");
	self.weapon = self.weapons[0].weapon_id = W_RAY;
	Test_Assert(!Bot_BoxRetry(&bots[0]), "A pro kept rolling for a wonder weapon after taking one.");
	bots[0] = bot_test_saved_bot;
	rounds = saved_round;
	Remaining_Zombies = saved_left;
	bot_catchup_round = saved_hold_round;
	bot_catchup_until = saved_until;
	remove(self);
	self = host;
};

void() Test_Bot_FollowsMovedBox =
{
	entity host = self;
	float saved_count = bot_place_count;
	entity saved_first = bot_places[0];
	entity saved_second = bot_places[1];
	float saved_known_first = bot_known[0];
	float saved_known_second = bot_known[1];
	float saved_round = rounds;
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	self.weapon = self.weapons[0].weapon_id = W_THOMPSON;
	self.weapons[0].weapon_reserve = 100;
	self.points = 4500;
	rounds = 6;
	entity old_spot = spawn();
	old_spot.classname = "mystery_box_tp_spot";
	entity new_box = spawn();
	new_box.classname = "mystery";
	new_box.touch = MBOX_Touch;
	new_box.solid = SOLID_TRIGGER;
	new_box.origin = '130 40 0';
	bot_place_count = 2;
	bot_places[0] = old_spot;
	bot_places[1] = new_box;
	bot_known[0] = bot_known[1] = 1;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.caution = -1;
	bot_test_plan.box_rolls = 2;
	bot_test_plan.objective = old_spot;
	bot_test_plan.contact = 99;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == new_box, "A pro went back to the old box instead of following it to its new location.");
	bot_place_count = saved_count;
	bot_places[0] = saved_first;
	bot_places[1] = saved_second;
	bot_known[0] = saved_known_first;
	bot_known[1] = saved_known_second;
	rounds = saved_round;
	remove(new_box);
	remove(old_spot);
	remove(self);
	self = host;
};

void() Test_Bot_PackBeatsRoutineRefill =
{
	entity host = self;
	float saved_count = bot_place_count;
	entity saved_first = bot_places[0];
	entity saved_second = bot_places[1];
	float saved_known_first = bot_known[0];
	float saved_known_second = bot_known[1];
	float saved_round = rounds;
	float saved_left = Remaining_Zombies;
	float saved_pack = game_modifier_can_packapunch;
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	self.weapon = self.weapons[0].weapon_id = W_THOMPSON;
	self.weapons[0].weapon_magazine = 9;
	self.weapons[0].weapon_reserve = 0;
	self.weapons[1].weapon_id = W_TRENCH;
	self.weapons[1].weapon_magazine = 6;
	self.weapons[1].weapon_reserve = 24;
	self.points = 6000;
	rounds = 8;
	Remaining_Zombies = 0;
	game_modifier_can_packapunch = true;
	entity wall = spawn();
	wall.classname = "buy_weapon";
	wall.weapon = W_THOMPSON;
	wall.cost2 = 500;
	wall.touch = WallWeapon_TouchTrigger;
	entity machine = spawn();
	machine.classname = "perk_pap";
	machine.touch = PAP_Touch;
	machine.cost = 5000;
	machine.origin = '150 0 0';
	bot_place_count = 2;
	bot_places[0] = wall;
	bot_places[1] = machine;
	bot_known[0] = bot_known[1] = 1;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.pack = machine;
	bot_test_plan.box_upgrade = W_THOMPSON;
	bot_test_plan.contact = 99;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == machine, "A routine Thompson refill preempted the planned Pack-a-Punch during intermission.");
	machine.requirespower = true;
	float saved_power = isPowerOn;
	isPowerOn = false;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == wall, "The bot ignored its affordable refill while Pack-a-Punch was unpowered.");
	isPowerOn = saved_power;
	bot_place_count = saved_count;
	bot_places[0] = saved_first;
	bot_places[1] = saved_second;
	bot_known[0] = saved_known_first;
	bot_known[1] = saved_known_second;
	rounds = saved_round;
	Remaining_Zombies = saved_left;
	game_modifier_can_packapunch = saved_pack;
	remove(machine);
	remove(wall);
	remove(self);
	self = host;
};

void() Test_Bot_MapKnowledgeBySkill =
{
	entity host = self;
	float saved_count = bot_count;
	float saved_places = bot_place_count;
	entity saved_first = bot_places[0];
	entity saved_second = bot_places[1];
	float saved_known_first = bot_known[0];
	float saved_known_second = bot_known[1];
	self = spawn();
	self.bot_slot = 1;
	entity door = spawn();
	door.classname = "door_nzp_cost";
	entity box = spawn();
	box.classname = "mystery_box_tp_spot";
	bot_count = 2;
	bot_place_count = 2;
	bot_places[0] = door;
	bot_places[1] = box;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	Bot_LearnMap(&bot_test_plan);
	Test_Assert(bot_test_plan.knows_box && Bot_Known(0) && Bot_Known(1),
		"A pro did not start with knowledge of the door and box locations.");
	BotTest_ClearPlan();
	Bot_LearnMap(&bot_test_plan);
	Test_Assert(!bot_test_plan.knows_box && !Bot_Known(0) && !Bot_Known(1), "A noob inherited the previous bot's map knowledge.");
	Bot_Remember(&bot_test_plan, 0);
	Test_Assert(Bot_Known(0) && !Bot_Known(1), "Discovering a door also revealed the box behind it.");
	bot_count = saved_count;
	bot_place_count = saved_places;
	bot_places[0] = saved_first;
	bot_places[1] = saved_second;
	bot_known[0] = saved_known_first;
	bot_known[1] = saved_known_second;
	remove(box);
	remove(door);
	remove(self);
	self = host;
};

void() Test_Bot_RepairsForNearbyDoorBudget =
{
	entity host = self;
	float saved_count = bot_place_count;
	entity saved_first = bot_places[0];
	entity saved_second = bot_places[1];
	float saved_known_first = bot_known[0];
	float saved_known_second = bot_known[1];
	float saved_round = rounds;
	float saved_left = Remaining_Zombies;
	float saved_reward = barricade_reward_maximum;
	float saved_earn = game_modifiers.gameplay.player.can_earn_score_from_sources_other_than_ai;
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	self.health = self.max_health = 100;
	self.weapon = self.weapons[0].weapon_id = W_M1;
	self.weapons[0].weapon_magazine = 8;
	self.weapons[0].weapon_reserve = 100;
	rounds = 5;
	Remaining_Zombies = 1;
	barricade_reward_maximum = 100;
	game_modifiers.gameplay.player.can_earn_score_from_sources_other_than_ai = true;
	entity door = spawn();
	door.classname = "door_nzp_cost";
	door.owner = door;
	door.state = STATE_BOTTOM;
	door.cost = 2500;
	door.trigger_field = spawn();
	door.trigger_field.origin = '400 0 0';
	entity window = spawn();
	window.classname = "window";
	window.origin = '100 0 0';
	window.health_delay = 6;
	bot_place_count = 2;
	bot_places[0] = door;
	bot_places[1] = window;
	bot_known[0] = bot_known[1] = 1;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 99;
	bot_test_plan.search_after = time + 1;
	self.points = Door_Price(door) - 40;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == window && bot_test_plan.repair_for == door,
		"A pro holding the last zombie missed a small, earnable door shortfall.");
	self.points = Door_Price(door) - 1000;
	Bot_Plan(&bot_test_plan);
	Test_Assert(!bot_test_plan.repair_for, "A pro tried to scrounge a thousand points at a single window.");
	self.points = Door_Price(door) - 40;
	Remaining_Zombies = 8;
	Bot_Plan(&bot_test_plan);
	Test_Assert(!bot_test_plan.repair_for, "A pro committed to scrounging during a live wave.");
	bot_place_count = saved_count;
	bot_places[0] = saved_first;
	bot_places[1] = saved_second;
	bot_known[0] = saved_known_first;
	bot_known[1] = saved_known_second;
	rounds = saved_round;
	Remaining_Zombies = saved_left;
	barricade_reward_maximum = saved_reward;
	game_modifiers.gameplay.player.can_earn_score_from_sources_other_than_ai = saved_earn;
	remove(door.trigger_field);
	remove(door);
	remove(window);
	remove(self);
	self = host;
};

void() Test_Bot_RoundOneCrowdDisengage =
{
	entity host = self;
	float host_solid = host.solid;
	float saved_round = rounds;
	float saved_hostiles = bot_hostile_count;
	entity saved_first = bot_hostiles[0];
	entity saved_second = bot_hostiles[1];
	host.solid = SOLID_NOT;
	self = spawn();
	self.classname = "player";
	self.health = self.max_health = 100;
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[0].weapon_magazine = 8;
	self.view_ofs = '0 0 24';
	setsize(self, host.mins, host.maxs);
	setorigin(self, host.origin);
	vector away = '1 0 0';
	for (float i = 0; i < 4; i++) {
		if (Bot_CanStep(away))
			break;
		away = [-away_y, away_x, 0];
	}
	entity first = spawn();
	entity second = spawn();
	first.classname = second.classname = "ai_zombie";
	first.iszomb = second.iszomb = true;
	first.aistatus = second.aistatus = "1";
	first.health = second.health = 150;
	first.origin = self.origin - away * 65;
	second.origin = self.origin - away * 90;
	bot_hostile_count = 2;
	bot_hostiles[0] = first;
	bot_hostiles[1] = second;
	rounds = 1;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_REGULAR;
	bot_test_plan.side = 1;
	Bot_Decide(&bot_test_plan);
	vector next_position = self.origin + bot_test_plan.move * 48;
	Test_Assert(bot_test_plan.action == "evade" &&
		vlen(next_position - first.origin) > vlen(self.origin - first.origin),
		"A regular stood in swipe range when two indoor zombies made the knife attempt unsafe.");
	Test_Assert(!self.button0 && !self.button6, "A regular shot or swung while leaving the unsafe round-one fight.");
	rounds = saved_round;
	bot_hostile_count = saved_hostiles;
	bot_hostiles[0] = saved_first;
	bot_hostiles[1] = saved_second;
	host.solid = host_solid;
	remove(first);
	remove(second);
	remove(self);
	self = host;
};

void() Test_Bot_FiresWhileBackingUp =
{
	entity host = self;
	float saved_round = rounds;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_THOMPSON;
	self.weapons[0].weapon_magazine = 20;
	self.view_ofs = '0 0 16';
	self.velocity = '-90 0 0';
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.health = 500;
	enemy.origin = '155 0 0';
	rounds = 6;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.target = enemy;
	bot_test_plan.nearest = 155;
	bot_test_plan.contact = 1;
	bot_test_plan.move = '-1 0 0';
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button0 && !self.button8 && bot_test_plan.move == '-1 0 0',
		"A pro failed to hip-fire at an in-range pursuer while continuing its retreat.");
	rounds = saved_round;
	remove(enemy);
	remove(self);
	self = host;
};

void() Test_Bot_PointGunBehindBoards =
{
	entity host = self;
	float saved_round = rounds;
	float saved_score_system = game_modifiers.gameplay.ai.score_system;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_357;
	self.weapons[0].weapon_magazine = 6;
	self.weapons[0].weapon_reserve = 20;
	self.weapons[1].weapon_id = W_THOMPSON;
	self.weapons[1].weapon_magazine = 24;
	self.view_ofs = '0 0 16';
	self.points = 1200;
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.health = 500;
	enemy.origin = '150 0 0';
	enemy.outside = true;
	entity window = spawn();
	window.classname = "window";
	window.health = 5;
	enemy.goalentity = window;
	rounds = 6;
	game_modifiers.gameplay.ai.score_system = SCORE_SYSTEM_DEFAULT;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.target = enemy;
	bot_test_plan.contact = 2.5;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button4 && !self.button0, "A pro skipped the loaded point gun against a safe boarded target.");
	self.button4 = false;
	enemy.outside = false;
	bot_test_plan.inside_danger = true;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button4, "A pro swapped to the point gun after the target breached the barricade.");
	rounds = saved_round;
	game_modifiers.gameplay.ai.score_system = saved_score_system;
	remove(window);
	remove(enemy);
	remove(self);
	self = host;
};

void() Test_Bot_BoxReachOnLowerFloor =
{
	entity host = self;
	float saved_left = Remaining_Zombies;
	float saved_round = rounds;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_THOMPSON;
	self.weapons[0].weapon_magazine = 20;
	self.points = 4000;
	self.view_ofs = '0 0 24';
	entity box = spawn();
	box.classname = "mystery";
	box.touch = MBOX_Touch;
	box.solid = SOLID_TRIGGER;
	box.origin = '32 0 40';
	rounds = 4;
	Remaining_Zombies = 0;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 99;
	bot_test_plan.objective = box;
	Test_Assert(Bot_PlayBox(&bot_test_plan, box) && self.button7 && self.last_looked_ent == box,
		"A floor-level bot failed to use a box whose model center was above its feet.");
	box.origin_z = 100;
	self.button7 = false;
	Bot_PlayBox(&bot_test_plan, box);
	Test_Assert(!self.button7, "A bot tried to use a box on a different floor.");
	Remaining_Zombies = saved_left;
	rounds = saved_round;
	remove(box);
	remove(self);
	self = host;
};

void() Test_Bot_CommittedCornerExit =
{
	entity host = self;
	float host_solid = host.solid;
	host.solid = SOLID_NOT;
	self = spawn();
	setsize(self, host.mins, host.maxs);
	setorigin(self, host.origin);
	vector exit_heading = '1 0 0';
	for (float i = 0; i < 4; i++) {
		if (Bot_CanStep(exit_heading))
			break;
		exit_heading = [-exit_heading_y, exit_heading_x, 0];
	}
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.bail_until = time + 0.6;
	bot_test_plan.bail_heading = exit_heading;
	bot_test_plan.kite_threat_count = 2;
	bot_test_plan.pressure = -exit_heading * 150;
	Test_Assert(Bot_BailFromCorner(&bot_test_plan) && bot_test_plan.move == exit_heading,
		"A pro reversed a valid committed exit when the pressure estimate changed.");
	bot_test_plan.bail_until = time;
	bot_test_plan.move = '0 0 0';
	Test_Assert(!Bot_BailFromCorner(&bot_test_plan), "An expired exit commitment still overrode other movement.");
	host.solid = host_solid;
	remove(self);
	self = host;
};

void() Test_Bot_ShootsClearMapObject =
{
	entity host = self;
	float host_solid = host.solid;
	float saved_round = rounds;
	host.solid = SOLID_NOT;
	self = spawn();
	self.view_ofs = '0 0 20';
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[0].weapon_magazine = 8;
	setorigin(self, host.origin);
	vector eye = self.origin + self.view_ofs;
	vector heading = '1 0 0';
	for (float i = 0; i < 4; i++) {
		traceline(eye, eye + heading * 90, false, self);
		if (trace_fraction == 1)
			break;
		heading = [-heading_y, heading_x, 0];
	}
	entity teddy = spawn();
	teddy.classname = "teddy_spawn";
	teddy.target = "opens_upgrade_room";
	teddy.takedamage = DAMAGE_YES;
	teddy.th_die = teddy_react;
	teddy.solid = SOLID_BBOX;
	setsize(teddy, '-8 -8 -4', '8 8 4');
	setorigin(teddy, eye + heading * 70);
	self.v_angle = vectoangles(heading);
	rounds = 4;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 99;
	Test_Assert(Bot_DoMapTask(&bot_test_plan, teddy) && self.button0,
		"A pro did not fire at a clear shootable map objective.");
	entity blocker = spawn();
	blocker.solid = SOLID_BBOX;
	setsize(blocker, '-8 -8 -16', '8 8 16');
	setorigin(blocker, eye + heading * 32);
	self.button0 = false;
	Bot_DoMapTask(&bot_test_plan, teddy);
	Test_Assert(!self.button0,
		"A pro tried to shoot a map objective through an obstruction.");
	rounds = saved_round;
	host.solid = host_solid;
	remove(blocker);
	remove(teddy);
	remove(self);
	self = host;
};

void() Test_Bot_CraftingPartsAndTable =
{
	entity host = self;
	float saved_parts = inventory_part_count;
	float saved_recipes = inventory_recipe_count;
	float saved_round = rounds;
	// Use a free entry so the fixture does not alter any map recipe.
	float i = ++inventory_part_count;
	float r = ++inventory_recipe_count;
	self = spawn();
	self.classname = "player";
	self.weapon = W_COLT;
	entity grant = spawn();
	grant.classname = "target_inventory";
	grant.targetname = "bot_fixture_take_part";
	grant.inventory_action = "give";
	grant.inventory_index = i;
	entity pickup = spawn();
	pickup.classname = "trigger_interact";
	pickup.target = grant.targetname;
	entity station = spawn();
	station.classname = "trigger_craft";
	station.touch = Craft_Touch;
	station.inventory_key = "bot_fixture_recipe";
	station.origin = '20 0 0';
	inventory_parts[i].shared = true;
	inventory_recipes[r].key = station.inventory_key;
	inventory_recipes[r].count = 1;
	inventory_recipes[r].parts[0] = i;
	rounds = 3;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 99;
	Test_Assert(!Bot_MapTaskValue(&bot_test_plan, pickup, 50), "A bot wanted an inactive crafting part spawn.");
	pickup.touch = trigger_interact_touch;
	Test_Assert(Bot_MapTaskValue(&bot_test_plan, pickup, 50) > 0, "A bot ignored a required part on an active use trigger.");
	Test_Assert(!Bot_MapTaskValue(&bot_test_plan, station, 20), "A bot tried to craft before collecting a part.");
	inventory_parts[i].state = INVENTORY_STATE_AVAILABLE;
	Test_Assert(!Bot_MapTaskValue(&bot_test_plan, pickup, 50), "A bot tried to collect a part the squad already had.");
	Test_Assert(Bot_DoMapTask(&bot_test_plan, station) && self.button7 && self.last_looked_ent == station,
		"A bot did not hold use at the table after collecting the required part.");
	inventory_parts[i].state = inventory_parts[i].shared = 0;
	inventory_recipes[r].key = "";
	inventory_recipes[r].count = inventory_recipes[r].parts[0] = 0;
	inventory_part_count = saved_parts;
	inventory_recipe_count = saved_recipes;
	rounds = saved_round;
	remove(station);
	remove(pickup);
	remove(grant);
	remove(self);
	self = host;
};

void() Test_Bot_HumanWindow =
{
	entity window = spawn(), nearby = spawn(), enemy = spawn();
	entity saved = bot_places[0], saved_second = bot_places[1];
	float places = bot_place_count;
	window.classname = nearby.classname = "window";
	window.health = nearby.health = 5;
	window.hop_spot = self.origin;
	nearby.hop_spot = self.origin + '70 0 0';
	bot_places[0] = window;
	bot_places[1] = nearby;
	bot_place_count = 2;
	Bot_CheckWindows();
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(Bot_YieldWindow(&bot_test_plan, window), "A regular contested a player's post.");
	Test_Assert(!Bot_YieldWindow(&bot_test_plan, nearby), "One player claimed two windows.");
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(!Bot_WindowValue(&bot_test_plan, window, 40) && !bot_test_plan.anchor,
		"A pro claimed the human's repair objective.");
	enemy.outside = true;
	enemy.goalentity = window;
	enemy.health = 1;
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "The knife routine took a player's window.");
	bot_test_plan.skill = BOT_NOOB;
	Test_Assert(!Bot_YieldWindow(&bot_test_plan, window), "A noob followed mandatory window etiquette.");
	bot_test_plan.skill = BOT_PRO;
	window.health = 0;
	Test_Assert(!Bot_YieldWindow(&bot_test_plan, window), "The bot ignored a breach.");
	window.health = 5;
	window.hop_spot = self.origin + '400 0 0';
	Bot_CheckWindows();
	Test_Assert(!Bot_YieldWindow(&bot_test_plan, window), "An abandoned window stayed reserved.");
	bot_places[0] = saved;
	bot_places[1] = saved_second;
	bot_place_count = places;
	Bot_CheckWindows();
	remove(window);
	remove(nearby);
	remove(enemy);
};

void() Test_Bot_ThrowSafety =
{
	entity teammate = spawn();
	teammate.classname = "player";
	teammate.origin = self.origin + '640 0 0';
	Test_Assert(!Bot_ThrowClear(teammate.origin, 260), "The bot aimed at a teammate.");
	teammate.velocity = '200 0 0';
	Test_Assert(!Bot_ThrowClear(teammate.origin + '320 0 0', 260), "The bot ignored a teammate crossing the blast.");
	teammate.velocity = '0 0 0';
	Test_Assert(Bot_ThrowClear(teammate.origin + '320 0 0', 260), "The bot rejected an empty landing area.");
	remove(teammate);
};

void() Test_Bot_GrenadeGroup =
{
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.aistatus = "1";
	enemy.iszomb = enemy.health = 1;
	bot_hostile_count = 1;
	bot_hostiles[0] = enemy;
	Test_Assert(Bot_GroupSize(enemy.origin, 165) == 1, "A live zombie was missed.");
	enemy.outside = true;
	Test_Assert(!Bot_GroupSize(enemy.origin, 165), "A zombie behind a window counted as a clear grenade target.");
	enemy.outside = false;
	enemy.health = 0;
	Test_Assert(!Bot_GroupSize(enemy.origin, 165), "A pooled corpse triggered a throw.");
	bot_hostile_count = 0;
	bot_hostiles[0] = world;
	remove(enemy);
};

void() Test_Bot_PartyModes =
{
	float mode = current_gamemode, wave = rounds;
	entity host = self;
	self = spawn();
	entity wall = spawn(), drop = spawn();
	wall.touch = WallWeapon_TouchTrigger;
	wall.weapon = W_BOWIE;
	wall.cost2 = 1000;
	self.points = 4000;
	drop.touch = PU_Touch;
	drop.walktype = PU_UPGRADEWEAPON;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.knows_box = true;
	bot_test_plan.caution = -1;
	rounds = 6;
	self.weapon = W_BK;
	self.weapons[0].weapon_magazine = 1;
	current_gamemode = GAMEMODE_GUNGAME;
	Test_Assert(!Bot_SavingForBox(&bot_test_plan), "The bot saved for a disabled box.");
	Test_Assert(Bot_DropValue(&bot_test_plan, drop, false) > 3000, "Gun Game upgrade had ordinary pickup priority.");
	current_gamemode = GAMEMODE_STICKSNSTONES;
	Test_Assert(Bot_OpeningEconomy(&bot_test_plan), "A player short on blades ignored melee refills.");
	Test_Assert(Bot_WallValue(wall, false, 0) && Bot_WallChoice(wall) == BOT_TAKE, "The Bowie Knife was treated as a gun replacement.");
	self.has_bowie_knife = true;
	Test_Assert(!Bot_WallValue(wall, false, 0), "The bot tried to buy a second Bowie Knife.");
	current_gamemode = mode;
	rounds = wave;
	remove(wall);
	remove(drop);
	remove(self);
	self = host;
};

void() Test_Bot_MonkeyRescue =
{
	entity patient = spawn(), trigger = spawn(), attacker = spawn(), lure = spawn();
	patient.origin = self.origin + '30 0 0';
	patient.downed = true;
	trigger.owner = patient;
	trigger.classname = "revive_trigger";
	attacker.classname = "ai_zombie";
	attacker.health = 100;
	attacker.iszomb = true;
	attacker.aistatus = "1";
	attacker.origin = self.origin + '150 0 0';
	attacker.enemy = lure;
	lure.lure_range = 500;
	lure.grenade_delay = time + 7;
	BotTest_ClearPlan();
	bot_test_plan.rescue = trigger;
	bot_test_plan.skill = BOT_PRO;
	bot_hostile_count = 1;
	bot_hostiles[0] = attacker;
	Bot_Observe(&bot_test_plan);
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "A distracted zombie blocked a safe revive.");
	attacker.is_attacking = true;
	Bot_Observe(&bot_test_plan);
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "The bot trusted a lure during a swipe.");
	attacker.is_attacking = false;
	lure.grenade_delay = time + 0.3;
	Bot_Observe(&bot_test_plan);
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "The monkey would expire before the revive finished.");
	bot_hostile_count = 0;
	bot_hostiles[0] = world;
	remove(patient);
	remove(trigger);
	remove(attacker);
	remove(lure);
};

void() Test_Bot_CircuitBudget =
{
	float size = bot_circuit_size, revision = bot_map_revision;
	bot_circuit_size = 20;
	bot_map_revision++;
	Bot_UpdateCircuit();
	Test_Assert(circuit_cursor == 16 && !circuit_phase, "Door update exceeded the first frame's budget.");
	bot_map_revision++;
	Bot_UpdateCircuit();
	Test_Assert(circuit_cursor == 16 && !circuit_phase, "A second door did not restart the unfinished update.");
	for (float i = 0; i < 9; i++)
		Bot_UpdateCircuit();
	Test_Assert(bot_circuit_revision == bot_map_revision && !circuit_phase && !circuit_cursor,
		"The squad did not finish updating its escape routes.");
	bot_circuit_size = size;
	bot_map_revision = revision;
	bot_circuit_revision = -1;
};

void() Test_Bot_LiveGrenade =
{
	BotTest_ClearPlan();
	vector away = '1 0 0';
	for (float i = 0; i < 4; i++) {
		if (Bot_CanStep(away))
			break;
		away = [-away_y, away_x, 0];
	}
	entity grenade = spawn();
	grenade.owner = self;
	grenade.classname = "grenade";
	grenade.origin = self.origin - away * 160;
	grenade.grenade_delay = time + 2.25;
	bot_test_plan.grenade = grenade;
	bot_test_plan.move = -away;
	bot_test_plan.skill = BOT_NOOB;
	Bot_AvoidGrenade(&bot_test_plan);
	Test_Assert(bot_test_plan.move == -away, "A noob reacted to a live frag as early as a pro.");
	bot_test_plan.skill = BOT_PRO;
	Bot_AvoidGrenade(&bot_test_plan);
	Test_Assert(bot_test_plan.move == away, "A pro walked back toward a live frag.");
	grenade.owner = world;
	Bot_AvoidGrenade(&bot_test_plan);
	Test_Assert(!bot_test_plan.grenade, "The bot kept avoiding a grenade after a throwback.");
	remove(grenade);
};

void() Test_Bot_SpectatorCycle =
{
	entity host = self;
	entity bot = spawn();
	float watched = host.watched_until;
	bot.classname = "player";
	bot.bot_slot = 1;
	bot.health = 100;
	self = spawn();
	self.classname = "spectator";
	self.is_spectator = true;
	Spectator_Think();
	Test_Assert(self.spectator_target == host, "The spectator did not follow the first living client.");

	self.button0 = true;
	Spectator_Think();
	Test_Assert(self.spectator_target == bot && bot.watched_until > time, "Fire did not select the bot and enable its HUD.");
	Spectator_Think();
	Test_Assert(self.spectator_target == bot, "Holding fire cycled more than once.");
	self.button0 = false;
	self.button8 = true;
	Spectator_Think();
	Test_Assert(self.spectator_target == host, "Aim did not return to the human player.");
	self.button8 = false;
	Spectator_Think();
	self.button8 = true;
	Spectator_Think();
	Test_Assert(self.spectator_target == bot, "Reverse cycling did not wrap to the last slot.");
	bot.downed = true;
	Spectator_Think();
	Test_Assert(self.spectator_target == host, "A downed bot kept the spectator camera.");
	bot.downed = false;
	bot.classname = "disconnected";
	self.spectator_target = bot;
	Spectator_Think();
	Test_Assert(self.spectator_target == host, "Disconnect left the camera on an empty slot.");
	host.watched_until = watched;
	remove(bot);
	remove(self);
	self = host;
};
