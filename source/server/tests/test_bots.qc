/*
	server/tests/test_bots.qc

	Co-op bot decision tests.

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

float(float condition, string message) Test_Assert;

// The QuakeC VM stores locals in its global address space. Reuse these
// two large fixtures across tests, which the test module runs serially.
bot_state bot_test_plan;
bot_state bot_test_saved_bot;

void() BotTest_ClearPlan =
{
	bot_state empty = {};
	bot_test_plan = empty;
};

void() Test_Bot_ContactTime =
{
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.walktype = 2;
	Test_Assert(Bot_ContactTime(enemy, 400) > 5, "A distant walker should leave a rescue window.");
	enemy.walktype = 5;
	Test_Assert(Bot_ContactTime(enemy, 400) < 3, "A paused runner was treated as a walker.");
	enemy.velocity = '240 0 0';
	Test_Assert(Bot_ContactTime(enemy, 400) < 1.5, "Observed speed must override the animation floor.");
	enemy.classname = "ai_dog";
	Test_Assert(Bot_ContactTime(enemy, 160) <= 0, "A dog in leap range is an immediate threat.");
	remove(enemy);
};

void() Test_Bot_RescueWindow =
{
	entity host = self;
	entity patient = spawn();
	entity trigger = spawn();
	self = spawn();
	self.classname = patient.classname = "player";
	self.health = self.max_health = 100;
	self.bot_slot = 1;
	self.weapon = W_COLT;
	patient.downed = true;
	trigger.classname = "revive_trigger";
	trigger.owner = patient;
	BotTest_ClearPlan();
	bot_test_plan.rescue = trigger;
	bot_test_plan.nearest = 500;
	bot_test_plan.rescue_contact = 3;
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "Three seconds is too short for a normal revive.");
	self.perks = P_REVIVE;
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "Quick Revive should fit in a three-second window.");
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.target = patient;
	bot_test_plan.rescue_contact = 3.8;
	patient.origin = self.origin + '200 0 0';
	self.weapons[0].weapon_magazine = 4;
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "A pro should use a short gap to get into revive position.");
	bot_test_plan.rescue_contact = 1;
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "A pro should not approach through immediate danger.");
	bot_test_plan.rescue_contact = 6;
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "A fresh down should be rescued when there is time to travel and revive.");
	trigger.downed = 5;
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "A pro should commit once travel and revive fit in the available gap.");
	patient.origin = self.origin;
	bot_test_plan.rescue_contact = 3;
	self.health = 40;
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "A wounded rescuer should still take a clear revive.");
	bot_test_plan.rescue_contact = 2.4;
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "A wounded rescuer should wait out a marginal gap.");
	self.health = 100;
	patient.beingrevived = true;
	patient.firer = host;
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "Bot attempted to steal a human revive.");

	patient.firer = self;
	self.firer = patient;
	trigger.ltime = time + 0.5;
	bot_test_plan.rescue_contact = 1;
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "In-progress rescue should use its remaining duration.");
	bot_test_plan.rescue_contact = 0.4;
	Test_Assert(!Bot_Rescue(&bot_test_plan), "Bot kept reviving after the window closed.");
	Test_Assert(!patient.beingrevived && !patient.firer && !self.firer, "Aborted rescue left a player linked.");
	Test_Assert(bot_test_plan.retry_rescue > time, "Unsafe rescue should not immediately restart.");
	remove(self);
	self = host;
	remove(trigger);
	remove(patient);
};

void() Test_Bot_SquadAssignment =
{
	entity patient = spawn();
	entity trigger = spawn();
	entity first = spawn();
	entity second = spawn();
	patient.classname = first.classname = second.classname = "player";
	patient.downed = true;
	trigger.owner = patient;
	trigger.classname = "revive_trigger";
	first.health = first.max_health = second.health = second.max_health = 100;
	first.origin = '50 0 0';
	second.origin = '120 0 0';
	second.perks = P_REVIVE;
	bot_count = 2;
	bots[0].actor = first;
	bots[1].actor = second;

	Bot_AssignRescues();
	Test_Assert(!bots[0].rescue && bots[1].rescue == trigger, "Choose one rescuer by travel plus revive time.");
	Test_Assert(bots[0].cover == patient, "The other bot should cover the patient.");
	second.origin = '600 0 0';
	Bot_AssignRescues();
	Test_Assert(bots[0].rescue == trigger, "A distant Quick Revive carrier should yield to a closer teammate.");
	second.downed = true;
	Bot_AssignRescues();
	Test_Assert(bots[0].rescue == trigger && !bots[1].rescue, "A downed rescuer must yield its claim.");
	patient.beingrevived = true;
	patient.firer = self;
	Bot_AssignRescues();
	Test_Assert(!bots[0].rescue && !bots[1].rescue, "A human revive must release all bot claims.");

	bot_state empty = {};
	bots[0] = empty;
	bots[1] = empty;
	bot_count = bot_team_time = 0;
	remove(trigger);
	remove(patient);
	remove(first);
	remove(second);
};

void() Test_Bot_PatientThreat =
{
	entity host = self;
	self = spawn();
	entity patient = spawn();
	entity trigger = spawn();
	entity attacker = spawn();
	self.origin = host.origin;
	self.health = self.max_health = 100;
	patient.origin = self.origin + '720 0 0';
	patient.downed = true;
	trigger.owner = patient;
	trigger.classname = "revive_trigger";
	attacker.classname = "ai_zombie";
	attacker.health = 100;
	attacker.iszomb = true;
	attacker.aistatus = "1";
	attacker.origin = patient.origin + '60 0 0';
	BotTest_ClearPlan();
	bot_test_plan.rescue = trigger;
	bot_hostile_count = 1;
	bot_hostiles[0] = attacker;
	Bot_Observe(&bot_test_plan);
	Test_Assert(bot_test_plan.contact > 5 && !Bot_SafeToRevive(&bot_test_plan), "A safe rescuer cannot ignore an attacker at the patient.");
	float saved_round = rounds;
	rounds = 1;
	entity window = spawn();
	window.classname = "window";
	window.health = 5;
	attacker.health = 100;
	attacker.outside = true;
	attacker.goalentity = window;
	patient.origin = self.origin + '30 0 0';
	attacker.origin = self.origin + '75 0 0';
	Bot_Observe(&bot_test_plan);
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "An intact barricade should buy enough time for a nearby revive.");
	window.health = 1;
	Bot_Observe(&bot_test_plan);
	Test_Assert(!Bot_SafeToRevive(&bot_test_plan), "The last board cannot protect a full revive.");
	rounds = saved_round;
	remove(window);
	attacker.health = 0;
	Bot_Observe(&bot_test_plan);
	Test_Assert(Bot_SafeToRevive(&bot_test_plan), "A dead attacker must stop blocking a rescue before the next scan.");
	bot_hostiles[0] = world;
	bot_hostile_count = 0;
	remove(attacker);
	remove(trigger);
	remove(patient);
	remove(self);
	self = host;
};

void() Test_Bot_KnowledgeAndUse =
{
	entity host = self;
	self = spawn();
	self.bot_slot = 1;
	entity wall = spawn();
	entity overlap = spawn();
	bot_places[0] = wall;
	bot_place_count = 1;
	BotTest_ClearPlan();
	Bot_Remember(&bot_test_plan, 0);
	Bot_Remember(&bot_test_plan, 0);
	Test_Assert(bot_test_plan.familiar == 1 && bot_known[0] && !bot_known[BOT_PLACES], "Map memory should be private and idempotent.");
	Bot_Avoid(&bot_test_plan, wall);
	Test_Assert(bot_known[0] > time, "Unreachable wall must have a retry delay.");
	self.button7 = true;
	self.last_looked_ent = wall;
	Test_Assert(Player_UseButtonPressed(self, wall) && !Player_UseButtonPressed(self, overlap), "Use leaked into an overlapping trigger.");
	bot_place_count = bot_known[0] = 0;
	bot_places[0] = world;
	remove(wall);
	remove(overlap);
	remove(self);
	self = host;
};

void() Test_Bot_CompleteRevive =
{
	entity host = self;
	entity saved_other = other;
	entity patient = spawn();
	entity rescuer = spawn();
	entity trigger = spawn();
	patient.classname = rescuer.classname = "player";
	patient.weapon = patient.weaponbk = rescuer.weapon = W_COLT;
	patient.downed = true;
	patient.origin = host.origin + '30 0 0';
	rescuer.origin = host.origin;
	rescuer.health = rescuer.max_health = 100;
	rescuer.bot_slot = 1;
	trigger.classname = "revive_trigger";
	trigger.owner = patient;

	BotTest_ClearPlan();
	bot_test_plan.rescue = trigger;
	bot_test_plan.nearest = 500;
	bot_test_plan.rescue_contact = 10;
	self = rescuer;
	Test_Assert(Bot_Rescue(&bot_test_plan) && rescuer.button7, "Safe bot should hold use on the patient.");
	self = trigger;
	other = rescuer;
	LastStand_TouchReviveTrigger();
	Test_Assert(patient.beingrevived && rescuer.firer == patient && trigger.ltime == time + 4, "Bot bypassed the full revive timer.");
	LastStand_TouchReviveTrigger();
	Test_Assert(patient.downed && !rescuer.revives, "Revive completed before the timer expired.");
	trigger.ltime = time - 1;
	LastStand_TouchReviveTrigger();
	Test_Assert(!patient.downed && !patient.firer && !rescuer.firer, "Completion should get the patient up and release the rescuer.");
	Test_Assert(rescuer.revives == 1 && !patient.revives, "Credit the rescuer exactly once.");
	self = host;
	other = saved_other;
	remove(patient);
	remove(rescuer);
};

void() Test_Bot_HolsteredRefill =
{
	entity host = self;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[0].weapon_magazine = 6;
	self.weapons[1].weapon_id = W_GEWEHR;
	entity wall = spawn();
	wall.weapon = W_GEWEHR;
	wall.cost2 = 300;
	wall.touch = WallWeapon_TouchTrigger;
	self.points = WallWeapon_AmmoCost(wall, self, 2, false) - 1;
	Test_Assert(!Bot_WallValue(wall, false, 0), "Bot should save up for an unaffordable refill.");
	self.points++;
	Test_Assert(Bot_WallValue(wall, false, 0) > 0, "Holding a pistol hid a dry primary from the planner.");
	self.weapons[1].weapon_reserve = 100;
	Test_Assert(!Bot_WallValue(wall, false, 0), "Bot tried to buy the same refill twice.");
	BotTest_ClearPlan();
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button4, "Bot should draw its resupplied primary.");
	remove(wall);
	remove(self);
	self = host;
};

void() Test_Bot_PowerupTiming =
{
	float saved_round = rounds;
	float saved_remaining = Remaining_Zombies;
	entity drop = spawn();
	drop.touch = PU_Touch;
	drop.walktype = PU_NUKE;
	BotTest_ClearPlan();
	rounds = 4;
	Remaining_Zombies = 12;
	Test_Assert(Bot_DropValue(&bot_test_plan, drop, false) > 0, "Noob should pursue an early nuke.");
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_DropValue(&bot_test_plan, drop, false), "Regular should save early kills for points.");
	rounds = 11;
	Test_Assert(Bot_DropValue(&bot_test_plan, drop, false) > 0, "Late-wave nuke was ignored.");
	bot_test_plan.skill = BOT_PRO;
	Remaining_Zombies = 3;
	drop.walktype = PU_DOUBLEPTS;
	Test_Assert(!Bot_DropValue(&bot_test_plan, drop, false), "Pro should wait for more kills before taking Double Points.");
	drop.hitcount = 25;
	Test_Assert(Bot_DropValue(&bot_test_plan, drop, false) > 0, "Pro should take a bonus before it expires.");
	drop.walktype = PU_MAXAMMO;
	Test_Assert(Bot_DropValue(&bot_test_plan, drop, true) > Bot_DropValue(&bot_test_plan, drop, false), "Low ammo should raise Max Ammo priority.");
	drop.touch = SUB_Null;
	Test_Assert(!Bot_DropValue(&bot_test_plan, drop, true), "Already collected drop remained a goal.");
	rounds = saved_round;
	Remaining_Zombies = saved_remaining;
	remove(drop);
};

void() Test_Bot_Barricade =
{
	entity host = self;
	entity saved_other = other;
	entity window = spawn();
	window.classname = "window";
	window.health = 2;
	window.health_delay = 6;
	window.rebuild_time = time - 1;
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	BotTest_ClearPlan();
	bot_test_plan.contact = 5;
	Test_Assert(Bot_WindowValue(&bot_test_plan, window, 100) > 0, "Noob ignored a nearby damaged window.");
	Test_Assert(!Bot_WindowValue(&bot_test_plan, window, 500), "Noob went too far to repair.");
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(Bot_WindowValue(&bot_test_plan, window, 500) > 0, "Pro ignored a safe repair.");
	bot_test_plan.contact = 1;
	Test_Assert(!Bot_WindowValue(&bot_test_plan, window, 100), "Bot should stop repairing under pressure.");
	self.button7 = true;
	self.last_looked_ent = window;
	other = self;
	self = window;
	window_touch();
	window_touch();
	Test_Assert(window.health == 3, "Held use should rebuild a single board per repair interval.");
	remove(other);
	remove(window);
	other = saved_other;
	self = host;
};

void() Test_Bot_DoorMemory =
{
	entity host = self;
	float saved_power = isPowerOn;
	float revision = bot_map_revision;
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	self.health = 100;
	self.points = 3000;
	entity door = spawn();
	entity field = spawn();
	door.trigger_field = field;
	door.owner = door;
	door.classname = "door_nzp_cost";
	door.state = STATE_BOTTOM;
	door.cost = 750;
	field.origin = '100 0 0';
	field.mins = '-4 -52 -32';
	field.maxs = '4 52 64';
	entity machine = spawn();
	machine.classname = "power_switch";
	machine.origin = '300 0 0';
	bot_places[0] = door;
	bot_places[1] = machine;
	bot_place_count = 2;
	BotTest_ClearPlan();
	bot_test_plan.objective = machine;
	Bot_Blocked(&bot_test_plan, machine);
	Test_Assert(bot_test_plan.blocked && bot_test_plan.destination == machine && !bot_test_plan.objective, "Failed route lost the intended machine.");
	Test_Assert(!Bot_FindDoor(&bot_test_plan, machine, self.points), "Bot knew about an undiscovered door.");
	Bot_Remember(&bot_test_plan, 0);
	Test_Assert(!Bot_FindDoor(&bot_test_plan, machine, Door_Price(door) - 1), "Bot spent the machine's reserved points.");
	isPowerOn = false;
	door.spawnflags = DOOR_POWER;
	Test_Assert(!Bot_FindDoor(&bot_test_plan, machine, self.points), "Bot selected a door requiring power.");
	door.spawnflags = 0;
	Test_Assert(Bot_FindDoor(&bot_test_plan, machine, self.points) == door, "Affordable learned door was ignored.");
	bot_test_plan.objective = door;
	Bot_SetDoorApproach(&bot_test_plan, door);
	vector near_face = bot_test_plan.entry;
	Bot_Blocked(&bot_test_plan, door);
	vector far_face = bot_test_plan.entry;
	Test_Assert(far_face_x > field.origin_x && near_face_x < field.origin_x && bot_test_plan.destination == machine,
		"A route that doubles back must try the other face before abandoning a door.");
	bot_test_plan.door_face = 0;
	Bot_SetDoorApproach(&bot_test_plan, door);
	self.origin = bot_test_plan.entry;
	Bot_OpenDoor(&bot_test_plan, door);
	Test_Assert(self.last_looked_ent == door && self.button7, "Use should target the master door from its near face.");
	door.state = STATE_UP;
	bot_map_revision++;
	Bot_UpdateAccess(&bot_test_plan);
	Test_Assert(!bot_test_plan.blocked && !bot_test_plan.objective && bot_test_plan.destination == machine, "Opening the door lost the goal behind it.");
	Test_Assert(bot_test_plan.cross_until > time && !bot_known[1], "Opening a door must not reveal unseen locations.");
	bot_place_count = bot_known[0] = bot_known[1] = 0;
	bot_places[0] = bot_places[1] = world;
	bot_map_revision = revision;
	isPowerOn = saved_power;
	remove(door);
	remove(field);
	remove(machine);
	remove(self);
	self = host;
};

void() Test_Bot_PackOwnership =
{
	entity saved_self = self;
	entity saved_other = other;
	entity machine = spawn();
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	self.health = 100;
	self.last_looked_ent = machine;
	self.button7 = true;
	machine.classname = "perk_pap";
	machine.papState = 2;
	machine.weapon = W_GEWEHR;
	machine.host = saved_self;
	Test_Assert(!Bot_MachineValue(machine), "Bot claimed a teammate's upgrade.");
	machine.host = self;
	Test_Assert(Bot_MachineValue(machine) > 0, "Buyer should return for the upgraded weapon.");
	BotTest_ClearPlan();
	bot_test_plan.objective = machine;
	bot_test_plan.next_plan = time + 1;
	bot_test_plan.give_up = time - 1;
	machine.origin = self.origin + '24 0 0';
	machine.papState = 1;
	self.button7 = false;
	Test_Assert(Bot_PursueGoal(&bot_test_plan) && bot_test_plan.objective == machine, "Travel timeout abandoned a paid upgrade.");
	machine.papState = 2;
	Test_Assert(Bot_PursueGoal(&bot_test_plan) && self.button7, "Buyer ignored the returned weapon after a long trip.");
	other = self;
	self = machine;
	PAP_Touch();
	PAP_Touch();
	Test_Assert(!machine.host && other.weapons[0].weapon_id == W_COMPRESSOR && !other.weapons[1].weapon_id,
		"Holding use must grant the upgrade exactly once.");
	remove(other);
	remove(machine);
	other = saved_other;
	self = saved_self;
};

void() Test_Bot_SplitZones =
{
	float old_count = num_zones;
	string old_start = zone_start_target;
	float old_active0 = zone_active[0];
	float old_active1 = zone_active[1];
	string old_first = stored_zones[0].targets;
	string old_second = stored_zones[1].targets;
	float old_adj0 = stored_zones[0].num_adj_zones;
	float old_adj1 = stored_zones[1].num_adj_zones;
	num_zones = 2;
	zone_start_target = stored_zones[0].targets = "start";
	stored_zones[1].targets = "trench";
	stored_zones[0].num_adj_zones = stored_zones[1].num_adj_zones = 0;
	zone_active[0] = zone_active[1] = false;
	entity player = spawn();
	entity first = spawn();
	entity second = spawn();
	first.classname = second.classname = "test_active";
	second.targetname = "trench";
	player.current_zone = 1;
	Zoning_MarkSpawns(player);
	Zoning_UpdateSpawns("test_active", "test_inactive");
	Test_Assert(first.classname == "test_inactive" && second.classname == "test_active", "Unoccupied room stayed active.");
	player.current_zone = 0;
	Zoning_MarkSpawns(player);
	Zoning_UpdateSpawns("test_active", "test_inactive");
	Test_Assert(first.classname == "test_active" && second.classname == "test_active", "Split squad lost its starting spawns.");
	zone_active[1] = false;
	Zoning_UpdateSpawns("test_active", "test_inactive");
	Test_Assert(first.classname == "test_active" && second.classname == "test_inactive", "Returning to spawn disabled all spawns.");
	remove(player);
	remove(first);
	remove(second);
	num_zones = old_count;
	zone_start_target = old_start;
	zone_active[0] = old_active0;
	zone_active[1] = old_active1;
	stored_zones[0].targets = old_first;
	stored_zones[1].targets = old_second;
	stored_zones[0].num_adj_zones = old_adj0;
	stored_zones[1].num_adj_zones = old_adj1;
};

void() Test_Bot_TrappedHound =
{
	entity saved_self = self;
	float saved_current = Current_Zombies;
	float saved_remaining = Remaining_Zombies;
	float saved_count = dogCount;
	float saved_spawn = spawn_time;
	self = spawn();
	self.classname = "ai_dog";
	self.aistatus = "1";
	self.health = 100;
	self.th_die = Dog_Death;
	self.respawn_timer = time - 1;
	self.respawn_iterator = 9;
	self.new_ofs = self.origin;
	Current_Zombies = 4;
	Remaining_Zombies = dogCount = 1;
	Hellhound_AI();
	Test_Assert(!dogCount && Current_Zombies == 3 && Remaining_Zombies == 1,
		"A trapped hound must free its slot for a replacement without ending the round.");
	remove(self);
	self = saved_self;
	Current_Zombies = saved_current;
	Remaining_Zombies = saved_remaining;
	dogCount = saved_count;
	spawn_time = saved_spawn;
};

void() Test_Bot_StarterWeapons =
{
	entity saved_self = self;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[0].weapon_magazine = 8;
	self.weapons[0].weapon_reserve = 32;
	self.points = 500;
	entity wall = spawn();
	wall.touch = WallWeapon_TouchTrigger;
	wall.cost = 200;
	wall.weapon = W_KAR;
	float pistol = Bot_Firepower(W_COLT, 0);
	Test_Assert(Bot_Firepower(W_KAR, 0) < pistol, "Bolt cycling was missing from the rifle's firing time.");
	Test_Assert(!Bot_WallValue(wall, false, pistol), "A loaded pistol should let the bot save its starting points.");
	self.weapons[0].weapon_magazine = 4;
	self.weapons[0].weapon_reserve = 0;
	Test_Assert(Bot_WallValue(wall, true, pistol) > 0, "Bot saved for a better gun while running dry.");
	wall.weapon = W_THOMPSON;
	wall.cost = 1200;
	self.points = 1200;
	self.weapons[0].weapon_reserve = 32;
	Test_Assert(Bot_WallValue(wall, false, pistol) > 0, "An affordable automatic should replace the pistol.");
	Test_Assert(Bot_UpgradeReserve(wall, pistol) == 1200, "A door purchase must leave enough for the known upgrade.");
	Test_Assert(!Bot_UpgradeReserve(wall, Bot_Firepower(W_THOMPSON, 0)), "Bot reserved points for a redundant purchase.");
	float saved_round = rounds;
	rounds = 2;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.caution = 1;
	bot_test_plan.inside_danger = true;
	Test_Assert(Bot_KeepStarter(&bot_test_plan), "A cautious pro with pistol ammo should not buy an elective round-two rifle.");
	self.weapons[0].weapon_reserve = 0;
	Test_Assert(!Bot_KeepStarter(&bot_test_plan), "A pro running dry should be allowed to buy a rifle.");
	rounds = 8;
	self.weapon = self.weapons[0].weapon_id = W_THOMPSON;
	self.weapons[0].weapon_magazine = 20;
	self.weapons[0].weapon_reserve = 25;
	Test_Assert(Bot_WallValue(wall, false, Bot_Firepower(W_THOMPSON, 0), true) > 0,
		"Pro should value a nearby refill before the gun is critically low.");
	Test_Assert(!Bot_WallValue(wall, false, Bot_Firepower(W_THOMPSON, 0)),
		"Elective top-ups should stay pro-only.");
	rounds = saved_round;
	remove(wall);
	remove(self);
	self = saved_self;
};

void() Test_Bot_HoldFiringLane =
{
	entity saved_self = self;
	self = spawn();
	self.health = self.max_health = 100;
	self.weapon = self.weapons[0].weapon_id = W_KAR;
	self.weapons[0].weapon_magazine = 2;
	self.weapons[0].weapon_reserve = 25;
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.walktype = 2;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.pressure = '-240 0 0';
	bot_test_plan.nearest = 175;
	bot_test_plan.contact = Bot_ContactTime(enemy, bot_test_plan.nearest);
	Test_Assert(!Bot_ShouldEvade(&bot_test_plan), "Bot surrendered a clear firing lane to a slow walker.");
	bot_test_plan.crowded = true;
	Test_Assert(!Bot_ShouldEvade(&bot_test_plan), "A nearby ally forced a retreat before the bot could pursue supplies.");
	bot_test_plan.crowded = false;
	self.reload_delay = time + 2;
	self.weapon_anim_type = FIRE;
	bot_test_plan.contact = 1.4;
	Test_Assert(!Bot_ShouldEvade(&bot_test_plan), "A shot cooldown was mistaken for a long reload.");
	self.weapon_anim_type = RELOAD;
	Test_Assert(Bot_ShouldEvade(&bot_test_plan), "A reloading bot did not make extra room.");
	self.weapon_anim_type = self.reload_delay = 0;
	enemy.walktype = 5;
	bot_test_plan.contact = Bot_ContactTime(enemy, bot_test_plan.nearest);
	Test_Assert(Bot_ShouldEvade(&bot_test_plan), "Bot held its ground against a runner within a second of contact.");
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button5, "Bot started a top-off reload with a runner around the corner.");
	bot_test_plan.contact = 5;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button5, "Bot missed a safe reload window.");
	self.button5 = false;
	self.weapons[0].weapon_magazine = 1;
	bot_test_plan.kite_until = time + 1;
	bot_test_plan.target = enemy;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button5 && !self.button0, "Pro missed a safe reload while kiting with a target in sight.");
	bot_test_plan.nearest = 96;
	Test_Assert(Bot_ShouldEvade(&bot_test_plan), "A close attacker must override a stale time estimate.");
	remove(enemy);
	remove(self);
	self = saved_self;
};

void() Test_Bot_CloseDefense =
{
	entity saved_self = self;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[0].weapon_magazine = 8;
	self.health = 100;
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.health = 50;
	enemy.origin = '60 0 0';
	BotTest_ClearPlan();
	bot_test_plan.target = enemy;
	bot_test_plan.skill = BOT_PRO;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button6 && !self.button0 && bot_test_plan.move == '0 0 0', "Finish a wounded attacker in reach without advancing.");
	self.button6 = false;
	enemy.health = 800;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button6 && self.button0, "Bot tried to knife a healthy attacker instead of firing.");
	remove(enemy);
	remove(self);
	self = saved_self;
};

void() Test_Bot_DoorSavings =
{
	entity saved_self = self;
	float revision = bot_map_revision;
	float saved_power = isPowerOn;
	self = spawn();
	self.classname = "player";
	self.health = 100;
	self.bot_slot = 1;
	self.weapon = self.weapons[0].weapon_id = W_KAR;
	self.weapons[0].weapon_magazine = 5;
	self.weapons[0].weapon_reserve = 40;

	entity wall = spawn();
	wall.classname = "buy_weapon";
	wall.touch = WallWeapon_TouchTrigger;
	wall.cost = 1200;
	wall.weapon = W_THOMPSON;
	entity door = spawn();
	door.classname = "door_nzp_cost";
	door.owner = door;
	door.trigger_field = spawn();
	door.state = STATE_BOTTOM;
	door.cost = 750;
	entity machine = spawn();
	machine.classname = "power_switch";
	machine.touch = Power_Touch;

	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 99;
	bot_test_plan.search_after = time + 1;
	bot_places[0] = wall;
	bot_places[1] = door;
	bot_places[2] = machine;
	bot_place_count = 3;
	bot_known[0] = bot_known[1] = bot_known[2] = 1;
	bot_map_revision = 1;
	isPowerOn = false;

	// A failed path to the gun shouldn't turn the savings into door money.
	Bot_Avoid(&bot_test_plan, wall);
	self.points = 1300;
	bot_test_plan.destination = machine;
	bot_test_plan.blocked = true;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective != door && bot_known[0] > time, "Route cooldown released the upgrade budget.");
	self.points = 1950;
	bot_test_plan.destination = machine;
	bot_test_plan.blocked = true;
	bot_test_plan.avoided = world;
	bot_known[2] = 1;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == door, "Bot refused a door after saving enough for both purchases.");

	float saved_round = rounds;
	rounds = 2;
	machine.activated = true;
	bot_test_plan.objective = bot_test_plan.destination = world;
	bot_test_plan.blocked = false;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == door, "Pro ignored a known door with no remaining machine objective.");
	bot_test_plan.skill = BOT_REGULAR;
	bot_test_plan.objective = world;
	bot_known[1] = 0;
	door.origin = '6000 0 0';
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective != door, "Regular tried to open a door it hadn't discovered.");

	// Enough to open the first door towards the box, with the spin
	// still to earn. Keep this door outside the opportunistic range.
	rounds = 3;
	bot_map_revision = 0;
	door.origin = door.trigger_field.origin = '400 0 0';
	bot_known[1] = bot_known[2] = 1;
	machine.classname = "mystery";
	machine.touch = MBOX_Touch;
	machine.solid = SOLID_TRIGGER;
	machine.origin = '500 0 0';
	self.points = Door_Price(door) + MBOX_Price() - 1;
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.objective = world;
	bot_test_plan.destination = machine;
	bot_test_plan.blocked = true;
	Bot_Plan(&bot_test_plan);
	Test_Assert(bot_test_plan.objective == door, "Bot waited for the spin price before opening a route to the box.");
	rounds = saved_round;

	isPowerOn = saved_power;
	bot_map_revision = revision;
	bot_place_count = bot_known[0] = bot_known[1] = bot_known[2] = 0;
	bot_places[0] = bot_places[1] = bot_places[2] = world;
	remove(door.trigger_field);
	remove(door);
	remove(machine);
	remove(wall);
	remove(self);
	self = saved_self;
};

void() Test_Bot_WindowKnife =
{
	entity saved_self = self;
	float saved_round = rounds;
	rounds = 1;
	self = spawn();
	self.health = self.max_health = 100;
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.view_ofs = '0 0 20';
	entity window = spawn();
	window.classname = "window";
	window.targetname = "test_window";
	window.health = 3;
	window.hop_spot = self.origin + '40 0 0';
	entity enemy = spawn();
	enemy.classname = "ai_zombie";
	enemy.goalentity = window;
	enemy.outside = true;
	enemy.health = 150;
	enemy.origin = self.origin + '150 0 0';
	BotTest_ClearPlan();
	bot_test_plan.anchor = window;
	bot_test_plan.target = enemy;
	Test_Assert(!Bot_GuardWindow(&bot_test_plan), "Noob deliberately waited for a window knife kill.");
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(Bot_GuardPost(&bot_test_plan, enemy) == window, "Regular ignored a zombie at its own window.");
	window.hop_spot = self.origin + '450 0 0';
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "Regular crossed the room for a knife kill.");
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(Bot_GuardPost(&bot_test_plan, enemy) == window, "Pro missed a reachable window.");
	Test_Assert(Bot_RoundOneMelee(&bot_test_plan), "A pro should keep the round-one knife plan.");
	entity path = spawn();
	path.classname = "path_corner";
	path.target = window.targetname;
	enemy.goalentity = path;
	Test_Assert(Bot_GuardPost(&bot_test_plan, enemy) == window, "Pro failed to recognize the final approach.");
	path.target = "elsewhere";
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "Bot waited at a window on the wrong route.");
	enemy.goalentity = window;
	window.hop_spot = self.origin + '8 0 0';
	Test_Assert(Bot_GuardWindow(&bot_test_plan) && !self.button6 && !self.button0, "Bot swung or shot before the zombie arrived.");
	bot_test_plan.knife_until = time;
	Test_Assert(!Bot_GuardWindow(&bot_test_plan), "Bot waited indefinitely for a blocked knife hit.");
	bot_test_plan.inside_danger = true;
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "Window guard ignored an indoor threat.");
	bot_test_plan.inside_danger = false;
	enemy.outside = 2;
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "Climbing zombie counted as safely outside.");
	enemy.outside = true;
	window.health = 0;
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "Bot trusted a broken barricade.");
	window.health = 3;
	enemy.health = 300;
	Test_Assert(!Bot_GuardPost(&bot_test_plan, enemy), "Bot planned a knife kill against a tough zombie.");

	// Exercise the actual knife trace from standing room in the test map.
	float saved_solid = saved_self.solid;
	saved_self.solid = SOLID_NOT;
	setorigin(self, saved_self.origin);
	vector heading = '1 0 0';
	vector eye = self.origin + self.view_ofs;
	for (float i = 0; i < 4; i++) {
		traceline(eye, eye + heading * 88, false, self);
		if (trace_fraction == 1)
			break;
		heading = [-heading_y, heading_x, 0];
	}
	self.v_angle = vectoangles(heading);
	window.hop_spot = self.origin;
	enemy.health = 150;
	enemy.solid = SOLID_BBOX;
	setsize(enemy, '-12 -12 -24', '12 12 28');
	setorigin(enemy, self.origin + heading * 72);
	bot_test_plan.knife_until = time + 1;
	Bot_GuardWindow(&bot_test_plan);
	Test_Assert(self.button6 && !self.button0, "Pro failed to knife a target through an intact barricade.");
	float saved_hostile_count = bot_hostile_count;
	entity saved_hostile = bot_hostiles[0];
	bot_hostile_count = 1;
	bot_hostiles[0] = enemy;
	enemy.iszomb = true;
	enemy.aistatus = "1";
	bot_test_plan.target = world;
	self.button6 = false;
	Bot_GuardWindow(&bot_test_plan);
	Test_Assert(self.button6 && bot_test_plan.target == enemy, "A pro should check the window when no gun target was acquired.");
	bot_test_plan.skill = BOT_REGULAR;
	bot_test_plan.target = world;
	self.button6 = false;
	Bot_GuardWindow(&bot_test_plan);
	Test_Assert(self.button6 && bot_test_plan.target == enemy, "A regular should knife a nearby attacker at its window.");
	enemy.outside = false;
	bot_test_plan.nearest = 72;
	self.button6 = false;
	Test_Assert(Bot_OpeningKnife(&bot_test_plan) && self.button6, "A regular should knife an isolated indoor walker.");
	entity second_walker = spawn();
	second_walker.classname = "ai_zombie";
	second_walker.health = 150;
	second_walker.iszomb = true;
	second_walker.aistatus = "1";
	second_walker.origin = self.origin + '0 100 0';
	entity saved_second = bot_hostiles[1];
	bot_hostiles[1] = second_walker;
	bot_hostile_count = 2;
	self.button0 = self.button6 = false;
	Test_Assert(!Bot_OpeningKnife(&bot_test_plan) && !self.button6, "A second close walker should delay the knife attempt.");
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button0, "A regular should not shoot the indoor walker while waiting for a knife opening.");
	bot_test_plan.skill = BOT_PRO;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button0, "A pro should not shoot the indoor walker while waiting for a knife opening.");
	bot_hostiles[1] = saved_second;
	bot_hostile_count = 1;
	remove(second_walker);
	enemy.outside = true;
	bot_test_plan.skill = BOT_REGULAR;
	// A quiet old post should not prevent a move to a live lane.
	entity quiet_window = spawn();
	quiet_window.classname = "window";
	quiet_window.health = 5;
	quiet_window.hop_spot = self.origin;
	window.hop_spot = self.origin + heading * 280;
	window.origin = window.hop_spot + heading * 40;
	setorigin(enemy, window.origin + heading * 30);
	bot_test_plan.anchor = quiet_window;
	bot_test_plan.knife_target = world;
	self.button6 = false;
	float saved_path_time = bot_path_time;
	bot_path_time = time + 1;
	Test_Assert(Bot_GuardWindow(&bot_test_plan) && bot_test_plan.anchor == window && !self.button0,
		"Regular should move to the occupied window with the knife ready.");
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.anchor = quiet_window;
	bot_test_plan.knife_target = world;
	Test_Assert(Bot_GuardWindow(&bot_test_plan) && bot_test_plan.anchor == window && !self.button0,
		"Pro should move to the occupied window with the knife ready.");
	bot_path_time = saved_path_time;
	bot_test_plan.anchor = window;
	bot_test_plan.knife_target = enemy;
	bot_test_plan.knife_until = time + 1;
	window.hop_spot = self.origin;
	setorigin(enemy, self.origin + heading * 72);
	remove(quiet_window);
	bot_hostiles[0] = saved_hostile;
	bot_hostile_count = saved_hostile_count;
	self.button6 = false;
	entity blocker = spawn();
	blocker.solid = SOLID_BBOX;
	setsize(blocker, '-8 -8 -24', '8 8 32');
	setorigin(blocker, self.origin + heading * 32);
	Bot_GuardWindow(&bot_test_plan);
	Test_Assert(!self.button6, "Bot tried to knife through a solid obstacle.");
	setorigin(enemy, self.origin + heading * 64);
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(Bot_GuardWindow(&bot_test_plan) && bot_test_plan.action == "window retreat" && !self.button6,
		"A regular should back away when the boards block its knife inside swipe range.");
	Test_Assert(bot_test_plan.window_safe_after > time, "A blocked knife should delay the next approach.");
	bot_hostiles[0] = enemy;
	bot_hostile_count = 1;
	enemy.is_attacking = true;
	enemy.swipe_end_time = time + 1.1;
	self.health = 40;
	Bot_Observe(&bot_test_plan);
	Test_Assert(bot_test_plan.window_safe_after > enemy.swipe_end_time && Bot_RetreatFromWindow(&bot_test_plan),
		"A wounded regular should retreat through the end of the zombie's swipe sequence.");
	setorigin(enemy, self.origin + heading * 96);
	bot_test_plan.move = '0 0 0';
	Test_Assert(Bot_RetreatFromWindow(&bot_test_plan) && bot_test_plan.move == '0 0 0',
		"A regular should wait outside swipe range until the attack ends.");
	bot_hostiles[0] = saved_hostile;
	bot_hostile_count = saved_hostile_count;
	rounds = saved_round;
	saved_self.solid = saved_solid;
	remove(blocker);
	remove(path);
	remove(enemy);
	remove(window);
	remove(self);
	self = saved_self;
};

void() Test_Bot_EscapeMemory =
{
	entity saved_self = self;
	self = spawn();
	BotTest_ClearPlan();
	bot_test_plan.trap = self.origin + '100 0 0';
	bot_test_plan.trap_until = time + 2;
	Test_Assert(!Bot_RemembersTrap(&bot_test_plan, '1 0 0'), "Noob used tactical route memory.");
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(Bot_RemembersTrap(&bot_test_plan, '1 0 0'), "Regular forgot a recent dead end.");
	Test_Assert(!Bot_RemembersTrap(&bot_test_plan, '-1 0 0'), "Bot avoided the route away from a trap.");
	bot_test_plan.trap_until = time;
	Test_Assert(!Bot_RemembersTrap(&bot_test_plan, '1 0 0'), "Expired corner memory still affected movement.");
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.trap_until = time + 6;
	float revision = bot_map_revision;
	bot_map_revision++;
	bot_test_plan.map_revision = revision;
	self.bot_slot = 1;
	Bot_UpdateAccess(&bot_test_plan);
	Test_Assert(!Bot_RemembersTrap(&bot_test_plan, '1 0 0'), "Bot kept a stale dead end after a door opened.");
	bot_map_revision = revision;

	entity ally = spawn();
	ally.classname = "player";
	ally.health = 100;
	ally.origin = self.origin + '64 0 0';
	bot_count = 1;
	bots[0].actor = ally;
	bots[0].move = '0 1 0';
	Test_Assert(Bot_LaneOccupied('0 1 0') && !Bot_LaneOccupied('0 -1 0'), "Bot missed the lane a teammate was entering.");
	ally.downed = true;
	Test_Assert(!Bot_LaneOccupied('0 1 0'), "Bot yielded a running lane to a downed teammate.");
	bot_state empty = {};
	bots[0] = empty;
	bot_count = 0;
	remove(ally);
	remove(self);
	self = saved_self;
};

void() Test_Bot_BoxDecision =
{
	entity saved_self = self;
	float saved_round = rounds;
	self = spawn();
	self.classname = "player";
	self.bot_slot = 1;
	self.health = 100;
	self.points = 2000;
	self.weapon = self.weapons[0].weapon_id = W_PORTER;
	self.weapons[0].weapon_magazine = 10;
	self.weapons[1].weapon_id = W_COLT;
	entity box = spawn();
	box.classname = "mystery";
	box.touch = MBOX_Touch;
	box.solid = SOLID_TRIGGER;
	box.owner = saved_self;
	box.boxstatus = 1;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 9;
	bot_test_plan.objective = box;
	Test_Assert(!Bot_BoxValue(&bot_test_plan, box, 10), "Bot targeted another player's spin.");
	box.owner = self;
	Test_Assert(Bot_BoxValue(&bot_test_plan, box, 10) > 0, "Bot forgot its own spin.");
	Bot_PlayBox(&bot_test_plan, box);
	Test_Assert(!self.button7, "Bot reached into the box before the result.");
	box.boxstatus = 2;
	box.boxweapon = spawn();
	box.boxweapon.weapon = W_MG;
	Bot_PlayBox(&bot_test_plan, box);
	Test_Assert(self.button4 && !self.button7, "Pro should holster the upgraded ray gun before taking an MG.");
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[1].weapon_id = W_PORTER;
	Test_Assert(Bot_BoxChoice(&bot_test_plan, W_MG) == BOT_TAKE, "Pro passed up a replacement for a pistol.");
	self.weapon = self.weapons[0].weapon_id = W_MG;
	Test_Assert(Bot_BoxChoice(&bot_test_plan, W_KAR) == BOT_PASS, "Pro traded a crowd weapon for a starter rifle.");
	bot_test_plan.skill = BOT_NOOB;
	Test_Assert(Bot_BoxChoice(&bot_test_plan, W_KAR) == BOT_TAKE, "Noob used pro box evaluation.");
	box.boxstatus = 0;
	box.owner = world;
	rounds = 5;
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.knows_box = true;
	self.weapon = self.weapons[0].weapon_id = W_GUT;
	self.weapons[1].weapon_id = W_COLT;
	bot_test_plan.caution = 1;
	float cautious = Bot_BoxValue(&bot_test_plan, box, 10);
	Test_Assert(cautious > 0, "An upgraded shotgun should not remove interest in upgrading the backup.");
	bot_test_plan.caution = -1;
	Test_Assert(Bot_SavingForBox(&bot_test_plan) && Bot_BoxValue(&bot_test_plan, box, 10) > cautious,
		"Aggressive pros should value the box more than cautious pros with the same guns.");
	bot_test_plan.box_rolls = 1;
	Test_Assert(!Bot_SavingForBox(&bot_test_plan), "A first spin should release the early savings plan.");
	self.weapons[0].weapon_reserve = 40;
	float stocked = Bot_BoxUpgradeValue(&bot_test_plan);
	self.weapons[0].weapon_reserve = 0;
	self.weapons[0].weapon_magazine = 0;
	Test_Assert(Bot_BoxUpgradeValue(&bot_test_plan) > stocked, "An aggressive bot should consider gambling when it runs out of ammo.");
	float saved_left = Remaining_Zombies;
	float saved_transition = round_changetime;
	float saved_spawn = spawn_time;
	Remaining_Zombies = 3;
	round_changetime = spawn_time = 0;
	bot_test_plan.contact = 8;
	Test_Assert(Bot_PurchaseWindow(&bot_test_plan, false), "An aggressive pro should use the last few zombies as a shopping window.");
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_PurchaseWindow(&bot_test_plan, false) && Bot_PurchaseWindow(&bot_test_plan, true), "A regular should wait for the transition unless the purchase is urgent.");
	Remaining_Zombies = 0;
	Test_Assert(Bot_PurchaseWindow(&bot_test_plan, false), "A regular should shop during the transition.");
	Remaining_Zombies = saved_left;
	round_changetime = saved_transition;
	spawn_time = saved_spawn;
	remove(box.boxweapon);
	remove(box);
	remove(self);
	self = saved_self;
	rounds = saved_round;
};

void() Test_Bot_TrapJudgment =
{
	entity saved_self = self;
	self = spawn();
	self.classname = "player";
	self.health = 100;
	entity control = spawn();
	control.state = 1;
	control.origin = self.origin;
	entity ally = spawn();
	ally.classname = "player";
	ally.origin = self.origin + '60 0 0';
	bot_trap_count = 1;
	bot_traps[0].control = control;
	bot_traps[0].low = self.origin + '32 -32 -32';
	bot_traps[0].high = self.origin + '96 32 32';
	BotTest_ClearPlan();
	bot_test_plan.side = 1;
	Test_Assert(Bot_TrapClear(&bot_test_plan, 0), "Noob checked teammates before using a trap.");
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_TrapClear(&bot_test_plan, 0), "Regular endangered a teammate standing in the field.");
	ally.origin = self.origin + '120 0 0';
	ally.velocity = '-180 0 0';
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(!Bot_TrapClear(&bot_test_plan, 0), "Pro missed an incoming teammate.");
	bot_test_plan.move = '1 0 0';
	Bot_AvoidFields(&bot_test_plan);
	Test_Assert(bot_test_plan.move != '1 0 0', "Pro ran into a live field.");
	bot_test_plan.skill = BOT_NOOB;
	bot_test_plan.risk_trap = true;
	bot_test_plan.move = '1 0 0';
	Bot_AvoidFields(&bot_test_plan);
	Test_Assert(bot_test_plan.move == '1 0 0', "Noob rerolled a mistake in the same encounter.");
	bot_test_plan.risk_trap = false;
	Bot_AvoidFields(&bot_test_plan);
	Test_Assert(bot_test_plan.move != '1 0 0', "Noob always ignored live traps.");
	control.state = 0;
	Bot_AvoidFields(&bot_test_plan);
	Test_Assert(!bot_test_plan.encounter, "Trap encounter persisted after shutdown.");

	float saved_round = rounds;
	float saved_remaining = Remaining_Zombies;
	float saved_count = bot_hostile_count;
	entity saved_first = bot_hostiles[0];
	entity saved_second = bot_hostiles[1];
	entity first = spawn();
	entity second = spawn();
	first.iszomb = second.iszomb = true;
	first.health = second.health = 100;
	first.aistatus = second.aistatus = "1";
	first.origin = self.origin + '125 0 0';
	second.origin = self.origin + '155 0 0';
	bot_hostiles[0] = first;
	bot_hostiles[1] = second;
	bot_hostile_count = 2;
	rounds = Remaining_Zombies = 10;
	control.touch = zapper_touch;
	control.origin = self.origin + '20 0 0';
	bot_test_plan.combat_switch = control;
	bot_test_plan.next_combat_switch = time + 0.45;
	bot_test_plan.move = '1 0 0';
	bot_test_plan.nearest = 125;
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_UsePassingTrap(&bot_test_plan) && !self.button7, "Regular tried the pro retreat tactic.");
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(!Bot_UsePassingTrap(&bot_test_plan) && !self.button7, "Pro used a switch with a teammate approaching the field.");
	ally.velocity = '0 0 0';
	Test_Assert(Bot_UsePassingTrap(&bot_test_plan) && self.button7 && self.last_looked_ent == control,
		"Pro skipped a usable switch on its retreat.");
	bot_hostiles[0] = saved_first;
	bot_hostiles[1] = saved_second;
	bot_hostile_count = saved_count;
	rounds = saved_round;
	Remaining_Zombies = saved_remaining;
	remove(first);
	remove(second);
	bot_trap_count = 0;
	bot_traps[0].control = world;
	remove(control);
	remove(ally);
	remove(self);
	self = saved_self;
};

void() Test_Bot_LoadedBackup =
{
	entity saved_self = self;
	self = spawn();
	self.weapon = self.weapons[0].weapon_id = W_TRENCH;
	self.weapons[0].weapon_reserve = 20;
	self.weapons[1].weapon_id = W_THOMPSON;
	self.weapons[1].weapon_magazine = 18;
	BotTest_ClearPlan();
	bot_test_plan.contact = 1;
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_SwitchBackup(&bot_test_plan), "Regular used the pro reload tactic.");
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(Bot_SwitchBackup(&bot_test_plan), "Pro ignored a loaded backup under pressure.");
	self.weapons[1].weapon_magazine = 0;
	Test_Assert(!Bot_SwitchBackup(&bot_test_plan), "Pro swapped to an empty backup.");
	remove(self);
	self = saved_self;
};

void() Test_Bot_WallLoadout =
{
	entity saved_self = self;
	float saved_round = rounds;
	float saved_skill = bots[0].skill;
	rounds = 5;
	self = spawn();
	self.bot_slot = 1;
	bots[0].skill = BOT_PRO;
	self.weapon = self.weapons[0].weapon_id = W_TRENCH;
	self.weapons[0].weapon_magazine = 6;
	self.weapons[0].weapon_reserve = 32;
	self.weapons[1].weapon_id = W_COLT;
	self.weapons[1].weapon_magazine = 8;
	entity wall = spawn();
	wall.weapon = W_BAR;
	wall.cost = 1400;
	wall.touch = WallWeapon_TouchTrigger;
	self.points = 1400;
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_PRO;
	bot_test_plan.contact = 5;
	float power = Bot_Firepower(self.weapon, 0);
	Test_Assert(Bot_WallValue(wall, false, power, true) > 0, "A pro should buy a BAR even with a loaded Trench Gun.");
	Test_Assert(Bot_UseWall(&bot_test_plan, wall, '20 0 0', 80) && self.button4 && !self.button7,
		"The pro should draw the Colt before buying the BAR.");
	Test_Assert(!Bot_CanBuyWallWeapon(self, wall), "The purchase must reject a pro holding the gun they intend to keep.");
	self.button4 = false;
	self.weapon = self.weapons[0].weapon_id = W_COLT;
	self.weapons[1].weapon_id = W_TRENCH;
	Test_Assert(Bot_UseWall(&bot_test_plan, wall, '20 0 0', 80) && !self.button4 && self.button7,
		"The pro should buy the BAR once the expendable slot is held.");
	Test_Assert(Bot_CanBuyWallWeapon(self, wall), "The transaction should accept the selected replacement.");
	self.weapon = self.weapons[0].weapon_id = W_BAR;
	wall.weapon = W_KAR;
	Test_Assert(Bot_WallChoice(wall) == BOT_PASS, "A starter rifle should not replace either half of the loadout.");
	remove(wall);
	remove(self);
	self = saved_self;
	bots[0].skill = saved_skill;
	rounds = saved_round;
};

void() Test_Bot_HeadshotSelection =
{
	BotTest_ClearPlan();
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(Bot_WantsHead(&bot_test_plan, false, true, 8, true), "A regular should aim for a clear head when the spread settles.");
	Test_Assert(!Bot_WantsHead(&bot_test_plan, false, true, 15, true), "A regular should favor a body shot while the spread is wide.");
	bot_test_plan.skill = BOT_PRO;
	Test_Assert(Bot_WantsHead(&bot_test_plan, false, true, 15, true), "A pro should take a viable headshot sooner.");
	bot_test_plan.retry_head = time + 0.25;
	Test_Assert(!Bot_WantsHead(&bot_test_plan, false, true, 8, true), "A blocked head should get a brief retry delay.");
	Test_Assert(Bot_WantsHead(&bot_test_plan, false, true, 8, false), "A new target should get its own headshot check.");
	bot_test_plan.retry_head = time;
	Test_Assert(Bot_WantsHead(&bot_test_plan, false, true, 8, true), "A pro should retry the head on the same target after the delay.");
};

void() Test_Bot_CircuitClearance =
{
	BotTest_ClearPlan();
	bot_test_plan.kite_threat_count = 2;
	bot_test_plan.kite_threats[0] = '150 12 0';
	bot_test_plan.kite_threats[1] = '330 80 0';
	Test_Assert(Bot_CircuitClearance(&bot_test_plan, '0 0 0', '300 0 0') == 12,
		"An enemy half way down the route must count as a threat.");
	Test_Assert(Bot_CircuitClearance(&bot_test_plan, '0 100 0', '300 100 0') > 34,
		"A route that goes around the enemy should leave more room.");
	bot_test_plan.kite_threat_count = 1;
	bot_test_plan.kite_threats[0] = '180 60 0';
	bot_test_plan.kite_threat_velocity[0] = '0 -160 0';
	Test_Assert(Bot_CircuitClearance(&bot_test_plan, '0 0 0', '300 0 0') < 12,
		"An attacker crossing the lane should affect route choice before reaching it.");
	bot_test_plan.kite_threat_velocity[0] = '0 160 0';
	Test_Assert(Bot_CircuitClearance(&bot_test_plan, '0 0 0', '300 0 0') == 60,
		"An attacker leaving the lane should not be predicted to cross it.");

	bot_test_plan.kite_recent[0] = 2;
	bot_test_plan.kite_recent_until[0] = time + 4;
	Test_Assert(Bot_CircuitRecent(&bot_test_plan, 2), "A bot should avoid retrying the same turn immediately.");
	Test_Assert(!Bot_CircuitRecent(&bot_test_plan, 3), "A nearby exit should remain available.");
	bot_test_plan.kite_recent_until[0] = time;
	Test_Assert(!Bot_CircuitRecent(&bot_test_plan, 2), "A bot should be able to complete another circuit.");
};

void() Test_Bot_CircuitClosedBranch =
{
	entity gate = spawn();
	for (float i = 0; i < 4; i++) {
		bot_kite_nodes[500 + i].present = true;
	}
	bot_kite_nodes[501].count = bot_kite_nodes[502].count = 2;
	bot_kite_nodes[501].links[0] = 500;
	bot_kite_nodes[501].links[1] = 502;
	bot_kite_nodes[502].links[0] = 501;
	bot_kite_nodes[502].links[1] = 503;
	bot_kite_nodes[503].gated = true;
	bot_kite_nodes[503].door = gate;
	bot_kite_nodes[503].count = 2;
	bot_kite_nodes[503].links[0] = 502;
	bot_kite_nodes[503].links[1] = 500;

	gate.state = STATE_BOTTOM;
	Test_Assert(Bot_CircuitDeadEnd(500, 501), "The closed gate should make the intervening corridor a dead end.");
	gate.state = STATE_TOP;
	bot_kite_nodes[500].count = 2;
	bot_kite_nodes[500].links[0] = 503;
	bot_kite_nodes[500].links[1] = 501;
	Test_Assert(!Bot_CircuitDeadEnd(500, 501), "Opening the gate should make the circuit usable.");
	for (float i = 0; i < 4; i++) {
		bot_kite_nodes[500 + i].present = false;
		bot_kite_nodes[500 + i].count = 0;
	}
	bot_kite_nodes[503].gated = false;
	bot_kite_nodes[503].door = world;
	remove(gate);
};

void() Test_Bot_InstaKillDefense =
{
	entity saved_self = self;
	float saved_insta = instakill_finished;
	self = spawn();
	self.health = self.max_health = 100;
	self.weapons[0].weapon_magazine = 12;
	entity threat = spawn();
	threat.classname = "ai_zombie";
	threat.health = 1500;
	threat.origin = self.origin + '100 0 0';
	BotTest_ClearPlan();
	bot_test_plan.target = threat;
	bot_test_plan.nearest = 100;
	bot_test_plan.kite_threat_count = 1;
	bot_test_plan.skill = BOT_PRO;
	instakill_finished = time + 5;
	Test_Assert(Bot_CanClearRush(&bot_test_plan), "A pro should use Insta-Kill against a visible attacker.");
	bot_test_plan.kite_threat_count = 3;
	Test_Assert(!Bot_CanClearRush(&bot_test_plan), "Insta-Kill should not make a surrounded bot hold still.");
	bot_test_plan.kite_threat_count = 1;
	threat.origin = self.origin + '350 0 0';
	Test_Assert(!Bot_CanClearRush(&bot_test_plan), "A shot across the room will not clear the nearby attacker.");
	threat.origin = self.origin + '100 0 0';
	bot_test_plan.skill = BOT_REGULAR;
	Test_Assert(!Bot_CanClearRush(&bot_test_plan), "Regulars should keep using their usual retreat behavior.");
	instakill_finished = saved_insta;
	remove(threat);
	remove(self);
	self = saved_self;
};

void() Test_Bot_WeaponRange =
{
	entity saved_self = self;
	self = spawn();
	self.stance = PLAYER_STANCE_STAND;
	self.weapon = self.weapons[0].weapon_id = W_TRENCH;
	self.weapons[0].weapon_magazine = 6;
	entity zombie = spawn();
	zombie.health = 1000;
	zombie.origin = '650 0 0';

	BotTest_ClearPlan();
	bot_test_plan.target = zombie;
	bot_test_plan.contact = 1.5;
	bot_test_plan.skill = BOT_NOOB;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button0, "Noob should still take poor long-range shots.");

	self.button0 = self.button8 = false;
	bot_test_plan.skill = BOT_REGULAR;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button0, "Regular wasted a shell across the room.");

	bot_test_plan.skill = BOT_PRO;
	self.zoom = 1;
	Bot_Fight(&bot_test_plan);
	Test_Assert(!self.button0, "Aiming a shotgun should not make it a long-range weapon.");

	self.zoom = 0;
	self.button4 = false;
	self.weapons[1].weapon_id = W_THOMPSON;
	self.weapons[1].weapon_magazine = 20;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button4 && !self.button0, "Pro should switch to the loaded longer-range gun.");

	self.weapons[1].weapon_id = 0;
	self.button4 = false;
	zombie.origin = '135 0 0';
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button0, "Pro failed to fire a shotgun at an attacker within range.");

	self.button0 = self.button8 = false;
	self.weapon = self.weapons[0].weapon_id = W_THOMPSON;
	self.cur_spread = WepDef_WeaponMaxSpread(self.weapon, self.stance);
	zombie.origin = '800 0 0';
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button8 && !self.button0, "Pro should wait for ADS instead of spending an inaccurate burst.");
	self.zoom = 1;
	Bot_Fight(&bot_test_plan);
	Test_Assert(self.button0, "Pro withheld a shot after ADS brought it into range.");
	remove(zombie);
	remove(self);
	self = saved_self;
};
