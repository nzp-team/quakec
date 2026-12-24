/*
	server/ai/bots/bot_defs.qc

	Server hooks and bot client slots.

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

// One-based index into bots. Human clients use zero.
.float bot_slot;
float bot_count;
float bot_map_revision;
void(entity grenade) Bot_ReleasedGrenade;
void() Bot_StartFrame;
void() Bot_AddStartingSquad;
void() Bot_EndFrame;
void() Bot_OnSpawn;
float(entity actor) Bot_PrecisionAim;
float(entity buyer, entity wall) Bot_CanBuyWallWeapon;
void(entity buyer) Bot_OnBoxSpin;
void(entity buyer, float gun) Bot_OnBoxReward;
void(entity speaker, string message) BotChat_Hear;
void(entity buyer, entity door) BotChat_DoorBought;
void(entity buyer, entity box) BotChat_BoxSpun;
void(entity buyer, entity box) BotChat_BoxMoved;
void(entity buyer, entity box, float gun) BotChat_BoxReward;
float(entity buyer, entity box) BotChat_BoxAllowed;
void(entity buyer, float type) BotChat_Pickup;
void(entity drop) BotChat_DropExpired;
void(entity patient, entity rescuer) BotChat_Revived;
void(entity actor) BotChat_Downed;
void(entity actor) BotChat_BledOut;
void(entity attacker, entity zombie) BotChat_LastKill;
void() BotChat_Wipe;
void() BotChat_Frame;
void(entity actor) BotChat_Left;
