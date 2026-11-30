/*
	server/entities/map_entities.qc

	misc map entity spawn and logic

	Copyright (C) 2021-2024 NZ:P Team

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

string(float wep, float gorvmodel) GetWeaponModel;
void() ReturnWeaponModel;
float(entity recipient, float perk) Perk_Apply;

void() flame_update = 
{	
	Effect_Fire(self.origin);

	self.think = flame_update;
	self.nextthink = time + random()+0.1;
}

void() place_fire =
{
	Effect_Fire(self.origin);

	self.think = flame_update;
	self.nextthink = time + random()+0.1;
};

.float radioState;
.float length;
.string tune;
#define SPAWNFLAG_RADIO_PLAYONCE 	1
#define SPAWNFLAG_RADIO_NONSOLID		2
void() radioPlay =
{
	self.health = 1;

	if (self.radioState == 1) {
		sound(self, CHAN_ITEM, self.tune, 1, ATTN_NORM, 0, SOUNDFLAG_FOLLOW);


		if (!(self.spawnflags & SPAWNFLAG_RADIO_PLAYONCE))
#ifndef FTE

			self.nextthink = time + GetSoundLen(self.tune);

#else

			self.nextthink = time + self.length;

#endif // FTE

		self.think = radioPlay;
	} else if (self.radioState == 0) {
		sound(self, CHAN_ITEM, "sounds/null.wav", 1, ATTN_NONE);
		self.nextthink = 0;
		self.think = SUB_Null;
	}
}

void() radio_hit =
{
	self.health = 1;

	Sound_PlaySound(self, "sounds/misc/radio.wav", SOUND_TYPE_ENV_OBJECT, SOUND_PRIORITY_PLAYALWAYS);
	self.nextthink = time + 1;
	self.think = radioPlay;
	
	if (self.radioState == 0)
		self.radioState = 1;
	else if (self.radioState == 1)
		self.radioState = 0;

	if (self.spawnflags & SPAWNFLAG_RADIO_PLAYONCE)
		self.takedamage = DAMAGE_NO;

	SUB_UseTargets();
}

void() item_radio = 
{
	if (!self.model) self.model = "models/props/radio.mdl";
	if (!self.mins) self.mins = '-8 -8 -4';
	if (!self.maxs) self.maxs = '8 8 4';
	
	precache_model (self.model);
	precache_sound("sounds/misc/radio.wav");

	// Backwards compatibility
	if (!self.tune) {
		self.tune = "sounds/music/tune1.wav";
		self.length = 10.1;
	}

	precache_sound(self.tune);
	self.movetype = MOVETYPE_NONE;	// so it doesn't get pushed by anything
	self.solid = self.spawnflags & SPAWNFLAG_RADIO_NONSOLID ? SOLID_TRACE : SOLID_BBOX;
	self.classname = "item_radio";
	setmodel (self, self.model);
	setsize (self, self.mins, self.maxs);

	self.takedamage = DAMAGE_YES;
	self.health = 1;
	self.radioState = 0;
	self.th_die = radio_hit;
};

/* ================
   Custom Teddy Code
   ================*/

void() teddy_spawn = 
{
	precache_model ("models/props/teddy.mdl");

	self.movetype = MOVETYPE_NONE;	// so it doesn't get pushed by anything
	self.solid = SOLID_BBOX;
	self.classname = "teddy_spawn";
	self.noise = Compat_ConvertOldAssetPath(self.noise);
	setmodel (self, "models/props/teddy.mdl");
	setsize (self, '-8 -8 -4', '8 8 4');

	self.takedamage = DAMAGE_YES;
	self.health = 0;
	self.th_die = teddy_react;
	
	if (self.noise != "")
		precache_sound(self.noise);
};

/* ==================
    Custom Song Code
   ================== */
   
void() game_songtriggered =
{
	songegg(self.aistatus);
	music_override = time + self.cost;
}

void() game_songplay =
{
	self.classname = "game_songplay";
	self.use = game_songtriggered;
};

// Old gross ent..
void() trigger_song = { remove(self); }

//
// ============================================================
// misc_model()
// Entity for prop/other model placement, derived from
// progs_dump. Deprecates place_model.
// ============================================================
// Modifications from stock:
// - Added new spawnflag 64 for fullbright.
// - 'model' is now the preffered model field instead of 'mdl'.
//

