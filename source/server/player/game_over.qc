/*
	server/player/game_over.qc

	Game over and intermission cameras.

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

#define GAMEOVER_DEATH_DURATION 3
#define GAMEOVER_DEATH_HOLD 0.5
#define GAMEOVER_DEATH_FRAMES 61
#define GAMEOVER_RESTART_FADE 5

.float camera_id;
.entity gameover_camera_next;

.float gameover_phase;
.entity gameover_shot;

entity gameover_cameras;
entity gameover_camera;
float gameover_camera_count;
float gameover_start;
float gameover_shot_start;
float gameover_shot_duration;
float gameover_fading;
float gameover_fade_time;
float gameover_requested_by_host;

void() info_gameover_camera =
{
	entity previous = world;
	entity next_camera = gameover_cameras;

	while (next_camera != world && next_camera.camera_id <= self.camera_id) {
		previous = next_camera;
		next_camera = next_camera.gameover_camera_next;
	}

	self.gameover_camera_next = next_camera;
	if (previous == world)
		gameover_cameras = self;
	else
		previous.gameover_camera_next = self;

	gameover_camera_count++;
};

void() EndGame_UpdateCameras =
{
	if (!in_endgame_sequence || time < gameover_shot_start || gameover_cameras == world)
		return;

	float fade = clamp(gameover_shot_duration * 0.5, 0.01, 1);
	if (gameover_camera == world) {
		gameover_camera = gameover_cameras;
		nzp_screenflash(world, SCREENFLASH_COLOR_BLACK, fade, SCREENFLASH_FADE_OUT);
	}

	while (gameover_camera.gameover_camera_next != world && time >= gameover_shot_start + gameover_shot_duration) {
		gameover_camera = gameover_camera.gameover_camera_next;
		gameover_shot_start += gameover_shot_duration;
		gameover_fading = false;
	}

	if (gameover_camera.gameover_camera_next != world && !gameover_fading && time >= gameover_shot_start + gameover_shot_duration - fade * 0.5) {
		nzp_screenflash(world, SCREENFLASH_COLOR_BLACK, fade, SCREENFLASH_FADE_INANDOUT);
		gameover_fading = true;
	}
};

void(entity client, float phase) EndGame_SetPhase =
{
	client.gameover_phase = phase;
	if (client.bot_slot)
		return;

	msg_entity = client;
	WriteByte(MSG_ONE, SVC_UPDATESTAT);
	WriteByte(MSG_ONE, STAT_GAMEOVER);
	WriteLong(MSG_ONE, phase);
};

void(entity client) EndGame_FreezeClient =
{
	entity old_self = self;
	self = client;
	client.health = 0;
	Player_ClearMapControls(client);
	Craft_Stop();
	DeathMachine_Stop();
	self = old_self;

	client.movetype = MOVETYPE_NONE;
	client.solid = SOLID_NOT;
	client.takedamage = DAMAGE_NO;
	client.velocity = client.punchangle = '0 0 0';
	client.angles = client.v_angle;
	client.fixangle = false;
	client.nextthink = 0;
	client.effects = 0;
	client.zoom = 0;
	client.weaponskin = 0;
	client.viewmodel_effects = 0;
	client.viewmodel2_effects = 0;
	client.weaponframe = 0;
	client.weaponmodel = client.weapon2model = "";
	setmodel(client, "models/sprites/null.spr");
};

#ifndef FTE

void(vector value) EndGame_WriteVector =
{
	WriteFloat(MSG_ONE, value_x);
	WriteFloat(MSG_ONE, value_y);
	WriteFloat(MSG_ONE, value_z);
};

void() EndGame_SendCamera =
{
	msg_entity = self;
	WriteByte(MSG_ONE, SVC_GAMEOVERCAMERA);
	WriteFloat(MSG_ONE, gameover_shot_start);
	WriteFloat(MSG_ONE, gameover_shot_duration);
	EndGame_WriteVector(gameover_camera.origin);
	EndGame_WriteVector(gameover_camera.angles);
	EndGame_WriteVector(gameover_camera.velocity);
	EndGame_WriteVector(gameover_camera.avelocity);
};

#endif // FTE

void() EndGame_UpdateClient =
{
	if (!self.gameover_phase)
		EndGame_FreezeClient(self);

	if (time < gameover_shot_start) {
		if (!self.gameover_phase)
			EndGame_SetPhase(self, GAMEOVER_DEATH);
		if (self.weaponmodel != "") {
			Player_UpdateViewHeight();
			self.weaponframe = clamp(floor((time - gameover_start) * GAMEOVER_DEATH_FRAMES / GAMEOVER_DEATH_DURATION), 0, GAMEOVER_DEATH_FRAMES - 1);
		}
		return;
	}

	if (self.gameover_phase != GAMEOVER_CAMERAS) {
		self.weaponmodel = "";
		EndGame_SetPhase(self, GAMEOVER_CAMERAS);
	}
	if (gameover_camera == world)
		return;

	if (self.gameover_shot != gameover_camera) {
#ifndef FTE
		EndGame_SendCamera();
#endif // FTE
		self.gameover_shot = gameover_camera;
		self.view_ofs = '0 0 0';
	}

	float elapsed = clamp(time - gameover_shot_start, 0, gameover_shot_duration);
	self.angles = gameover_camera.angles + elapsed * gameover_camera.avelocity;
	vector position = gameover_camera.origin + elapsed * gameover_camera.velocity;
	if (self.origin != position)
		setorigin(self, position);
};

void() Do_Restart =
{
	if (gameover_requested_by_host) {
		localcmd("end_match manual\n");
		return;
	}
	localcmd("end_match\n");
};

void() EndGame_FadePrompt =
{
	nzp_screenflash(world, SCREENFLASH_COLOR_BLACK, GAMEOVER_RESTART_FADE, SCREENFLASH_FADE_IN);

#ifdef FTE

	self.think = MapRotation_Decide;

#else

	self.think = Do_Restart;

#endif // FTE

	self.nextthink = time + GAMEOVER_RESTART_FADE;
};

void(entity ent) Zombie_GibHead;
void() Zombie_IdleFrame;

void() EndGame_IdleZombie =
{
	if (time >= self.death_timer) {
		self.th_die();
		Zombie_GibHead(self);
		return;
	}

	Zombie_IdleFrame();
	self.nextthink = clamp(time + 0.1, time, self.death_timer);
};

void() EndGame_StopZombies =
{
	float delay = 0;
	entity zombie = find(world, classname, "ai_zombie");
	while (zombie != world) {
		if (zombie.health > 0 && zombie.aistatus == "1") {
			delay += 0.5 + random() * 2;
			zombie.death_timer = delay;
			zombie.think = EndGame_IdleZombie;
			zombie.velocity = '0 0 0';
			zombie.movetype = MOVETYPE_NONE;
			zombie.takedamage = DAMAGE_NO;
			zombie.head.takedamage = DAMAGE_NO;
			zombie.larm.takedamage = DAMAGE_NO;
			zombie.rarm.takedamage = DAMAGE_NO;
		}
		zombie = find(zombie, classname, "ai_zombie");
	}

	if (delay > 0) {
		float scale = clamp((gameover_fade_time - time) / delay, 0, 1);
		zombie = find(world, classname, "ai_zombie");
		while (zombie != world) {
			if (zombie.think == EndGame_IdleZombie) {
				zombie.death_timer = time + zombie.death_timer * scale;
				zombie.nextthink = time + 0.01;
			}
			zombie = find(zombie, classname, "ai_zombie");
		}
	}

	self.think = EndGame_FadePrompt;
	self.nextthink = gameover_fade_time;
};

void(entity last_player) EndGame_FireTargets =
{
	entity old_self = self;
	entity old_activator = activator;
	entity trigger = find(world, classname, "trigger_gameover");
	while (trigger != world) {
		self = trigger;
		activator = last_player;
		SUB_UseTargets();
		trigger = find(trigger, classname, "trigger_gameover");
	}
	self = old_self;
	activator = old_activator;
};

void(entity last_player, optional float duration) EndGameSetup =
{
	if (in_endgame_sequence)
		return;

	in_endgame_sequence = true;
	BotChat_Wipe();

	if (!duration)
		duration = game_modifiers.gameplay.rounds.game_over_duration;

	gameover_start = time;
	gameover_shot_start = time + GAMEOVER_DEATH_DURATION + (last_player != world ? GAMEOVER_DEATH_HOLD : 0);
	gameover_fade_time = time + duration - GAMEOVER_RESTART_FADE;

	if (gameover_cameras == world) {
		entity player_spawn = find(world, classname, SPAWN_1_CLASS);
		if (player_spawn != world) {
			vector view_offset = map_compatibility_mode == MAP_COMPAT_BETA ? VIEW_OFS_QK : VIEW_OFS_HL;
			gameover_cameras = spawn();
			gameover_cameras.origin = player_spawn.origin + '0 0 1' + view_offset;
			gameover_cameras.angles = player_spawn.angles;
			gameover_camera_count = 1;
		}
	}
	if (gameover_camera_count)
		gameover_shot_duration = (gameover_fade_time - gameover_shot_start) / gameover_camera_count;

	entity gameover_watcher = spawn();
	gameover_watcher.think = EndGame_StopZombies;
	gameover_watcher.nextthink = gameover_shot_start;
	gameover_watcher.classname = "gameover_watcher";

	entity players = find(world, classname, "player");
	while (players != world) {
		EndGame_FreezeClient(players);
		EndGame_SetPhase(players, GAMEOVER_DEATH);
		players.weapon = 0;
		players.currentammo = 0;
		players.currentmag = 0;
		players.perks = 0;

		Player_RemoveScore(players, players.points);
		Player_AddScore(players, players.score, false);

		players = find(players, classname, "player");
	}

	if (last_player != world)
		last_player.weaponmodel = "models/v_die.mdl";

	Rounds_PlayTransition(game_modifiers.gameplay.rounds.sounds.game_over);
	NotifyGameEnd();
	EndGame_FireTargets(last_player);
};

void() HostGameOver =
{
	if (in_endgame_sequence)
		return;

	gameover_requested_by_host = true;
	EndGameSetup(world);
};
