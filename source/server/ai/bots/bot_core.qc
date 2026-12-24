/*
	server/ai/bots/bot_core.qc

	Co-op bot state, input and client commands.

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

#define BOT_LIMIT 7
#define BOT_NOOB 0
#define BOT_REGULAR 1
#define BOT_PRO 2
#define BOT_INTERVAL 0.10
#define BOT_PLACES 96
#define BOT_HOSTILES 32

var struct bot_state {
	entity actor;
	float skill;
	float caution;		// -1 aggressive, 0 balanced, 1 cautious
	float next_decision;
	float next_throw;
	vector throw_point;
	entity grenade;
	float next_plan;
	float next_spin;
	float box_rolls;
	float box_retry_until;
	float box_upgrade;
	float recover_perks_until;
	float knows_box;
	entity repair_for;
	float next_loadout;
	entity jug;
	entity pack;
	entity encounter;
	float risk_trap;
	string action;

	entity target;
	vector last_seen;
	float remember_until;
	float search_after;
	float fire_after;
	float headshot;
	float retry_head;
	entity masked_targets[3];
	float retry_targets;
	entity knife_target;
	float knife_until;
	entity window_threat;
	float window_safe_after;
	float inside_danger;
	float nearest;
	float crowded;
	vector pressure;
	float contact;
	float rescue_contact;
	entity rescue;		// revive_trigger, never the player edict
	entity cover;
	float retry_rescue;
	float next_fizz;

	entity objective;
	entity destination;	// blocked long-term goal beyond a door
	float blocked;
	float map_revision;
	float door_face;
	vector entry;
	vector exit_point;
	float cross_until;
	float next_explore;
	entity anchor;
	entity avoided;
	float avoid_until;
	float give_up;
	vector goal_origin;
	entity scout;
	float next_scout;
	float familiar;
	float cursor;

	entity route;
	vector waypoint;
	vector following;
	float next_path;
	vector previous_origin;
	float check_progress;
	float sidestep;
	float side;
	float next_escape;
	vector kite_heading;
	float kite_until;
	float bail_until;
	float next_bail;
	vector bail_heading;
	float kite_turn;
	float kite_node;
	float kite_previous;
	float kite_blocked;
	float kite_blocked_until;
	float kite_route_until;
	float next_kite_route;
	float kite_sprint_until;
	float kite_fire_until;
	float kite_threat_count;
	vector kite_threats[4];
	vector kite_threat_velocity[4];
	float kite_recent[3];
	float kite_recent_until[3];
	float kite_history_cursor;
	float next_combat_drop;
	entity combat_drop;
	float next_combat_switch;
	entity combat_switch;
	vector trap;
	float trap_until;
	vector move;
};

bot_state bots[BOT_LIMIT];
entity bot_host;
entity bot_places[BOT_PLACES];
float bot_place_count;
float bot_known[BOT_LIMIT * BOT_PLACES];
entity bot_hostiles[BOT_HOSTILES];
float bot_hostile_count;
float bot_scan_time;
float bot_team_time;
float bot_path_time;
float bot_turn;
float bot_catchup_round;
float bot_catchup_until;

void(float caution) Bot_StartLastZombieHold =
{
	if (bot_catchup_round == rounds)
		return;
	bot_catchup_round = rounds;
	bot_catchup_until = time + 180 - caution * 60;
};

vector(entity item) Bot_Center =
{
	return item.origin + (item.mins + item.maxs) * 0.5;
};

float(entity actor) Bot_Alive =
{
	return actor.classname == "player" && actor.health > 0 && !actor.downed && !actor.is_spectator;
};

float(entity enemy) Bot_Hostile =
{
	return enemy.iszomb && enemy.health > 0 && enemy.aistatus == "1";
};

float(entity machine) Bot_HasUpgrade =
{
	return machine.classname == "perk_pap" && machine.papState && machine.host == self;
};

float(entity actor) Bot_PrecisionAim =
{
	if (!actor.bot_slot || rounds < 5)
		return false;
	bot_state *bot = &bots[actor.bot_slot - 1];
	return bot->skill == BOT_PRO || (bot->skill == BOT_REGULAR && bot->headshot && (actor.zoom == 1 || actor.zoom == 2));
};

float(float gun, float tier) Bot_BoxRating;
float(vector direction) Bot_CanStep;
float() Bot_SaveLastZombie;
float(bot_state *bot) Bot_KeepStarter;
float() BotChat_Holding;
entity(bot_state *bot) BotChat_DoorGoal;
float(entity box) BotChat_OwnsBoxTurn;
float(entity box) BotChat_WantsBox;
float(bot_state *bot) BotChat_PrepareAmmo;
float() BotChat_LeaveNuke;
float(entity drop) BotChat_DelayAmmo;
void(entity drop, entity observer) BotChat_AmmoWindow;
void(entity actor, entity box, float gun) BotChat_BoxPassed;
void(entity rescuer, entity patient, float abort) BotChat_Rescue;
float() BotChat_DoorPaused;
void(bot_state *bot) BotChat_Shop;
entity() BotChat_BoxGoal;
void(entity drop) BotChat_SawNuke;
entity human_windows[MAX_CLIENT_SLOTS];
entity human_players[MAX_CLIENT_SLOTS];
float human_count;

//
// Bot_CheckWindows()
// Claim only the nearest post. A player passing between two windows
// shouldn't reserve both of them.
//
void() Bot_CheckWindows =
{
	human_count = 0;
	entity player = world;
	while (human_count < MAX_CLIENT_SLOTS && (player = find(player, classname, "player"))) {
		if (player.bot_slot || !Bot_Alive(player))
			continue;
		float best = 104 * 104;
		entity post = world;
		for (float i = 0; i < bot_place_count; i++) {
			entity window = bot_places[i];
			if (window.classname != "window" || window.health <= 0)
				continue;
			vector delta = window.hop_spot - player.origin;
			float distance = delta * delta;
			if (distance < best && fabs(delta_z) < 56) {
				best = distance;
				post = window;
			}
		}
		if (post) {
			traceline(player.origin + player.view_ofs, post.hop_spot + '0 0 12', true, player);
			if (trace_fraction < 1 && trace_ent != post)
				post = world;
		}
		if (!post)
			continue;
		human_players[human_count] = player;
		human_windows[human_count++] = post;
	}
};

float(bot_state *bot, entity window) Bot_YieldWindow =
{
	if (!bot->skill || !window || window.health <= 0)
		return false;
	for (float i = 0; i < human_count; i++) {
		if (human_windows[i] == window && Bot_Alive(human_players[i]))
			return true;
	}
	return false;
};

#include "bot_combat.qc"
void(bot_state *bot, entity goal) Bot_Blocked;
#include "bot_navigation.qc"
#include "bot_traps.qc"
#include "bot_rescue.qc"
#include "bot_goals.qc"
#include "bot_chat.qc"
#include "bot_equipment.qc"

float() Bot_SaveLastZombie =
{
	if (rounds < 3 || Remaining_Zombies != 1)
		return false;
	if (bot_catchup_round == rounds && time >= bot_catchup_until)
		return false;
	for (float i = 0; i < bot_count; i++) {
		if (bots[i].skill != BOT_PRO || !Bot_Alive(bots[i].actor))
			continue;
		entity goal = bots[i].objective;
		if (bot_catchup_round == rounds && bots[i].box_retry_until > time)
			return true;
		if (goal.touch != PAP_Touch && goal.touch != touch_perk &&
			goal.touch != Power_Touch && goal.touch != MBOX_Touch && !bots[i].repair_for)
			continue;
		Bot_StartLastZombieHold(bots[i].caution);
		return true;
	}
	return false;
};

float(bot_state *bot) Bot_ShouldEvade =
{
	// Hold the lane until the horde is close enough to cut off the retreat.
	float retreat = 0.7 + bot->skill * 0.18 + bot->caution * 0.2;
	if (self.health < self.max_health || (self.weapon_anim_type == RELOAD && self.reload_delay > time))
		retreat += 0.5;
	else if (self.fire_delay > time)
		retreat += clamp(self.fire_delay - time, 0, 0.35);

	return bot->nearest < 108 || (bot->contact < retreat && bot->pressure != '0 0 0');
};

float(bot_state *bot) Bot_CanClearRush =
{
	// Insta-Kill can clear a blocked exit if only a few zombies are close.
	if (bot->skill != BOT_PRO || instakill_finished <= time)
		return false;
	return !self.isBuying && !self.sprinting && self.health >= self.max_health * 0.65 &&
		bot->target.classname == "ai_zombie" && !bot->target.outside &&
		bot->target.health > 0 && bot->nearest > 62 && bot->nearest < 180 &&
		vlen(bot->target.origin - self.origin) < 195 &&
		bot->kite_threat_count <= 2 && self.weapons[0].weapon_magazine > 0 &&
		self.weapon_anim_type != RELOAD && self.fire_delay <= time;
};

//
// Bot_Decide(bot)
// Choose movement and actions for the next decision interval.
//
void(bot_state *bot) Bot_Decide =
{
	bot->next_decision = time + BOT_INTERVAL;
	if (bot->kite_sprint_until && time >= bot->kite_sprint_until) {
		bot->kite_sprint_until = 0;
		self.sprintflag = false;
		W_SprintStop();
	}
	self.button3 = self.button_tactical = false;
	self.button0 = self.button4 = self.button5 = self.button6 = self.button7 = self.button8 = false;
	self.last_looked_ent = world;
	bot->move = '0 0 0';

	if (self.map_control_flags & PLAYER_CONTROL_FROZEN) {
		bot->action = "frozen";
		return;
	}

	if (Bot_YieldWindow(bot, bot->anchor)) {
		if (bot->objective == bot->anchor)
			bot->objective = world;
		bot->anchor = bot->knife_target = world;
		bot->next_plan = 0;
	}
	Bot_Observe(bot);
	Bot_UpdateAccess(bot);
	if (self.downed) {
		bot->action = "down";
		bot->rescue = bot->objective = bot->destination = world;
		bot->blocked = bot->cross_until = 0;
		Bot_Fight(bot);
		return;
	}

	if (Bot_RetreatFromWindow(bot) || Bot_Throw(bot) || Bot_Rescue(bot))
		return;
	if (BotChat_KeepZombie(bot))
		return;
	if (BotChat_PrepareAmmo(bot))
		self.button5 = true;
	if (self.craft.station && bot->contact > 1.5) {
		bot->action = "craft";
		self.button7 = Bot_Face(Bot_Center(self.craft.station), 65);
		return;
	}

	if (bot->skill == BOT_PRO && rounds == 2 && !bot->inside_danger &&
		self.weapon && self.weapon != SPAWN_START_WEAPON && !WepDef_IsTemporary(self.weapon) && !self.isBuying &&
		self.weapons[1].weapon_id == SPAWN_START_WEAPON && self.weapons[1].weapon_magazine >= getWeaponMag(SPAWN_START_WEAPON) &&
		game_modifiers.gameplay.player.can_use_melee && !cvar("sv_headshotonly") &&
		time >= self.switch_delay && !self.new_anim_stop) {
		self.button4 = !(self.semi_actions & SEMIACTION_WEAPONSWAP);
		return;
	}
	if (Bot_OpeningEconomy(bot) && Bot_GuardWindow(bot))
		return;
	if (Bot_OpeningKnife(bot))
		return;

	// Make room for a knife attempt when an attacker is inside and
	// the current opening is unsafe. Recheck after each step.
	if (Bot_RoundOneMelee(bot) && bot->inside_danger &&
		(bot->nearest < 155 || bot->contact < 1.8)) {
		bot->action = "evade";
		Bot_Evade(bot, '0 0 0');
		return;
	}

	if (bot->skill == BOT_PRO && Bot_NeedsAmmo() && bot->nearest < 310 && time >= bot->next_plan &&
		self.weapon && !WepDef_IsTemporary(self.weapon) && !self.isBuying)
		Bot_Plan(bot);

	if (Bot_CanClearRush(bot)) {
		bot->action = "defend";
	} else if (Bot_Kite(bot)) {
		bot->action = bot->bail_until > time ? "bail" : "kite";
		if (!Bot_ReachCombatDrop(bot)) {
			entity wall = bot->objective;
			if (Bot_CircuitRefill(bot) && bot->nearest > 105 && !self.sprinting) {
				vector point = Bot_Center(wall);
				if (vlen(point - self.origin) < 26 && Bot_UseWall(bot, wall, point, 75))
					return;
			}
			if (Bot_UsePassingTrap(bot))
				return;
			if (Bot_SprintCircuit(bot))
				return;
		}
		if (bot->bail_until > time)
			return;
	} else if (bot->kite_fire_until > time && !Bot_ShouldEvade(bot)) {
		bot->action = "defend";
	} else if (Bot_ShouldEvade(bot)) {
		bot->action = "evade";
		// Runners can keep us in retreat for an entire wave. Pick up
		// a refill or replace a starter rifle in passing while moving.
		vector supply = '0 0 0';
		float magazine = getWeaponMag(self.weapon);
		if (!self.isBuying && !WepDef_IsTemporary(self.weapon) && (magazine <= 8 || self.weapons[0].weapon_reserve <= magazine)) {
			if (time >= bot->next_plan)
				Bot_Plan(bot);
			if (bot->objective.classname == "buy_weapon" || bot->objective.classname == "item_powerup")
				supply = Bot_Center(bot->objective) - self.origin;
		}
		Bot_Evade(bot, supply);
		if (!Bot_ReachCombatDrop(bot)) {
			if (Bot_UsePassingTrap(bot))
				return;
		}
		if (supply != '0 0 0' && vlen(supply) < 64 && bot->objective.classname == "buy_weapon") {
			if (Bot_UseWall(bot, bot->objective, self.origin + supply, 85) || bot->skill != BOT_PRO)
				return;
		}
		if (Bot_SprintCircuit(bot))
			return;
	} else if (Bot_PursueGoal(bot)) {
		// Finish turning into a nearby door's use field before
		// turning back to the current gun target.
		if (self.button7 || self.button4 || bot->action == "use box" || bot->action == "shoot object" ||
			bot->action == "map interaction" ||
			(bot->action == "door" && vlen(bot->entry - self.origin) <= 56))
			return;
	} else if (bot->crowded) {
		// Give a teammate space when idle. A nearby ally alone must
		// never interrupt the route to a gun or a refill.
		bot->action = "separate";
		Bot_Evade(bot, '0 0 0');
	} else if (bot->target) {
		bot->action = "defend";
	} else if (bot->remember_until > time && vlen(bot->last_seen - self.origin) > 144) {
		bot->action = "investigate";
		Bot_Steer(bot, bot->last_seen - self.origin);
	} else {
		bot->action = "hold";
	}

	Bot_Fight(bot);
};

//
// Bot_StartFrame()
// Stagger decisions across frames. Apply held inputs every frame.
//
void() Bot_StartFrame =
{
	entity saved_self = self;
	if (time >= bot_scan_time)
		Bot_Scan();
	if (time >= bot_team_time) {
		Bot_CheckWindows();
		Bot_AssignRescues();
	}
	if (bot_circuit_size && bot_circuit_revision != bot_map_revision)
		Bot_UpdateCircuit();

	for (float n = 0; n < bot_count; n++) {
		if (bot_turn >= bot_count)
			bot_turn = 0;
		bot_state *bot = &bots[bot_turn++];
		self = bot->actor;
		if (self.is_spectator || bot->next_decision > time)
			continue;
		Bot_Decide(bot);
		if (bot->grenade)
			Bot_AvoidGrenade(bot);
		BotChat_AvoidDrop(bot);
		if (bot_trap_count)
			Bot_AvoidFields(bot);
		if (self.sprinting && bot->action != "sprint") {
			self.sprintflag = false;
			bot->kite_sprint_until = 0;
			W_SprintStop();
		}
		break;
	}

	for (float i = 0; i < bot_count; i++) {
		bot_state *bot = &bots[i];
		self = bot->actor;
		if (self.is_spectator)
			continue;
		if (self.downed || self.map_control_flags & PLAYER_CONTROL_FROZEN)
			bot->move = '0 0 0';
		if (bot->action == "shoot object" && Bot_ShootableTask(bot->objective)) {
			self.button6 = self.button8 = false;
		} else if (!Bot_Hostile(bot->target))
			self.button0 = self.button6 = self.button8 = false;
		else if (bot->skill == BOT_PRO && self.button0 && (rounds >= 5 || bot->nearest < 200) &&
			self.fire_delay <= time && !self.downed) {
			// Refresh aim on the firing frame. Keep the target from the last decision.
			if (!Bot_Face(Bot_AimPoint(bot->target, bot->headshot), 360 * frametime))
				self.button0 = false;
		}
		// Release a semi-auto trigger for one frame after each shot.
		if (self.semi_actions & SEMIACTION_FIRE_RIGHT)
			self.button0 = false;
		if (self.semi_actions & SEMIACTION_FIRE_LEFT)
			self.button8 = false;
		BotChat_StopShooting(bot);
		PlayerPreThink();
		if (in_endgame_sequence)
			break;
		if (!(self.map_control_flags & PLAYER_CONTROL_FROZEN) && !self.push_contacts) {
			vector movement_input = bot->move;
			self.velocity_x = movement_input_x * self.maxspeed;
			self.velocity_y = movement_input_y * self.maxspeed;
		}
	}
	self = saved_self;
};

void() Bot_EndFrame =
{
	entity saved_self = self;
	for (float i = 0; i < bot_count; i++) {
		self = bots[i].actor;
		if (!self.is_spectator)
			PlayerPostThink();
	}
	self = saved_self;
};

void() Bot_OnSpawn =
{
	bot_state *bot = &bots[self.bot_slot - 1];
	bot->repair_for = world;
	bot->box_retry_until = 0;
	bot->box_upgrade = 0;
	bot->recover_perks_until = self.downs && rounds > 1 ? time + 25 : 0;
	bot->route = bot->target = bot->rescue = bot->cover = bot->objective = world;
	bot->encounter = bot->knife_target = world;
	bot->scout = bot->destination = world;
	bot->blocked = bot->cross_until = 0;
	bot->sidestep = bot->check_progress = bot->retry_rescue = 0;
	bot->next_escape = bot->trap_until = 0;
	bot->retry_head = 0;
	bot->retry_targets = 0;
	bot->kite_until = bot->kite_route_until = bot->next_kite_route = 0;
	bot->bail_until = bot->next_bail = 0;
	bot->kite_sprint_until = 0;
	bot->kite_fire_until = 0;
	bot->kite_blocked_until = 0;
	bot->combat_drop = world;
	bot->next_combat_drop = 0;
	bot->combat_switch = world;
	bot->next_combat_switch = 0;
	bot->kite_previous = -1;
	for (float i = 0; i < 3; i++)
		bot->kite_recent_until[i] = 0;
	self.last_looked_ent = world;
	self.button3 = self.button_tactical = false;
	self.button0 = self.button4 = self.button5 = self.button6 = self.button7 = self.button8 = false;
	bot->move = '0 0 0';
	bot->next_decision = bot->next_plan = bot->remember_until = 0;
	bot->search_after = time + 5;
	bot->action = "spawn";
	self.v_angle = self.angles;
	if (bot_chat[self.playernum].setup_lost) {
		bot_chat[self.playernum].setup_lost = false;
		BotChat_Queue(self, CHAT_RETURNED, world, 0, 0.28, 1.4);
	}
	self.velocity = '0 0 0';
	setorigin(self, self.origin);
};

#include "bot_names.qc"

string(float skill, float slot) Bot_ChooseName =
{
	string name = "";
	float count = 0;
	for (float i = 0; i < bot_names.length; i++) {
		string candidate = bot_names[i];
		if (candidate != "" && strlen(candidate) <= 31 && !find(world, netname, candidate)) {
			count++;
			if (random() * count < 1)
				name = candidate;
		}
	}
	if (name != "")
		return name;

	string label = skill == BOT_PRO ? "Pro" : (skill == BOT_NOOB ? "Noob" : "Regular");
	for (float number = slot; ; number++) {
		name = sprintf("%s Bot %d", label, number);
		if (!find(world, netname, name))
			return name;
	}
};

float(string params, string style) Bot_Add =
{
	bot_state empty = {};
	bots[bot_count] = empty;
	bot_state *bot = &bots[bot_count];
	bot->skill = params == "noob" ? BOT_NOOB : (params == "pro" ? BOT_PRO : BOT_REGULAR);
	bot->caution = style == "aggressive" ? -1 : (style == "cautious" ? 1 : 0);
	if (params == "" && style == "") {
		bot->skill = clamp(floor(random() * 3), BOT_NOOB, BOT_PRO);
		bot->caution = clamp(floor(random() * 3) - 1, -1, 1);
	} else if (style == "")
		bot->caution = bot_count == 1 ? -1 : (bot_count == 2 ? 1 : 0);
	bot->side = bot_count == 1 ? -1 : 1;
	string name = Bot_ChooseName(bot->skill, bot_count + 1);
	bot_host = self;
	entity actor = addbotclient(name);
	if (!actor)
		return COMMAND_FAILURE;
	self = actor;
	bot->actor = self;
	self.bot_slot = ++bot_count;
	self.playernum = etof(self);
	player_count++;
	UpdatePlayerCount(player_count);
	Player_JoinMatch();
	Bot_LearnMap(bot);
	if (bot->skill == BOT_PRO && !bot_circuit_loaded)
		Bot_LoadCircuit();
	Perk_ResetPerkaColas();
	bprint(PRINT_HIGH, strcat(self.netname, " joined the squad.\n"));
	self = bot_host;
	return COMMAND_SUCCESS;
};

void() Bot_AddStartingSquad =
{
	float requested = clamp(floor(cvar("sv_botcount")), 0, BOT_LIMIT);
	if (requested <= bot_count)
		return;
	entity host = find(world, classname, "player");
	if (etof(host) != 1 || !Bot_Alive(host))
		return;
	entity saved_self = self;
	self = host;
	while (bot_count < requested && player_count < BOT_LIMIT + 1) {
		if (Bot_Add("", "") != COMMAND_SUCCESS)
			break;
	}
	self = saved_self;
};

float(string params) Command_bot_add =
{
	if (etof(self) != 1 || !Bot_Alive(self) || in_endgame_sequence || waypoint_mode || pathfind_test_running)
		return COMMAND_FAILURE;
	if (bot_count >= BOT_LIMIT || player_count >= BOT_LIMIT + 1) {
		sprint(self, PRINT_HIGH, "The squad is full.\n");
		return COMMAND_FAILURE;
	}
	string style = argv(2);
	if ((params != "" && params != "regular" && params != "noob" && params != "pro") ||
		(style != "" && style != "balanced" && style != "aggressive" && style != "cautious")) {
		sprint(self, PRINT_HIGH, "bot_add [noob|regular|pro] [balanced|aggressive|cautious]\n");
		return COMMAND_FAILURE;
	}
	return Bot_Add(params, style);
};

float(string params) Command_bot_remove =
{
	if (etof(self) != 1 || !bot_count || in_endgame_sequence || (params != "" && params != "all"))
		return COMMAND_FAILURE;
	entity host = self;
	do {
		self = bots[--bot_count].actor;
		ClientDisconnect();
		LastStand_RemoveReviveTriggers(self);
		removebotclient(self);
		bots[bot_count].actor = world;
	} while (bot_count && params == "all");
	self = host;
	if (!PollPlayersAlive())
		EndGameSetup(host);
	return COMMAND_SUCCESS;
};

float(string params) Command_bot_status =
{
	if (bot_count && in_endgame_sequence)
		sprint(self, PRINT_HIGH, sprintf("Squad game over at %.1f on round %d\n", gameover_start, rounds));

	for (float i = 0; i < bot_count; i++) {
		bot_state *bot = &bots[i];
		entity actor = bot->actor;
		sprint(self, PRINT_HIGH, sprintf("#%d %s %s hp %d kills %d downs %d revives %d ",
			i + 1, actor.netname, actor.is_spectator ? "out" : bot->action, actor.health, actor.kills, actor.downs, actor.revives));
		sprint(self, PRINT_HIGH, sprintf("points %d weapon %d ammo %d+%d known %d\n",
			actor.points, actor.weapon, actor.weapons[0].weapon_magazine, actor.weapons[0].weapon_reserve, bot->familiar));
		sprint(self, PRINT_HIGH, sprintf("  t %.1f round %d pos %s goal %s via %s eta %.1f target %s\n",
			time, rounds, vtos(actor.origin), bot->destination ? bot->destination.classname : bot->objective.classname,
			bot->objective.wayTarget, bot->contact, bot->target.classname));
		sprint(self, PRINT_HIGH, sprintf("  style %s box rolls %d\n",
			bot->caution < 0 ? "aggressive" : (bot->caution > 0 ? "cautious" : "balanced"), bot->box_rolls));
	}
	return COMMAND_SUCCESS;
};
