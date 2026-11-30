/*
	server/gamemodes/gun_game.qc

	Core Logic for Hardcore.

	Copyright (C) 2021-2025 NZ:P Team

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

void() Gamemode_Hardcore_Init =
{
	game_modifiers.gameplay.perksacola.perk_purchase_limit = 2;
	game_modifiers.gameplay.global.all_items_cost_multiplier = 1.5;

	game_modifiers.gameplay.powerups.powerup_nuke.voiceover = Modifiers_ReplaceString(game_modifiers.gameplay.powerups.powerup_nuke.voiceover, "sounds/modes/hardcore/kaboom.wav");
	game_modifiers.gameplay.powerups.powerup_instakill.voiceover = Modifiers_ReplaceString(game_modifiers.gameplay.powerups.powerup_instakill.voiceover, "sounds/modes/hardcore/insta_kill.wav");
	game_modifiers.gameplay.powerups.powerup_double_points.voiceover = Modifiers_ReplaceString(game_modifiers.gameplay.powerups.powerup_double_points.voiceover, "sounds/modes/hardcore/double_points.wav");
	game_modifiers.gameplay.powerups.powerup_carpenter.voiceover = Modifiers_ReplaceString(game_modifiers.gameplay.powerups.powerup_carpenter.voiceover, "sounds/modes/hardcore/carpenter.wav");
	game_modifiers.gameplay.powerups.powerup_max_ammo.voiceover = Modifiers_ReplaceString(game_modifiers.gameplay.powerups.powerup_max_ammo.voiceover, "sounds/modes/hardcore/max_ammo.wav");
};

void() Gamemode_Hardcore_Frame =
{
    return;
};

void() Gamemode_Hardcore_PlayerSpawn =
{
    return;
};

float(float weapon, float ammo) Gamemode_Hardcore_GetWeaponAmmo =
{
	return ammo - (getWeaponMag(weapon) * 2);
};