// Spawnflags
#define MISC_MODEL_GRAVITY 			1
#define MISC_MODEL_SOLID 			2
#define MISC_MODEL_BACK_AND_FORTH	4
#define MISC_MODEL_ONLY_ONCE		8
#define MISC_MODEL_PLAY_COUNT		16
#define MISC_MODEL_STARTOFF			32
#define MISC_MODEL_FULLBRIGHT 		64

// States
#define STATE_ACTIVE 				0
#define STATE_INACTIVE				1
#define STATE_INVISIBLE				8

// Entity fields
.float 	first_frame; 				// The starting frame of the animation
.float	last_frame; 				// The ending frame of the animation
.string	mdl;
.vector	mdlsz;
.vector	centeroffset;
.float	count;						// for counting triggers
.float	cnt; 						// misc flag

void() misc_model_use = 
{
	// Make invisible
	if (self.state == STATE_ACTIVE) {
		if (self.spawnflags & MISC_MODEL_SOLID) self.solid = SOLID_NOT;
		self.oldmodel = self.model;
		self.model = "";

		self.state = STATE_INVISIBLE;
		setorigin(self, self.origin);
	}
	// Have it appear again
	else {
		if (self.spawnflags & MISC_MODEL_SOLID) self.solid = SOLID_BBOX;
		self.model = self.oldmodel;

		self.state = STATE_ACTIVE;
		setorigin(self, self.origin);
	}
};

void() misc_model_think = 
{
    self.nextthink = time + fabs(self.speed);

    if (self.state != STATE_ACTIVE) 
		return;
    
    self.frame = self.frame + sign(self.speed);

    if (self.spawnflags & MISC_MODEL_BACK_AND_FORTH && self.frame < self.first_frame) {
  		self.speed = -1 * self.speed;
  		self.frame += 2;
  	} else if (self.spawnflags & MISC_MODEL_BACK_AND_FORTH && self.frame > self.last_frame) {
  		self.speed = -1 * self.speed;
  		self.frame-=2;
  	}
  	else
  		self.frame = wrap(self.frame, self.first_frame, self.last_frame);

  	if (self.spawnflags & MISC_MODEL_ONLY_ONCE && self.frame == self.last_frame && self.last_frame != self.first_frame)
		self.nextthink = -1;

    if (self.spawnflags & MISC_MODEL_PLAY_COUNT && self.frame == self.last_frame && self.last_frame != self.first_frame)
    {
		if (!self.count)
        	objerror ("Error: set count to the number of animation cycles!");

      	self.cnt = self.cnt +1;

      	dprint (ftos(self.cnt));
      	dprint ("\n");

      	if (self.cnt != self.count)
        	return FALSE;
      	else
    		self.nextthink = -1;
    }
};

