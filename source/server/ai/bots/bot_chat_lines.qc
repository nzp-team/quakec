/*
	server/ai/bots/bot_chat_lines.qc

	Chat messages and topic-specific checks.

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

//
// BotChat_Pick(actor, first, second, third, fourth)
// Avoid repeating consecutive lines on the same topic.
//
string(entity actor, string first, string second, string third, string fourth) BotChat_Pick =
{
	bot_chat_state *chat = &bot_chat[actor.playernum];
	float choice = clamp(floor(random() * 4), 0, 3);
	if (chat->last_topic == chat->kind && choice == chat->last_choice)
		choice = (choice + 1) % 4;
	chat->last_topic = chat->kind;
	chat->last_choice = choice;
	switch (choice) {
	case 0: return first;
	case 1: return second;
	case 2: return third;
	default: return fourth;
	}
};

string(entity actor, entity player, string first, string second, string third, string named) BotChat_Address =
{
	string line = BotChat_Pick(actor, first, second, third, named);
	if (line == named && player.classname == "player" && player.netname != "")
		return sprintf("%s %s", player.netname, line);
	return line;
};

string(entity actor) BotChat_Line =
{
	bot_chat_state *chat = &bot_chat[actor.playernum];
	float value = chat->value;
	entity subject = chat->subject;
	entity target = chat->request_target;
	switch (chat->kind) {
	case CHAT_HOLD_ACCEPT:
		if (BotChat_Holding() && actor == chat_holder && bot_chat[subject.playernum].hold_wait > time) {
			if (value)
				return BotChat_Pick(actor, "yeah go", "go ahead", "still got it", "ur good");
			return BotChat_Pick(actor, "i got it", "ill keep one", "yeah go", "i got one");
		}
		break;
	case CHAT_HOLD_CHECK:
		if (BotChat_Holding() && bot_chat[subject.playernum].hold_wait > time)
			return BotChat_Address(actor, subject, "u done yet", "you good?", "can i kill it yet", "u ready");
		break;
	case CHAT_HOLD_BROKE:
		if (subject.classname != "player")
			return BotChat_Pick(actor, "who killed it", "there goes the last one", "welp", "nvm");
		if (value)
			return BotChat_Address(actor, subject, "you did that last time too", "again lol", "bro again", "thats twice");
		return BotChat_Address(actor, subject, "why'd you kill it", "i said save one", "welp there it goes", "we were saving that");
	case CHAT_HOLD_KILLER: return BotChat_Pick(actor, "my bad", "that was me", "oops", "sry");
	case CHAT_DOOR_ACCEPT:
		if (actor == chat_door_buyer && chat_door && Bot_Alive(subject) &&
			actor.points >= Door_Price(chat_door) && chat_door.state == STATE_BOTTOM)
			return BotChat_Pick(actor, "yeah ill get it", "i can get this one", "i got door", "sure");
		break;
	case CHAT_BOX_YIELD:
		if (BotChat_BoxActive(chat_box))
			return BotChat_Pick(actor, "go ahead", "all yours after this", "yeah take it after me", "ur next");
		break;
	case CHAT_BOX_MORE:
		if (BotChat_BoxActive(chat_box) && chat_box_extra)
			return BotChat_Pick(actor, "one more", "one last hit", "one more then u", "lemme spin once more");
		break;
	case CHAT_REVIVED:
		if (Bot_Alive(actor)) {
			if (value)
				return BotChat_Address(actor, subject, "how did you get that off", "holy shit ty", "i was gone for sure", "nice save");
			return BotChat_Address(actor, subject, "ty", "thanks", "cheers", "ty for the revive");
		}
		break;
	case CHAT_REVIVE_TRY:
		if (subject.downed && Bot_Alive(actor) &&
			(actor.firer == subject || bots[actor.bot_slot - 1].rescue.owner == subject))
			return BotChat_Pick(actor, "i got you", "coming", "hold on", "omw");
		break;
	case CHAT_REVIVE_ABORT:
		if (subject.downed)
			return BotChat_Pick(actor, "cant get you yet", "give me a sec", "too many rn", "hold on a bit");
		break;
	case CHAT_DOWN:
		if (actor.downed) {
			if (value)
				return BotChat_Pick(actor, "dont come in here yet", "wait theres a bunch", "dont get me yet", "careful over here");
			return BotChat_Pick(actor, "im down back here", "im down", "can someone get me", "help back here");
		}
		break;
	case CHAT_RAY_DOWN:
		if (actor.downed && !actor.is_spectator)
			return BotChat_Pick(actor, "revive me i has ray gun", "pls i still got ray", "get me up i got ray gun", "dont let me lose ray");
		break;
	case CHAT_BLED: return BotChat_Pick(actor, "rip", "there goes my stuff", "rip my setup", "damn");
	case CHAT_BOX_REWARD: return BotChat_Pick(actor, "finally", "about time", "there we go", "ill take it");
	case CHAT_BOX_MOVED: return BotChat_Pick(actor, "classic", "of course its teddy", "great now its gone", "all those points man");
	case CHAT_AMMO_PREP:
		if (chat_ammo_until > time)
			return BotChat_Pick(actor, "reload", "reload first", "wait reload", "mags first");
		break;
	case CHAT_AMMO_EARLY: return BotChat_Address(actor, subject, "i wasnt reloaded", "i was still reloading lol", "wait i wasnt done", "my mag wasnt full");
	case CHAT_NUKE:
		if (subject == actor)
			return BotChat_Pick(actor, "my bad", "oops nuke", "sry didnt see it", "that was me");
		return BotChat_Address(actor, subject, "there goes the hold", "welp nvm", "we were saving one", "why the nuke");
	case CHAT_EARLY_NUKE: return BotChat_Address(actor, subject, "bruh", "i needed those points", "who grabbed that", "leave the nuke next time");
	case CHAT_WINDOW_KILLS:
		if (rounds == 1 && Bot_Alive(actor) && Bot_Alive(subject) &&
			bots[actor.bot_slot - 1].anchor == chat->window_post &&
			vlen(actor.origin - subject.origin) < 240)
			return BotChat_Address(actor, subject, "lemme knife em", "bro i need points too", "let em get to the window", "can i have a few");
		break;
	case CHAT_WIPE:
		if (in_endgame_sequence)
			return BotChat_Pick(actor, "gg", "well shit", "ggs", "welp");
		break;
	case CHAT_ROUND:
		if (rounds == value)
			return sprintf(BotChat_Pick(actor, "round %d lets go", "we made %d", "%d nice", "round %d finally"), value);
		break;
	case CHAT_THANKS: return BotChat_Pick(actor, "np", "all good", "yw", "gotchu");
	case CHAT_HELLO: return BotChat_Pick(actor, "yo", "hey", "sup", "hey hey");
	case CHAT_DOOR_THANKS: return BotChat_Address(actor, subject, "ty", "ty for door", "cheers", "thanks for opening");
	case CHAT_SHORT:
		if (subject.classname == "door_nzp_cost" && subject.state == STATE_BOTTOM) {
			float missing = Door_Price(subject) - actor.points;
			if (missing > 0)
				return sprintf(BotChat_Pick(actor, "im %d short", "need %d more", "%d off", "short by %d"), missing);
			return BotChat_Pick(actor, "yeah i can afford it", "ive got enough", "yeah got points", "i can afford that");
		}
		break;
	case CHAT_SKIP_NUKE:
		if (BotChat_Holding())
			return BotChat_Pick(actor, "leave nuke", "dont get nuke", "skip nuke", "leave that");
		break;
	case CHAT_DISAPPOINTED: return BotChat_Pick(actor, "this box hates me", "come on man", "what is this luck", "again??");
	case CHAT_RETURNED:
		if (actor.weapon == SPAWN_START_WEAPON)
			return BotChat_Pick(actor, "back to the colt i guess", "need a gun again", "im back with a pistol lmao", "starter pistol again rip");
		break;
	case CHAT_HOLD_REQUEST:
		if (BotChat_Holding() && chat->hold_wait > time)
			return BotChat_Pick(actor, "save one real quick", "can you keep one", "leave one rq", "hold one for a sec");
		break;
	case CHAT_DOOR_REQUEST:
		if (chat_door && chat_door_requester == actor)
			return BotChat_Address(actor, subject, "can you get this one", "can u get door", "get this one?", "u got enough for door");
		break;
	case CHAT_HUMAN_DOOR:
		if (Bot_Alive(subject) && target.classname == "door_nzp_cost" &&
			target.state == STATE_BOTTOM && subject.points >= Door_Price(target) && actor.points < Door_Price(target))
			return BotChat_Address(actor, subject, "open door?", "u got enough for door", "can u open this", "get door?");
		break;
	case CHAT_BOX_REQUEST:
		if (BotChat_BoxActive(chat_box) && chat_box_requester == actor)
			return BotChat_Address(actor, subject, "lemme hit it once", "can i spin next", "my turn after this?", "lemme use box next");
		break;
	case CHAT_HUMAN_BOX:
		if (Bot_Alive(subject) && target.touch == MBOX_Touch && target.owner == subject &&
			target.boxstatus && bot_chat[subject.playernum].roll_box == target && bot_chat[subject.playernum].roll_until > time)
			return BotChat_Address(actor, subject, "u done", "can i spin next", "lemme hit it once", "my turn after that?");
		break;
	case CHAT_NUKE_SAVED: return BotChat_Address(actor, subject, "that nuke saved me", "ty for nuke", "i was so dead", "good nuke");
	case CHAT_DROP_EXPIRED: return BotChat_Pick(actor, "it disappeared right in front of me", "i was right there", "nooo it vanished", "missed it by like a second");
	case CHAT_SAVING: return BotChat_Pick(actor, "im saving for jug", "tryna get jug", "need my jug first", "can someone else im saving");
	case CHAT_PAID_DOORS: return BotChat_Pick(actor, "i got the last two", "i bought the last 2", "someone else get it", "paid for both already");
	case CHAT_FIRST_ROLL: return BotChat_Address(actor, subject, "of course you get that first try", "first try smh", "trade", "of course");
	case CHAT_ODD_ROLL: return BotChat_Address(actor, subject, "you actually took that", "u keeping that?", "fair enough lol", "brave choice");
	case CHAT_DRY:
		if (Bot_Alive(actor) && !actor.weapons[0].weapon_magazine && !actor.weapons[0].weapon_reserve)
			return BotChat_Pick(actor, "im dry", "outta ammo", "im empty", "need ammo bad");
		break;
	case CHAT_NEED_JUG:
		if (Bot_Alive(actor) && !(actor.perks & P_JUG))
			return BotChat_Pick(actor, "need jug back", "getting jug again", "gotta buy jug", "need my jug first");
		break;
	}
	return "";
};
