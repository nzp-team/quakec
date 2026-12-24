/*
	server/ai/bots/bot_chat.qc

	Chat requests, replies and squad coordination.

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

#define CHAT_HOLD_ACCEPT 1
#define CHAT_HOLD_CHECK 2
#define CHAT_HOLD_BROKE 3
#define CHAT_HOLD_KILLER 4
#define CHAT_DOOR_ACCEPT 5
#define CHAT_BOX_YIELD 6
#define CHAT_BOX_MORE 7
#define CHAT_REVIVED 8
#define CHAT_REVIVE_TRY 9
#define CHAT_REVIVE_ABORT 10
#define CHAT_DOWN 11
#define CHAT_BLED 12
#define CHAT_BOX_REWARD 13
#define CHAT_BOX_MOVED 14
#define CHAT_AMMO_PREP 15
#define CHAT_AMMO_EARLY 16
#define CHAT_NUKE 17
#define CHAT_WIPE 18
#define CHAT_ROUND 19
#define CHAT_THANKS 20
#define CHAT_HELLO 21
#define CHAT_DOOR_THANKS 22
#define CHAT_SHORT 23
#define CHAT_SKIP_NUKE 24
#define CHAT_DISAPPOINTED 25
#define CHAT_RETURNED 26
#define CHAT_HOLD_REQUEST 27
#define CHAT_DOOR_REQUEST 28
#define CHAT_BOX_REQUEST 29
#define CHAT_NUKE_SAVED 30
#define CHAT_DROP_EXPIRED 31
#define CHAT_SAVING 32
#define CHAT_PAID_DOORS 33
#define CHAT_FIRST_ROLL 34
#define CHAT_ODD_ROLL 35
#define CHAT_DRY 36
#define CHAT_NEED_JUG 37
#define CHAT_RAY_DOWN 38
#define CHAT_EARLY_NUKE 39
#define CHAT_WINDOW_KILLS 40
#define CHAT_HUMAN_BOX 41
#define CHAT_HUMAN_DOOR 42

// Humans and bots share hold requests and box history. Slot zero is unused
// by connected players. ClientDisconnect clears the slot before reuse.
var struct bot_chat_state {
	float kind, due, expires, after, value;
	entity subject;
	float last_topic, last_choice, ray_pledged;
	entity window_killer, window_post, roll_box, request_target;
	float window_until, window_kills, roll_until, roll_streak;
	float hold_wait, hold_round, asked_round, next_request;
	entity hold_goal;
	float box_spins, box_dry, box_last_pass, last_early_round, setup_lost;
	float lost_jug, reported_dry;
	entity warned_patient;
	float revive_danger;
};

bot_chat_state bot_chat[MAX_CLIENT_SLOTS + 1];

entity chat_holder;
float chat_hold_wave, chat_hold_until, chat_hold_check;
entity chat_door, chat_door_buyer, chat_door_requester;
entity chat_last_door_buyer, chat_previous_door_buyer;
float chat_door_until, chat_door_pause;
entity chat_box, chat_box_requester, chat_box_owner;
float chat_box_until, chat_box_extra;
entity chat_ammo, chat_nuke;
float chat_ammo_until;
float chat_next, chat_next_check, chat_seen_round;

float() BotChat_Enabled =
{
	return cvar("sv_bot_chat") && !Gamemode_IsPartyMode() && !teamplay && !waypoint_mode && !pathfind_test_running;
};

entity() BotChat_RandomSpeaker =
{
	return bots[clamp(floor(random() * bot_count), 0, bot_count - 1)].actor;
};

void(entity actor, float kind, entity subject, float value, float chance, float delay) BotChat_Queue =
{
	bot_chat_state *chat = &bot_chat[actor.playernum];
	if (!actor.bot_slot || !BotChat_Enabled() || chat->after > time)
		return;
	if (chance < 1 && random() >= chance)
		return;
	if (chat->kind && chat->expires > time && (chance < 1 || chat->kind == kind))
		return;
	chat->kind = kind;
	chat->subject = subject;
	chat->value = value;
	chat->due = time + delay + random() * 0.8;
	chat->expires = chat->due + 6;
};

float() BotChat_Holding =
{
	return chat_holder && chat_hold_wave == rounds && chat_hold_until > time && Remaining_Zombies == 1;
};

void(bot_state *bot) BotChat_StopShooting =
{
	if (BotChat_Holding() && bot->action != "shoot object")
		self.button0 = self.button6 = self.button8 = false;
};

void() BotChat_EndHold =
{
	if (!chat_holder)
		return;
	for (entity player = find(world, classname, "player"); player; player = find(player, classname, "player"))
		bot_chat[player.playernum].hold_wait = 0;
	if (chat_hold_wave == rounds) {
		bot_catchup_round = rounds;
		bot_catchup_until = time;
	}
	chat_holder = world;
};

void(entity actor) BotChat_Left =
{
	bot_chat_state empty = {};
	bot_chat[actor.playernum] = empty;
	for (float i = 0; i < bot_count; i++) {
		entity teammate = bots[i].actor;
		if (bot_chat[teammate.playernum].subject == actor)
			bot_chat[teammate.playernum].kind = 0;
		if (bot_chat[teammate.playernum].window_killer == actor)
			bot_chat[teammate.playernum].window_until = 0;
	}
	if (actor == chat_holder)
		BotChat_EndHold();
	if (actor == chat_door_requester || actor == chat_door_buyer)
		chat_door = world;
	if (actor == chat_box_requester)
		chat_box = world;
	if (actor == chat_box_owner)
		chat_box_extra = 0;
	chat_next_check = 0;
};

float(bot_state *bot) BotChat_KeepZombie =
{
	if (self != chat_holder || !BotChat_Holding())
		return false;
	if (self.health < self.max_health * 0.4 && bot->contact < 0.45) {
		BotChat_EndHold();
		return false;
	}
	if (bot->nearest < 215 || bot->contact < 2.5) {
		bot->action = "keep last";
		if (!Bot_Kite(bot))
			Bot_Evade(bot, '0 0 0');
		return true;
	}
	return Bot_Hostile(bot->target);
};

float() BotChat_LeaveNuke =
{
	return BotChat_Holding();
};

void(entity drop) BotChat_SawNuke =
{
	if (chat_nuke == drop)
		return;
	chat_nuke = drop;
	BotChat_Queue(chat_holder, CHAT_SKIP_NUKE, drop, 0, 0.45, 0.45);
};

float(string message, string prefix) BotChat_Starts =
{
	return substring(message, 0, strlen(prefix)) == prefix &&
		(strlen(message) == strlen(prefix) || substring(message, strlen(prefix), 1) == " ");
};

entity(entity asker, entity addressed) BotChat_PickHolder =
{
	float best = 99999;
	entity holder = world;
	for (float i = 0; i < bot_count; i++) {
		bot_state *bot = &bots[i];
		if (bot->actor == asker || bot->skill < BOT_REGULAR || !Bot_Alive(bot->actor) || bot->rescue || bot->contact < 2 ||
			(addressed && bot->actor != addressed))
			continue;
		float cost = (bot->skill == BOT_PRO ? 0 : 280) + vlen(bot->actor.origin - asker.origin);
		if (Bot_Hostile(bot->target))
			cost -= 500;
		if (cost < best) {
			holder = bot->actor;
			best = cost;
		}
	}
	return holder;
};

void(entity asker, entity addressed) BotChat_RequestHold =
{
	if (Remaining_Zombies != 1 || Current_Zombies < Total_Zombies || roundtype != 1 || !Bot_Alive(asker))
		return;
	float existing = BotChat_Holding();
	entity holder = existing ? chat_holder : BotChat_PickHolder(asker, addressed);
	if (!holder)
		return;
	if (!existing) {
		chat_holder = holder;
		chat_hold_wave = rounds;
		chat_hold_until = time + 180;
		chat_hold_check = time + 40 + 15 * random();
	}
	bot_chat[asker.playernum].hold_wait = time + 125;
	bot_chat[asker.playernum].hold_round = rounds;
	if (asker.bot_slot && !existing)
		BotChat_Queue(asker, CHAT_HOLD_REQUEST, holder, 0, 1, 0.3);
	BotChat_Queue(holder, CHAT_HOLD_ACCEPT, asker, existing, 1, asker.bot_slot ? 3 : 0.3);
};

entity(entity asker) BotChat_LookedAt =
{
	if (asker.last_looked_time + 0.5 < time || !asker.last_looked_ent)
		return world;
	return asker.last_looked_ent;
};

entity(entity asker) BotChat_LookedAtBox =
{
	entity item = BotChat_LookedAt(asker);
	if (item.touch == MBOX_Touch && item.boxstatus)
		return item;
	// An occupied box often has no use prompt for the person who
	// didn't pay. Resolve a nearby, visible box from the view instead.
	makevectors(asker.v_angle);
	vector eye = asker.origin + asker.view_ofs;
	float best = 120;
	entity box = world;
	for (float i = 0; i < bot_place_count; i++) {
		entity candidate = bot_places[i];
		if (candidate.classname == "mystery_box_tp_spot")
			candidate = candidate.fire_sale_box;
		if (candidate.touch != MBOX_Touch || !candidate.boxstatus || !candidate.owner.bot_slot)
			continue;
		vector point = Bot_Center(candidate);
		float distance = vlen(point - eye);
		if (distance >= best || v_forward * normalize(point - eye) < 0.75)
			continue;
		traceline(eye, point, true, asker);
		if (trace_fraction == 1 || trace_ent == candidate) {
			box = candidate;
			best = distance;
		}
	}
	return box;
};

void(entity asker, entity addressed, entity door, float question) BotChat_RequestDoor =
{
	if (door.classname != "door_nzp_cost")
		door = door.owner;
	if (door.classname != "door_nzp_cost" || chat_door || !Bot_Alive(asker))
		return;
	entity saved_self = self;
	entity buyer = world, short_buyer = world, saving_buyer = world, repeat_buyer = world;
	float best = 300, shortfall = 99999;
	for (float i = 0; i < bot_count; i++) {
		bot_state *bot = &bots[i];
		self = bot->actor;
		if (self == asker || !Bot_Alive(self) || bot->contact < 2.8 || bot->rescue ||
			(addressed && addressed != self) || !Bot_DoorAvailable(door))
			continue;
		float distance = vlen(Bot_Center(door.trigger_field) - self.origin);
		if (distance >= 300)
			continue;
		float missing = Door_Price(door) - self.points;
		if (missing > 0) {
			if (missing < shortfall) {
				shortfall = missing;
				short_buyer = self;
			}
			continue;
		}
		if (!question && bot->jug && !(self.perks & P_JUG) &&
			(bot->destination == bot->jug || bot->objective == bot->jug) &&
			self.points - Door_Price(door) < Bot_MachinePrice(bot->jug)) {
			saving_buyer = self;
			continue;
		}
		if (!question && asker.points >= Door_Price(door) &&
			self == chat_last_door_buyer && self == chat_previous_door_buyer) {
			repeat_buyer = self;
			continue;
		}
		if (distance >= best)
			continue;
		traceline(self.origin + self.view_ofs, Bot_Center(door.trigger_field), true, self);
		if (trace_fraction == 1 || trace_ent == door) {
			best = distance;
			buyer = self;
		}
	}
	self = saved_self;
	if (!buyer) {
		if (saving_buyer)
			BotChat_Queue(saving_buyer, CHAT_SAVING, asker, 0, 1, 0.35);
		else if (repeat_buyer)
			BotChat_Queue(repeat_buyer, CHAT_PAID_DOORS, asker, 0, 1, 0.35);
		else
			BotChat_Queue(short_buyer, CHAT_SHORT, door, 0, 1, 0.35);
		return;
	}
	if (question) {
		BotChat_Queue(buyer, CHAT_SHORT, door, 0, 1, 0.35);
		return;
	}
	chat_door = door;
	chat_door_buyer = buyer;
	chat_door_requester = asker;
	chat_door_until = time + 24;
	chat_door_pause = time + (asker.bot_slot ? 5 : 1.4);
	if (asker.bot_slot)
		BotChat_Queue(asker, CHAT_DOOR_REQUEST, buyer, 0, 1, 0.3);
	BotChat_Queue(buyer, CHAT_DOOR_ACCEPT, asker, 0, 1, asker.bot_slot ? 3 : 0.35);
};

entity(bot_state *bot) BotChat_DoorGoal =
{
	if (self != chat_door_buyer || time >= chat_door_until || !chat_door ||
		!Bot_Alive(chat_door_requester) || !Bot_CanBuyDoor(chat_door) || bot->contact < 2.8 ||
		(bot->avoided == chat_door && bot->avoid_until > time))
		return world;
	return chat_door;
};

float() BotChat_DoorPaused =
{
	return chat_door_pause > time;
};

void(entity buyer, entity door) BotChat_DoorBought =
{
	chat_previous_door_buyer = chat_last_door_buyer;
	chat_last_door_buyer = buyer;
	if (door != chat_door) {
		if (buyer.bot_slot || !bot_count || !BotChat_Enabled())
			return;
		for (float i = 0; i < bot_count; i++) {
			bot_state *bot = &bots[i];
			entity observer = bot->actor;
			if (!Bot_Alive(observer) || vlen(observer.origin - buyer.origin) > 220)
				continue;
			if (bot->objective != door && bot->repair_for != door &&
				(bot_chat[observer.playernum].kind != CHAT_HUMAN_DOOR || bot_chat[observer.playernum].request_target != door))
				continue;
			if (bot_chat[observer.playernum].kind == CHAT_HUMAN_DOOR)
				bot_chat[observer.playernum].kind = 0;
			BotChat_Queue(observer, CHAT_DOOR_THANKS, buyer, 0, 0.56, 0.7);
			break;
		}
		return;
	}
	if (buyer != chat_door_requester)
		BotChat_Queue(chat_door_requester, CHAT_DOOR_THANKS, buyer, 0, 0.65, 0.6);
	chat_door = world;
};

float(entity box) BotChat_BoxActive =
{
	return box == chat_box && chat_box_until > time && Bot_Alive(chat_box_requester) &&
		box.touch == MBOX_Touch && vlen(chat_box_requester.origin - Bot_Center(box)) < 300;
};

float(entity box) BotChat_OwnsBoxTurn =
{
	return BotChat_BoxActive(box) && chat_box_owner == self && chat_box_extra > 0;
};

float(entity box) BotChat_WantsBox =
{
	return BotChat_BoxActive(box) && chat_box_requester == self && chat_box_extra <= 0;
};

entity() BotChat_BoxGoal =
{
	if (BotChat_WantsBox(chat_box) || BotChat_OwnsBoxTurn(chat_box))
		return chat_box;
	return world;
};

float(entity buyer, entity box) BotChat_BoxAllowed =
{
	if (!buyer.bot_slot || !BotChat_BoxActive(box))
		return true;
	if (box.boxstatus)
		return true;
	if (chat_box_extra > 0)
		return buyer == chat_box_owner;
	return buyer == chat_box_requester;
};

void(entity asker, entity addressed, entity box) BotChat_RequestBox =
{
	if (box.touch != MBOX_Touch || !box.boxstatus || !box.owner.bot_slot || box.owner == asker ||
		(addressed && addressed != box.owner) || !Bot_Alive(asker) || !Bot_Alive(box.owner) ||
		BotChat_BoxActive(chat_box) || asker.points < MBOX_Price())
		return;
	chat_box = box;
	chat_box_owner = box.owner;
	chat_box_requester = asker;
	chat_box_until = time + 22;
	chat_box_extra = box.owner.points >= MBOX_Price() && bot_chat[box.owner.playernum].after <= time &&
		bots[box.owner.bot_slot - 1].box_rolls >= 2 && bots[box.owner.bot_slot - 1].contact > 3.5 &&
		random() < 0.24;
	if (asker.bot_slot)
		BotChat_Queue(asker, CHAT_BOX_REQUEST, chat_box_owner, 0, 1, 0.3);
	BotChat_Queue(chat_box_owner, chat_box_extra ? CHAT_BOX_MORE : CHAT_BOX_YIELD, asker, 0, 1, asker.bot_slot ? 3 : 0.4);
};

void(entity buyer, entity box) BotChat_BoxSpun =
{
	bot_chat_state *chat = &bot_chat[buyer.playernum];
	chat->box_spins++;
	if (buyer.bot_slot) {
		chat->box_dry++;
	} else if (bot_count && BotChat_Enabled()) {
		if (chat->roll_box != box || chat->roll_until < time)
			chat->roll_streak = 0;
		chat->roll_box = box;
		chat->roll_until = time + 24;
		chat->roll_streak++;
		if (chat->roll_streak == 3) {
			for (float i = 0; i < bot_count; i++) {
				bot_state *bot = &bots[i];
				entity observer = bot->actor;
				if (!Bot_Alive(observer) || bot->contact < 2 || observer.points < MBOX_Price() ||
					vlen(observer.origin - buyer.origin) > 150)
					continue;
				if (bot->objective != box && (!bot->knows_box || bot->next_spin > time))
					continue;
				traceline(observer.origin + observer.view_ofs, buyer.origin + buyer.view_ofs, true, observer);
				if (trace_fraction == 1 || trace_ent == buyer) {
					BotChat_Queue(observer, CHAT_HUMAN_BOX, buyer, 0, 0.66, 0.9);
					if (bot_chat[observer.playernum].kind == CHAT_HUMAN_BOX && bot_chat[observer.playernum].subject == buyer)
						bot_chat[observer.playernum].request_target = box;
					break;
				}
			}
		}
	}
	if (!BotChat_BoxActive(box))
		return;
	if (buyer == chat_box_owner) {
		chat_box_extra = 0;
	} else if (buyer == chat_box_requester) {
		chat_box = world;
	}
};

void(entity buyer, entity box) BotChat_BoxMoved =
{
	if (!buyer.bot_slot)
		bot_chat[buyer.playernum].roll_until = 0;
	if (box == chat_box)
		chat_box = world;
	if (bot_chat[buyer.playernum].box_dry >= 3)
		BotChat_Queue(buyer, CHAT_BOX_MOVED, world, 0, 0.5, 0.6);
	bot_chat[buyer.playernum].box_dry = 0;
};

void(entity buyer, entity box, float gun) BotChat_BoxReward =
{
	float rating = Bot_BoxRating(gun, 0);
	if (buyer.bot_slot && bot_chat[buyer.playernum].box_dry >= 2 && rating >= 2200)
		BotChat_Queue(buyer, CHAT_BOX_REWARD, world, 0, 0.45, 0.65);
	bot_chat[buyer.playernum].box_dry = 0;
	if (!BotChat_Enabled() || !bot_count)
		return;
	float kind = 0;
	if (bot_chat[buyer.playernum].box_spins == 1 && rating >= 3200)
		kind = CHAT_FIRST_ROLL;
	else if (rating > 0 && rating < 1000)
		kind = CHAT_ODD_ROLL;
	if (!kind)
		return;
	for (float i = 0; i < bot_count; i++) {
		entity observer = bots[i].actor;
		if (observer == buyer || !Bot_Alive(observer) || bots[i].contact < 2 ||
			vlen(observer.origin - buyer.origin) > 170)
			continue;
		traceline(observer.origin + observer.view_ofs, buyer.origin + buyer.view_ofs, true, observer);
		if (trace_fraction == 1 || trace_ent == buyer) {
			BotChat_Queue(observer, kind, buyer, 0, 0.24, 1);
			break;
		}
	}
};

void(entity actor, entity box, float gun) BotChat_BoxPassed =
{
	if (!actor.bot_slot || bot_chat[actor.playernum].box_dry != 3)
		return;
	if (bot_chat[actor.playernum].box_last_pass != bots[actor.bot_slot - 1].box_rolls) {
		bot_chat[actor.playernum].box_last_pass = bots[actor.bot_slot - 1].box_rolls;
		BotChat_Queue(actor, CHAT_DISAPPOINTED, world, 0, 0.35, 0.8);
	}
};

void(bot_state *bot) BotChat_AvoidDrop =
{
	entity drop = world;
	if (BotChat_Holding() && chat_nuke.touch == PU_Touch && chat_nuke.walktype == PU_NUKE)
		drop = chat_nuke;
	else if (chat_ammo_until > time && chat_ammo.touch == PU_Touch)
		drop = chat_ammo;
	if (!drop || bot->move == '0 0 0' || bot->contact < 0.85)
		return;
	vector delta = drop.origin - self.origin;
	if (fabs(delta_z) > 42)
		return;
	delta_z = 0;
	if (delta * delta < 68 * 68 && delta * bot->move > 0) {
		vector side = normalize([-delta_y, delta_x, 0]);
		if (side * bot->move < 0)
			side = -side;
		if (Bot_CanStep(side))
			bot->move = side;
		else
			bot->move = '0 0 0';
	}
};

void(entity speaker, entity addressed, string message) BotChat_Respond =
{
	if (message == "ready" || message == "go" || message == "good" || message == "im good" || message == "i'm good") {
		if (BotChat_Holding() && (!addressed || addressed == chat_holder))
			bot_chat[speaker.playernum].hold_wait = 0;
	} else if (BotChat_Starts(message, "save one") || BotChat_Starts(message, "hold one") ||
		BotChat_Starts(message, "leave one") || BotChat_Starts(message, "save last") ||
		BotChat_Starts(message, "keep one") || BotChat_Starts(message, "can you save one")) {
		BotChat_RequestHold(speaker, addressed);
	} else if (message == "get the door" || message == "buy the door" || message == "can you get the door" ||
		message == "can you get this one" ||
		message == "can you afford it") {
		BotChat_RequestDoor(speaker, addressed, BotChat_LookedAt(speaker), message == "can you afford it");
	} else if (message == "wait a sec" || message == "wait") {
		if (speaker == chat_door_requester && chat_door && (!addressed || addressed == chat_door_buyer))
			chat_door_pause = clamp(time + 4, time, chat_door_until);
	} else if (message == "lemme hit it once" || message == "can i hit the box" || message == "my turn" ||
		message == "can i use the box") {
		BotChat_RequestBox(speaker, addressed, BotChat_LookedAtBox(speaker));
	} else if (addressed && (message == "ty" || message == "thanks" || message == "nice save")) {
		BotChat_Queue(addressed, CHAT_THANKS, speaker, 0, 0.45, 0.6);
	} else if (message == "hi" || message == "hey" || message == "yo") {
		if (!addressed)
			addressed = BotChat_RandomSpeaker();
		BotChat_Queue(addressed, CHAT_HELLO, speaker, 0, 0.42, 0.7);
	}
};

void(entity speaker, string message) BotChat_Hear =
{
	if (!bot_count || !BotChat_Enabled() || speaker.bot_slot || speaker.is_spectator || in_endgame_sequence)
		return;
	string lower = strzone(strtolower(message));
	float length = strlen(lower);
	while (length > 0 && strstrofs(" .?!", substring(lower, length - 1, 1), 0) >= 0)
		length--;
	entity addressed = world;
	float offset = 0;
	for (float i = 0; i < bot_count; i++) {
		entity actor = bots[i].actor;
		string name = strzone(strtolower(actor.netname));
		float size = strlen(name);
		string delimiter = substring(lower, size, 1);
		if (size > offset && size < length && (delimiter == " " || delimiter == ",") &&
			substring(lower, 0, size) == name) {
			addressed = actor;
			offset = size + 1;
		}
		strunzone(name);
	}
	while (offset < length && substring(lower, offset, 1) == " ")
		offset++;
	string request = strzone(substring(lower, offset, length - offset));
	BotChat_Respond(speaker, addressed, request);
	strunzone(request);
	strunzone(lower);
};

void(bot_state *bot) BotChat_AskHumanForDoor =
{
	if (bot_map_revision || rounds > 3 || !Bot_FirstDoorGap(bot) || chat_door)
		return;
	for (entity player = find(world, classname, "player"); player; player = find(player, classname, "player")) {
		if (player.bot_slot || !Bot_Alive(player) || vlen(player.origin - self.origin) >= 215 ||
			(player == chat_last_door_buyer && player == chat_previous_door_buyer))
			continue;
		entity entrance = Bot_FindDoor(bot, world, player.points, 200);
		if (entrance && self.points < Door_Price(entrance) &&
			vlen(Bot_Center(entrance.trigger_field) - player.origin) < 110) {
			BotChat_Queue(self, CHAT_HUMAN_DOOR, player, 0, 0.58, 0.5);
			if (bot_chat[self.playernum].kind == CHAT_HUMAN_DOOR && bot_chat[self.playernum].subject == player)
				bot_chat[self.playernum].request_target = entrance;
			return;
		}
	}
};

void(bot_state *bot) BotChat_Shop =
{
	bot_chat_state *chat = &bot_chat[self.playernum];
	if (!BotChat_Enabled() || bot->contact < 4 || chat->after > time ||
		chat->next_request > time || !Bot_Alive(self))
		return;
	chat->next_request = time + 12;
	entity goal = bot->objective;
	BotChat_AskHumanForDoor(bot);
	if (self.perks & P_JUG)
		chat->lost_jug = false;
	if (goal == bot->jug && bot->jug && chat->lost_jug) {
		BotChat_Queue(self, CHAT_NEED_JUG, goal, 0, 0.38, 0.65);
		chat->lost_jug = false;
	}
	if (Bot_Ammo())
		chat->reported_dry = false;
	else if (!chat->reported_dry && !self.weapons[1].weapon_reserve &&
		!self.weapons[1].weapon_magazine && rounds >= 4 && bot->target) {
		BotChat_Queue(self, CHAT_DRY, world, 0, 0.32, 0.35);
		chat->reported_dry = true;
	}
	if (bot_count < 2)
		return;
	if (bot->skill && chat->asked_round != rounds && Remaining_Zombies == 1 &&
		(goal.touch == PAP_Touch || goal.touch == touch_perk || goal.touch == MBOX_Touch) && random() < 0.38) {
		chat->asked_round = rounds;
		chat->hold_goal = goal;
		BotChat_RequestHold(self, world);
		return;
	}
	entity door = bot->repair_for;
	if (door.classname == "door_nzp_cost" && vlen(door.origin - self.origin) < 250 && random() < 0.3) {
		BotChat_RequestDoor(self, world, door, false);
		return;
	}
	if (bot->skill && !BotChat_BoxActive(chat_box) && self.points >= MBOX_Price() && random() < 0.24) {
		for (float i = 0; i < bot_count; i++) {
			entity box = bots[i].objective;
			if (box.touch == MBOX_Touch && box.owner == bots[i].actor &&
				vlen(Bot_Center(box) - self.origin) < 140) {
				BotChat_RequestBox(self, world, box);
				return;
			}
		}
	}
};

float(bot_state *bot) BotChat_PrepareAmmo =
{
	return chat_ammo && chat_ammo.touch == PU_Touch && chat_ammo_until > time &&
		!self.downed && bot->contact > 3.5 && !WeaponCore_ChangingClip() && self.weapons[0].weapon_reserve > 0 &&
		self.weapons[0].weapon_magazine < getWeaponMag(self.weapon);
};

float(entity drop) BotChat_DelayAmmo =
{
	return drop == chat_ammo && chat_ammo_until > time;
};

void(entity drop, entity observer) BotChat_AmmoWindow =
{
	if (chat_ammo == drop || !BotChat_Enabled() || drop.hitcount >= 22 ||
		!Bot_Alive(observer) || game_modifiers.gameplay.powerups.powerup_max_ammo.fills_magazine)
		return;
	chat_ammo = drop;
	chat_ammo_until = time + 2.7;
	BotChat_Queue(observer, CHAT_AMMO_PREP, drop, 0, 0.35, 0.25);
};

void(entity buyer, float type) BotChat_Pickup =
{
	if (type == PU_MAXAMMO && chat_ammo && chat_ammo_until > time &&
		!game_modifiers.gameplay.powerups.powerup_max_ammo.fills_magazine) {
		for (float i = 0; i < bot_count; i++) {
			entity actor = bots[i].actor;
			if (actor != buyer && Bot_Alive(actor) && actor.weapon_anim_type == RELOAD &&
				actor.reload_delay > time && actor.weapons[0].weapon_magazine < getWeaponMag(actor.weapon)) {
				BotChat_Queue(actor, CHAT_AMMO_EARLY, buyer, 0, 0.3, 0.8);
				break;
			}
		}
		chat_ammo_until = 0;
	}
	if (type == PU_NUKE && BotChat_Holding()) {
		BotChat_Queue(chat_holder, CHAT_NUKE, buyer, 0, 0.55, 0.8);
		BotChat_EndHold();
	} else if (type == PU_NUKE) {
		for (float i = 0; i < bot_count; i++) {
			bot_state *bot = &bots[i];
			if (Bot_Alive(bot->actor) && bot->nearest < 105 && bot->kite_threat_count > 1 &&
				bot->bail_until > time) {
				BotChat_Queue(bot->actor, CHAT_NUKE_SAVED, buyer, 0, 0.45, 0.9);
				return;
			}
		}
		if (buyer.bot_slot || rounds > 4 || Remaining_Zombies < 4 || !BotChat_Enabled() ||
			game_modifiers.gameplay.ai.score_system != SCORE_SYSTEM_DEFAULT)
			return;
		for (float i = 0; i < bot_count; i++) {
			bot_state *bot = &bots[i];
			entity actor = bot->actor;
			if (Bot_Alive(actor) && actor.points < 2500 && bot->contact > 2 &&
				(Bot_Hostile(bot->target) || bot->knife_target)) {
				BotChat_Queue(actor, CHAT_EARLY_NUKE, buyer, 0, 0.56, 0.65);
				break;
			}
		}
	}
};

void(entity drop) BotChat_DropExpired =
{
	if (drop.walktype != PU_MAXAMMO)
		return;
	for (float i = 0; i < bot_count; i++) {
		entity actor = bots[i].actor;
		if (Bot_Alive(actor) && bots[i].objective == drop && vlen(drop.origin - actor.origin) < 65 &&
			actor.weapons[0].weapon_reserve < getWeaponMag(actor.weapon)) {
			BotChat_Queue(actor, CHAT_DROP_EXPIRED, world, 0, 0.43, 0.8);
			return;
		}
	}
};

void(entity patient, entity rescuer) BotChat_Revived =
{
	bot_chat_state *chat = &bot_chat[patient.playernum];
	float danger = chat->revive_danger;
	if (rescuer.bot_slot) {
		if (bots[rescuer.bot_slot - 1].contact < 2)
			danger = 1;
	}
	bot_chat[rescuer.playernum].warned_patient = world;
	float chance = rescuer.bot_slot ? 0.22 : 0.66;
	if (chat->ray_pledged) {
		chance = 1;
		chat->after = time;
		chat->ray_pledged = false;
	}
	BotChat_Queue(patient, CHAT_REVIVED, rescuer, danger, danger ? qc_max(chance, 0.7) : chance, 0.7);
};

void(entity rescuer, entity patient, float abort) BotChat_Rescue =
{
	bot_chat_state *chat = &bot_chat[rescuer.playernum];
	if (!patient || !patient.downed || !rescuer.bot_slot)
		return;
	if (abort) {
		if (chat->warned_patient == patient) {
			chat->after = time;
			BotChat_Queue(rescuer, CHAT_REVIVE_ABORT, patient, 0, 0.55, 0.55);
		}
		chat->warned_patient = world;
	} else if (chat->warned_patient != patient && bot_chat[patient.playernum].revive_danger) {
		BotChat_Queue(rescuer, CHAT_REVIVE_TRY, patient, 0, 0.35, 0.3);
	}
};

float(entity actor) BotChat_DownTopic =
{
	if (Weapon_PlayerHasFiretype(actor, FIRETYPE_RAYBEAM))
		return CHAT_RAY_DOWN;
	if (bot_chat[actor.playernum].revive_danger || vlen(actor.origin - bot_host.origin) > 420)
		return CHAT_DOWN;
	return 0;
};

void(entity actor) BotChat_Downed =
{
	bot_chat_state *chat = &bot_chat[actor.playernum];
	if (!actor.bot_slot)
		return;
	bot_state *bot = &bots[actor.bot_slot - 1];
	chat->revive_danger = bot->nearest < 115 && bot->kite_threat_count > 1;
	if (actor.perks & P_JUG)
		chat->lost_jug = true;
	chat->warned_patient = world;
	chat->ray_pledged = false;
	float topic = BotChat_DownTopic(actor);
	if (topic)
		BotChat_Queue(actor, topic, world, chat->revive_danger, topic == CHAT_RAY_DOWN ? 0.82 : 0.35, 0.55);
};

void(entity actor) BotChat_BledOut =
{
	if (actor.bot_slot && rounds >= 4 &&
		((actor.weaponbk && actor.weaponbk != SPAWN_START_WEAPON) || actor.weapons[1].weapon_id || bot_chat[actor.playernum].lost_jug)) {
		bot_chat[actor.playernum].setup_lost = true;
		BotChat_Queue(actor, CHAT_BLED, world, 0, 0.33, 0.8);
	}
};

void(entity attacker, entity zombie) BotChat_LastKill =
{
	if (rounds == 1 && attacker.classname == "player" && !attacker.bot_slot &&
		zombie.classname == "ai_zombie" && zombie.outside && bot_count && BotChat_Enabled() &&
		game_modifiers.gameplay.player.can_use_melee && !cvar("sv_headshotonly")) {
		entity window = Bot_OutdoorPost(zombie, BOT_PRO);
		for (float i = 0; window && i < bot_count; i++) {
			bot_state *bot = &bots[i];
			entity actor = bot->actor;
			if (bot->anchor != window || !bot->skill || !Bot_Alive(actor) ||
				vlen(actor.origin - attacker.origin) > 240 || vlen(actor.origin - Bot_Center(window)) > 150)
				continue;
			if (bot_chat[actor.playernum].window_killer != attacker || bot_chat[actor.playernum].window_post != window || bot_chat[actor.playernum].window_until < time)
				bot_chat[actor.playernum].window_kills = 0;
			bot_chat[actor.playernum].window_killer = attacker;
			bot_chat[actor.playernum].window_post = window;
			bot_chat[actor.playernum].window_until = time + 9;
			if (++bot_chat[actor.playernum].window_kills == 2)
				BotChat_Queue(actor, CHAT_WINDOW_KILLS, attacker, 0, 0.54, 0.6);
			break;
		}
	}
	if (!BotChat_Holding())
		return;
	float again = attacker.classname == "player" && bot_chat[attacker.playernum].last_early_round > 0 && bot_chat[attacker.playernum].last_early_round < rounds;
	if (attacker && attacker.classname == "player") {
		bot_chat[attacker.playernum].last_early_round = rounds;
		if (attacker.bot_slot)
			BotChat_Queue(attacker, CHAT_HOLD_KILLER, chat_holder, 0, 0.4, 2.7);
	}
	if (chat_holder != attacker)
		BotChat_Queue(chat_holder, CHAT_HOLD_BROKE, attacker, again, 0.42, 0.7);
	BotChat_EndHold();
};

void() BotChat_Wipe =
{
	if (!BotChat_Enabled() || !bot_count)
		return;
	BotChat_Queue(BotChat_RandomSpeaker(), CHAT_WIPE, world, 0, 0.8, 1);
};

#include "bot_chat_lines.qc"

//
// BotChat_Frame()
// Expire requests and send one pending message at a time.
//
void() BotChat_Frame =
{
	if (chat_next_check > time)
		return;
	chat_next_check = time + 0.22;
	if (!BotChat_Enabled()) {
		BotChat_EndHold();
		chat_door = chat_box = chat_ammo = world;
		return;
	}
	if (chat_holder) {
		entity waiting = world;
		for (entity player = find(world, classname, "player"); player; player = find(player, classname, "player")) {
			if (Bot_Alive(player) && bot_chat[player.playernum].hold_wait > time && bot_chat[player.playernum].hold_round == rounds) {
				if (player.bot_slot) {
					if (bots[player.bot_slot - 1].objective != bot_chat[player.playernum].hold_goal) {
						bot_chat[player.playernum].hold_wait = 0;
						continue;
					}
				}
				waiting = player;
				break;
			}
		}
		if (!waiting || !BotChat_Holding() || !Bot_Alive(chat_holder))
			BotChat_EndHold();
		else if (chat_hold_check && time >= chat_hold_check) {
			chat_hold_check = 0;
			BotChat_Queue(chat_holder, CHAT_HOLD_CHECK, waiting, 0, 0.95, 0.5);
		}
	}
	if (chat_door && (chat_door_until <= time || !Bot_Alive(chat_door_buyer) ||
		!Bot_Alive(chat_door_requester) || chat_door.isopen || chat_door.state != STATE_BOTTOM))
		chat_door = world;
	if (chat_box && !BotChat_BoxActive(chat_box))
		chat_box = world;
	if (chat_box_extra && !Bot_Alive(chat_box_owner))
		chat_box_extra = 0;
	if (chat_seen_round != rounds) {
		chat_seen_round = rounds;
		if (rounds >= 10 && rounds % 10 == 0 && bot_count)
			BotChat_Queue(BotChat_RandomSpeaker(), CHAT_ROUND, world, rounds, 0.55, 1.2);
	}

	if (chat_next > time)
		return;
	// Send the oldest eligible message first.
	entity speaker = world;
	for (float i = 0; i < bot_count; i++) {
		entity actor = bots[i].actor;
		if (!bot_chat[actor.playernum].kind)
			continue;
		if (bot_chat[actor.playernum].expires <= time) {
			bot_chat[actor.playernum].kind = 0;
			continue;
		}
		if (bot_chat[actor.playernum].due > time || bot_chat[actor.playernum].after > time ||
			(bot_chat[actor.playernum].kind != CHAT_WIPE && in_endgame_sequence))
			continue;
		if (Bot_Alive(actor) && bots[i].contact < 1.6)
			continue;
		if (!speaker || bot_chat[actor.playernum].due < bot_chat[speaker.playernum].due)
			speaker = actor;
	}
	if (!speaker)
		return;
	string line = BotChat_Line(speaker);
	if (line != "") {
		botchat(speaker, line);
		if (bot_chat[speaker.playernum].kind == CHAT_REVIVE_TRY)
			bot_chat[speaker.playernum].warned_patient = bot_chat[speaker.playernum].subject;
		if (bot_chat[speaker.playernum].kind == CHAT_RAY_DOWN)
			bot_chat[speaker.playernum].ray_pledged = true;
		bot_chat[speaker.playernum].after = time + 12 + 10 * random();
		chat_next = time + 2 + 2 * random();
	}
	bot_chat[speaker.playernum].kind = 0;
};