void() misc_model = 
{
	// NZ:P Edit -- We use .model instead of .mdl, but keep
	// compatibility with progs_dump's .mdl
	if (self.mdl != "")
		self.model = self.mdl;

	// NZ:P Edit -- No model specified, use our missing/replacement
	// model.
	if (self.model == "") {
		if (cvar("developer"))
			bprint(PRINT_HIGH, "+ [DEV-INFO]: misc_model without model set. Fix this!\n");

		self.model = "models/missing_model.mdl";
	}
		
	self.oldmodel = self.model;

	//
	// Set default stats.
	//

	float sets_custom_bounds = self.mdlsz != '0 0 0' || self.centeroffset != '0 0 0';

	// Center offset.
	if(!self.centeroffset)
		self.centeroffset = '0 0 0';

	// Custom Bounding Box.
	if(!self.mdlsz)
		self.mdlsz = '32 32 32';

	// Generate Proper Bounding Box size.
	vector vmin, vmax;
	vmin_x = self.centeroffset_x - (self.mdlsz_x / 2);
	vmin_y = self.centeroffset_y - (self.mdlsz_y / 2);
	vmin_z = self.centeroffset_z - (self.mdlsz_z / 2);

	vmax_x = self.centeroffset_x + (self.mdlsz_x / 2);
	vmax_y = self.centeroffset_y + (self.mdlsz_y / 2);
	vmax_z = self.centeroffset_z + (self.mdlsz_z / 2);

	// Set our model
    precache_model(self.model);
    setmodel(self, self.model);
	setsize (self, vmin, vmax);
	
	// Model has collision box
	if (self.spawnflags & MISC_MODEL_SOLID)
		self.solid = SOLID_BBOX;
	else
		self.solid = SOLID_NOT;

	// Model has gravity
	if (self.spawnflags & MISC_MODEL_GRAVITY)
		self.movetype = MOVETYPE_TOSS;
	else
		self.movetype = MOVETYPE_NONE;

	// Model is fullbright
	if (self.spawnflags & MISC_MODEL_FULLBRIGHT)
		self.effects = self.effects | EF_FULLBRIGHT;

    self.use = misc_model_use;


    if (!self.frame)
        self.frame = self.first_frame;

    // Make static (not animate) if not given a frame range, and not affected by gravity
    // also remains active with custom bounds or a targetname (so it can be killtargeted/toggled)
    if (!self.last_frame && !(self.spawnflags & 1) && !(self.spawnflags & MISC_MODEL_SOLID) && !self.targetname && !sets_custom_bounds && self.classname != "place_model")
		makestatic(self);

	// if it as a custom animation range
    if (self.last_frame) {
    	// Default animation speed to 10 fps
	    if (!self.speed) {
	        self.speed = 0.1;
	    }
        self.nextthink = time + self.speed;
        self.think = misc_model_think;
    }
    
	// Start hidden
	if (self.spawnflags & MISC_MODEL_STARTOFF)    
		self.state = STATE_ACTIVE;
	else    
		self.state = STATE_INVISIBLE;

	if (self.classname != "place_model")
		misc_model_use();
};

//
// place_model()
// Converts old place_model entities to use misc_model instead.
//
void() place_model =
{  
	self.classname = "place_model";
	
	// Grab an updated model path.
	self.model = Compat_ConvertOldAssetPath(self.model);
  
	// Convert the VEC_HULL bounds to match mdlsz.
	self.mdlsz = '64 64 88';

	// misc_model just uses frame plainly.
	self.frame = self.sequence;
	
	// Move fullbright spawnflag to the new param.
	if (self.spawnflags & 1)
		self.spawnflags = 64;
	else
		self.spawnflags = 0;

	// Now just execute the misc_model spawn function.
	misc_model();
};

//
// game_freezeplayer()
// Freezes the activating player. Spawnflag 1 also locks their view.
//
#define SPAWNFLAG_FREEZEPLAYER_LOCKLOOK	1
void() game_freezeplayer_use =
{
	if (!Player_CanUseMapControls(activator))
		return;

	float frozen = true;
	if (global_triggerstate == TRIGGERSTATE_OFF)
		frozen = false;
	else if (global_triggerstate == TRIGGERSTATE_TOGGLE)
		frozen = !(activator.map_control_flags & PLAYER_CONTROL_FROZEN);

	if (frozen) {
		if (self.spawnflags & SPAWNFLAG_FREEZEPLAYER_LOCKLOOK) {
			if (!(activator.map_control_flags & PLAYER_CONTROL_LOCKLOOK))
				activator.map_lockangles = activator.v_angle;
			activator.map_control_flags |= PLAYER_CONTROL_LOCKLOOK;
		} else {
			activator.map_control_flags &= ~PLAYER_CONTROL_LOCKLOOK;
		}
		activator.map_control_flags |= PLAYER_CONTROL_FROZEN;
	} else {
		Player_RestoreMapMovement(activator);
		activator.map_control_flags &= ~(PLAYER_CONTROL_FROZEN | PLAYER_CONTROL_LOCKLOOK);
		activator.map_lockangles = '0 0 0';
	}
};

void() game_freezeplayer =
{
	self.use = game_freezeplayer_use;
};

//
// game_togglehud()
// Sets cinematic HUD mode for the activating player.
//
void() game_togglehud_use =
{
	if (!Player_CanUseMapControls(activator))
		return;

	float hidden = true;
	if (global_triggerstate == TRIGGERSTATE_OFF)
		hidden = false;
	else if (global_triggerstate == TRIGGERSTATE_TOGGLE)
		hidden = !(activator.map_control_flags & PLAYER_CONTROL_HIDEHUD);

	Player_SetMapHUD(activator, hidden);
};

void() game_togglehud =
{
	self.use = game_togglehud_use;
};

