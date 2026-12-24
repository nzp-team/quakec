/*
	server/tests/test_chat.qc

	Player chat and bot responses.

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

void() Test_Chat_Commitments =
{
	entity saved_self = self, saved_other = other;
	float saved_count = bot_count, saved_round = rounds;
	float saved_remaining = Remaining_Zombies, saved_current = Current_Zombies;
	float saved_total = Total_Zombies, saved_type = roundtype;
	float saved_catchup = bot_catchup_round, saved_until = bot_catchup_until;
	float saved_toggle = cvar("sv_bot_chat");
	float saved_multiplier = game_modifiers.gameplay.global.all_items_cost_multiplier;
	bot_state saved_bot = bots[0];
	bot_state empty = {};
	bots[0] = empty;
	bot_count = 1;
	cvar_set("sv_bot_chat", "1");
	rounds = 6;
	roundtype = 1;
	Total_Zombies = Current_Zombies = 7;
	game_modifiers.gameplay.global.all_items_cost_multiplier = 1;

	entity actor = bots[0].actor = spawn();
	actor.classname = "player";
	actor.netname = "Mara";
	actor.bot_slot = 1;
	actor.playernum = 2;
	actor.health = 100;
	actor.weapon = W_COLT;
	actor.origin = self.origin;
	bots[0].skill = BOT_PRO;
	bots[0].contact = 6;
	entity player = spawn();
	player.classname = "player";
	player.playernum = 3;
	player.health = 100;
	player.points = 5000;
	player.origin = self.origin;
	self = player;
	Remaining_Zombies = 2;
	SV_ParseClientCommand("say save one");
	Test_Assert(!BotChat_Holding() && !bot_chat[actor.playernum].kind, "A bot promised a hold during a live wave.");
	Remaining_Zombies = 1;
	Current_Zombies = Total_Zombies - 1;
	SV_ParseClientCommand("say save one");
	Test_Assert(!BotChat_Holding(), "The bot promised to hold a zombie that hadn't spawned yet.");
	Current_Zombies = Total_Zombies;
	SV_ParseClientCommand("say \"Mara save one i need jug\"");
	Test_Assert(chat_holder == actor && BotChat_Holding() && BotChat_Line(actor) != "",
		"A named last-zombie request didn't reach a capable holder.");
	self = actor;
	self.button0 = self.button6 = self.button8 = true;
	BotChat_StopShooting(&bots[0]);
	Test_Assert(!self.button0 && !self.button6 && !self.button8,
		"The promised hold did not prevent gunfire and melee.");
	self = player;
	entity second = spawn();
	second.classname = "player";
	second.playernum = 4;
	second.health = 100;
	BotChat_Hear(second, "hold one");
	SV_ParseClientCommand("say_team good");
	BotChat_Frame();
	Test_Assert(BotChat_Holding() && !bot_chat[player.playernum].hold_wait && bot_chat[second.playernum].hold_wait > time,
		"Ready released another player's pending wait.");
	BotChat_Left(second);
	BotChat_Frame();
	Test_Assert(!BotChat_Holding(), "A disconnected requester left the squad waiting.");
	remove(second);
	SV_ParseClientCommand("say save one");
	BotChat_LastKill(player, world);
	Test_Assert(!BotChat_Holding() && bot_chat[player.playernum].last_early_round == rounds,
		"An early kill did not clear the hold and identify the killer.");

	entity door = spawn(), field = spawn();
	door.owner = door.enemy = door;
	door.classname = "door_nzp_cost";
	door.cost = 500;
	door.speed = 100;
	door.state = STATE_BOTTOM;
	door.origin = door.pos1 = door.pos2 = field.origin = actor.origin;
	door.trigger_field = field;
	door.touch = cost_door;
	player.last_looked_ent = door;
	player.last_looked_time = time + 1;
	actor.points = 350;
	BotChat_Hear(player, "mara get the door");
	Test_Assert(!chat_door && strstrofs(BotChat_Line(actor), "150", 0) >= 0,
		"A broke bot agreed to pay for a door or gave the wrong shortfall.");
	actor.points = 750;
	BotChat_Hear(player, "mara get the door");
	self = actor;
	Test_Assert(BotChat_DoorGoal(&bots[0]) == door, "The bot never committed to the affordable door.");
	BotChat_Hear(player, "wait a sec");
	Test_Assert(BotChat_DoorPaused() && chat_door_pause >= time + 3, "Wait failed to pause the pending door.");
	chat_door_pause = 0;
	Bot_PursueGoal(&bots[0]);
	Test_Assert(bots[0].objective == door, "The commitment never reached the normal door AI.");
	actor.last_looked_ent = door;
	Test_SimulateUse(door);
	Test_Assert(!chat_door && door.state != STATE_BOTTOM && actor.points == 250,
		"The committed door was not paid for through the normal purchase trigger.");
	remove(field);
	remove(door);

	entity box = spawn();
	box.touch = MBOX_Touch;
	box.solid = SOLID_TRIGGER;
	box.origin = actor.origin;
	box.owner = actor;
	box.boxstatus = 1;
	player.last_looked_ent = box;
	player.last_looked_time = time + 1;
	BotChat_Hear(player, "mara can i hit the box");
	Test_Assert(chat_box_requester == player && BotChat_Line(actor) != "", "The next box turn wasn't reserved.");
	box.boxstatus = 0;
	chat_box_extra = 1;
	Test_Assert(BotChat_BoxAllowed(actor, box), "The one extra roll was blocked.");
	BotChat_BoxSpun(actor, box);
	Test_Assert(!BotChat_BoxAllowed(actor, box) && BotChat_BoxAllowed(player, box), "One more allowed repeated rolls.");
	BotChat_BoxSpun(player, box);
	Test_Assert(!chat_box && BotChat_BoxAllowed(actor, box), "A finished box turn stayed reserved.");
	BotChat_BoxSpun(player, box);
	BotChat_BoxSpun(player, box);
	Test_Assert(bot_chat[player.playernum].roll_box == box && bot_chat[player.playernum].roll_streak == 3,
		"The box wait did not track the human's actual rolls.");
	BotChat_BoxMoved(player, box);
	BotChat_BoxSpun(player, box);
	Test_Assert(bot_chat[player.playernum].roll_streak == 1, "A box move did not reset the roll streak.");
	remove(box);

	entity window = spawn(), walker = spawn();
	window.classname = "window";
	window.origin = actor.origin;
	walker.classname = "ai_zombie";
	walker.outside = true;
	walker.goalentity = window;
	bots[0].anchor = window;
	float old_melee = game_modifiers.gameplay.player.can_use_melee;
	game_modifiers.gameplay.player.can_use_melee = true;
	rounds = 1;
	BotChat_LastKill(player, walker);
	Test_Assert(bot_chat[actor.playernum].window_killer == player && bot_chat[actor.playernum].window_kills == 1,
		"The bot did not credit the actual player who killed a zombie at its window.");
	walker.outside = false;
	BotChat_LastKill(player, walker);
	Test_Assert(bot_chat[actor.playernum].window_kills == 1, "An indoor kill was treated as taking a window kill.");
	rounds = 6;
	game_modifiers.gameplay.player.can_use_melee = old_melee;
	bots[0].anchor = world;
	remove(walker);
	remove(window);

	entity drop = spawn();
	drop.touch = PU_Touch;
	drop.walktype = PU_MAXAMMO;
	float old_rule = game_modifiers.gameplay.powerups.powerup_max_ammo.fills_magazine;
	game_modifiers.gameplay.powerups.powerup_max_ammo.fills_magazine = true;
	BotChat_AmmoWindow(drop, actor);
	Test_Assert(!BotChat_DelayAmmo(drop), "A full-magazine Max Ammo created a reload delay.");
	game_modifiers.gameplay.powerups.powerup_max_ammo.fills_magazine = false;
	BotChat_AmmoWindow(drop, actor);
	Test_Assert(BotChat_DelayAmmo(drop), "A Max Ammo that leaves magazines alone did not allow a reload.");
	BotChat_Pickup(player, PU_MAXAMMO);
	Test_Assert(!BotChat_DelayAmmo(drop), "Max Ammo was still deferred after it was taken.");
	BotChat_Hear(player, "save one");
	BotChat_Pickup(player, PU_NUKE);
	Test_Assert(!BotChat_Holding(), "A Nuke did not clear the requested hold.");
	game_modifiers.gameplay.powerups.powerup_max_ammo.fills_magazine = old_rule;
	remove(drop);

	player.downed = true;
	bot_chat[actor.playernum].kind = CHAT_REVIVE_TRY;
	bot_chat[actor.playernum].subject = player;
	actor.firer = player;
	Test_Assert(BotChat_Line(actor) != "", "A valid late rescue attempt could not speak.");
	player.downed = false;
	Test_Assert(BotChat_Line(actor) == "", "A stale rescue promise could still speak after the revive.");
	actor.firer = world;
	actor.weapons[1].weapon_id = W_PORTER;
	Test_Assert(BotChat_DownTopic(actor) == CHAT_RAY_DOWN, "The down call missed an upgraded Ray Gun in reserve.");
	actor.weapons[1].weapon_id = W_COLT;
	Test_Assert(BotChat_DownTopic(actor) != CHAT_RAY_DOWN, "A bot claimed to have a Ray Gun without carrying one.");
	bot_chat[actor.playernum].kind = CHAT_RAY_DOWN;
	Test_Assert(BotChat_Line(actor) == "", "A bot asked for a Ray Gun revive after getting up.");
	actor.downed = true;
	Test_Assert(BotChat_Line(actor) != "", "A downed bot with a queued Ray Gun line stayed silent.");
	actor.downed = false;
	bot_chat[actor.playernum].kind = 0;
	bot_chat[actor.playernum].ray_pledged = true;
	bot_chat[actor.playernum].after = time + 8;
	player.netname = "Host";
	BotChat_Revived(actor, player);
	Test_Assert(bot_chat[actor.playernum].kind == CHAT_REVIVED && bot_chat[actor.playernum].subject == player && !bot_chat[actor.playernum].ray_pledged,
		"The Ray Gun plea did not give its actual rescuer a bounded thank-you.");
	for (float i = 0; i < 8; i++) {
		string previous = BotChat_Line(actor);
		Test_Assert(previous != BotChat_Line(actor), "The bot immediately repeated the same revive line.");
	}

	float old_teamplay = teamplay;
	teamplay = true;
	BotChat_Hear(player, "save one");
	Test_Assert(!BotChat_Holding(), "Co-op requests fired in a team-versus mode.");
	teamplay = old_teamplay;
	BotChat_Left(player);
	BotChat_Left(actor);
	chat_ammo = chat_last_door_buyer = chat_previous_door_buyer = world;
	chat_ammo_until = chat_next_check = 0;
	remove(actor);
	remove(player);
	self = saved_self;
	other = saved_other;
	bot_count = saved_count;
	bots[0] = saved_bot;
	rounds = saved_round;
	Remaining_Zombies = saved_remaining;
	Current_Zombies = saved_current;
	Total_Zombies = saved_total;
	roundtype = saved_type;
	bot_catchup_round = saved_catchup;
	bot_catchup_until = saved_until;
	game_modifiers.gameplay.global.all_items_cost_multiplier = saved_multiplier;
	cvar_set("sv_bot_chat", ftos(saved_toggle));
};
