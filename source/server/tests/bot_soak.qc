/*
	server/tests/bot_soak.qc

	Round and client checks for the headless bot match.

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

float soak_round;

void() BotSoak_Frame =
{
	if (in_endgame_sequence || bot_count != 3 || player_count != 4 || bot_host.bot_slot ||
		etof(bot_host) != 1 || bot_host.classname != "player") {
		print("BOT_SOAK failed squad check\n");
		localcmd("quit\n");
		return;
	}
	if (rounds == soak_round)
		return;

	for (float i = 0; i < bot_count; i++) {
		entity actor = bots[i].actor;
		if (actor.bot_slot != i + 1 || actor.classname != "player" || actor.is_spectator) {
			print("BOT_SOAK failed bot slot check\n");
			localcmd("quit\n");
			return;
		}
	}

	soak_round = rounds;
	print(sprintf("BOT_SOAK round %g swipes %g\n", rounds, soak_swipes));
	if (rounds >= 100)
		localcmd("quit\n");
};