//
// game_counter()
// Quick and dirty game_counter implementation, referenced
// from TWHL docs (https://twhl.info/index.php/wiki/page/game_counter)
//
#define SPAWNFLAG_COUNTER_REMOVEONFIRE 		1
#define SPAWNFLAG_COUNTER_RESETONFIRE 		2
void() game_counter_check =
{
	if (self.frags == self.health) {
		SUB_UseTargets();

		if (self.spawnflags & SPAWNFLAG_COUNTER_REMOVEONFIRE) {
			remove(self);
		} else if (self.spawnflags & SPAWNFLAG_COUNTER_RESETONFIRE) {
			self.frags = self.cost;
		}
	}
}

void() game_counter_increment =
{
	if (global_triggerstate == TRIGGERSTATE_OFF)
		self.frags--;
	else
		self.frags++;

	game_counter_check();
}

void() game_counter =
{
	// TODO: master checking..

	// Store the initial value in case RESET ON FIRE is set.
	self.cost = self.frags;

	// Every time its triggered, increment.
	self.use = game_counter_increment;
}

//
// game_counter_set()
// Sets targeted game_counter entities to the value in frags.
//
#define SPAWNFLAG_COUNTERSET_REMOVEONFIRE	1
void() game_counter_set_use =
{
	entity counter = world;
	entity old_self = self;

	if (self.target != "") {
		while ((counter = find(counter, targetname, old_self.target))) {
			if (counter.classname != "game_counter")
				continue;

			self = counter;
			self.frags = old_self.frags;
			game_counter_check();
			self = old_self;
		}
	}

	if (self.spawnflags & SPAWNFLAG_COUNTERSET_REMOVEONFIRE)
		remove(self);
}

void() game_counter_set =
{
	self.use = game_counter_set_use;
}

//
// game_perk()
// Gives either one random perk or all selected perks to the activator/all players.
//
#define GAME_PERK_MODE_RANDOM			0
#define GAME_PERK_MODE_ALL				1
#define GAME_PERK_PLAYERS_ACTIVATOR		0
#define GAME_PERK_PLAYERS_ALL			1
#define GAME_PERK_INTERVAL				0.25

float(entity player, float perk_mask) game_perk_random =
{
	float available_perks;
	float num_perks;
	float selected_perk;
	float i;

	available_perks = perk_mask - (perk_mask & player.perks);
	num_perks = 0;

	for (i = P_JUG; i <= P_MULE; i *= 2) {
		if (available_perks & i)
			num_perks++;
	}

	if (!num_perks)
		return 0;

	selected_perk = floor(random() * num_perks);
	for (i = P_JUG; i <= P_MULE; i *= 2) {
		if (!(available_perks & i))
			continue;

		if (!selected_perk)
			return i;

		selected_perk--;
	}

	return 0;
};

void(entity player, float perk) game_perk_give =
{
	if (player == world || player.classname != "player" || player.downed)
		return;

	Perk_Apply(player, perk);
};

void(entity controller, float perk) game_perk_give_to_players =
{
	entity player;

	if (controller.player_mode == GAME_PERK_PLAYERS_ALL) {
		player = find(world, classname, "player");
		while (player != world) {
			game_perk_give(player, perk);
			player = find(player, classname, "player");
		}
	} else {
		game_perk_give(controller.enemy, perk);
	}
};

void() game_perk_finish =
{
	entity controller = self;
	entity old_activator = activator;

	if (controller.owner != world) {
		self = controller.owner;
		activator = controller.enemy;
		SUB_UseTargets();
		self = controller;
	}

	activator = old_activator;
	remove(controller);
};

void() game_perk_think =
{
	float perk;

	for (perk = P_JUG; perk <= P_MULE; perk *= 2) {
		if (self.perk_mask & perk)
			break;
	}

	if (perk > P_MULE) {
		game_perk_finish();
		return;
	}

	self.perk_mask -= perk;
	game_perk_give_to_players(self, perk);

	if (self.perk_mask) {
		self.nextthink = time + GAME_PERK_INTERVAL;
	} else {
		game_perk_finish();
	}
};

void() game_perk_use =
{
	entity controller;
	entity player;

	controller = spawn();
	controller.classname = "game_perk_controller";
	controller.owner = self;
	controller.enemy = activator;
	controller.player_mode = self.player_mode;
	controller.perk_mask = self.spawnflags & P_ALL;

	if (self.mode == GAME_PERK_MODE_ALL) {
		controller.think = game_perk_think;
		self = controller;
		game_perk_think();
		return;
	}

	if (controller.player_mode == GAME_PERK_PLAYERS_ALL) {
		player = find(world, classname, "player");
		while (player != world) {
			game_perk_give(player, game_perk_random(player, controller.perk_mask));
			player = find(player, classname, "player");
		}
	} else if (activator != world && activator.classname == "player") {
		game_perk_give(activator, game_perk_random(activator, controller.perk_mask));
	} else if (cvar("developer")) {
		dprint("[WARNING]: game_perk used without a valid player activator!\n");
	}

	self = controller;
	game_perk_finish();
};

void() game_perk =
{
	if (!(self.spawnflags & P_ALL))
		objerror("[ERROR]: game_perk entity with no eligible perks!\n");

	if (self.mode != GAME_PERK_MODE_RANDOM && self.mode != GAME_PERK_MODE_ALL)
		objerror("[ERROR]: game_perk entity with invalid mode!\n");

	if (self.player_mode != GAME_PERK_PLAYERS_ACTIVATOR && self.player_mode != GAME_PERK_PLAYERS_ALL)
		objerror("[ERROR]: game_perk entity with invalid player_mode!\n");

	self.classname = "game_perk";
	self.use = game_perk_use;
};

#define SCREENFLASH_SPAWNFLAG_ENDROUND	1

void() removeZombie;
void() game_screenflash_fire =
{
	if (self.noise != "")
		Sound_PlaySound(world, self.noise, SOUND_TYPE_MUSIC_ROUND, SOUND_PRIORITY_PLAYALWAYS);

	// End the round if requested
	if (self.spawnflags & SCREENFLASH_SPAWNFLAG_ENDROUND) {
		entity old_self = self;
		entity monsters = find(world, classname, "ai_zombie");
		while(monsters != world) {
			self = monsters;
			self.th_die();
			monsters = find(monsters, classname, "ai_zombie");
		}
		monsters = find(world, classname, "ai_dog");
		while(monsters != world) {
			self = monsters;
			self.th_die();
			monsters = find(monsters, classname, "ai_dog");
		}
		self = old_self;
		Remaining_Zombies = Current_Zombies = Total_Zombies = 0;
		EndRound();
		round_changetime = time + self.currentammo;
	}

	nzp_screenflash(world, self.weapon, self.ltime, SCREENFLASH_FADE_INANDOUT);
};

void() game_screenflash =
{
	// Trigger Sound
	if (self.noise != "")
		precache_sound(self.noise);

	self.use = game_screenflash_fire;
};

#define SPAWNFLAG_SPAWNPU_SPAWN_ON_PLAYER	1

void() spawn_pu_use =
{
	if (self.spawnflags & SPAWNFLAG_SPAWNPU_SPAWN_ON_PLAYER) {
		// We can just spawn on any active player, it's fine.
		entity random_player = find(world, classname, "player");

		if (random_player != world)
			Spawn_Powerup(random_player.origin, self.spawn_id);
	} else {
		Spawn_Powerup(self.origin, self.spawn_id);
	}
};

void() spawn_pu =
{
	self.classname = "spawn_pu";
	self.use = spawn_pu_use;
};

void() info_changesky_use =
{
	// Evil..
	string command = "sky ";
	command = strcat(command, self.name);
	localcmd(strcat(command, "\n"));
};

void() info_changesky =
{
	if (!self.name)
		objerror("[ERROR]: info_changesky entity with no skybox definition!\n");

	self.classname = "info_changesky";
	self.use = info_changesky_use;
};

// MARK: game_random

void() game_random_use =
{
	float random_chance = floor(random() * self.health) + 1;
	string selected_targetname = strzone(sprintf("%s_%d", self.name, random_chance));

	self.target = selected_targetname;
	SUB_UseTargets();
	self.target = "";
	strunzone(selected_targetname);
};

//
// game_random()
// Trigger-random-entity helper.
//
void() game_random =
{
	if (!self.health)
		objerror("[ERROR]: game_random entity with no \"health\" (max answer)!\n");

	if (!self.name)
		objerror("[ERROR]: game_random entity with no \"name\" (target entities)!\n");
	self.use = game_random_use;
};
