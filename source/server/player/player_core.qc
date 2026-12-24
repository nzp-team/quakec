/*
	server/player/player_core.qc

	Various stuff done for the player, including per-frame functions 
	like PlayerPreThink and PlayerPostThink, also client specific 
	stuff like PutClientInServer etc.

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

void(entity e) Light_None;
void() Spawns_Init;
void() SUB_UseTargets;
void() Gamemode_PlayerSpawn;
void() Gamemode_PlayerPostThink;
void(float score_earned) Gamemode_PlayerAddScore;
float(float current_max_health, float current_perks) Gamemode_GetMaxHealthForPlayer;
void(entity client) LastStand_UnlinkRevivee;
void() Perk_ResetPerkaColas;
void() Player_ApplyPushVelocity;
void(entity trigger, entity client) EachPlayer_ClearContacts;

#ifdef QUAKEC_TEST

void() Test_RunAllTests;

#endif // QUAKEC_TEST

#define PLAYER_START_HEALTH_EASY		125
#define PLAYER_START_HEALTH_NORMAL		100
#define PLAYER_START_HEALTH_HARD		75
#define PLAYER_START_HEALTH_NIGHTMARE	25

#define PLAYER_CROUCH_DIFFERENCE_HL 	25
#define PLAYER_PRONE_DIFFERENCE_HL 		23
#define PLAYER_CROUCH_DIFFERENCE_QK 	15
#define PLAYER_PRONE_DIFFERENCE_QK 		13

#define PLAYER_ANIM_WALK 				1
#define PLAYER_ANIM_SPRINT				2

#define PLAYER_STARTPOINTS_NORMAL		500
#define PLAYER_STARTPOINTS_LATE			1500

//
// Player 3rd Person Animations
//

// Walking
void() PAnim_Walk		=[   1,     PAnim_Walk1			] {self.frame = 0; self.tp_anim_time = time + 0.5;}
void() PAnim_Walk1		=[   2,     PAnim_Walk2			] {self.frame = 1;}
void() PAnim_Walk2		=[   3,     PAnim_Walk3			] {self.frame = 2;}
void() PAnim_Walk3		=[   4,     PAnim_Walk4			] {self.frame = 3;}
void() PAnim_Walk4		=[   5,     PAnim_Walk5			] {self.frame = 4;}
void() PAnim_Walk5		=[   6,     PAnim_Walk6			] {self.frame = 5;}
void() PAnim_Walk6		=[   7,     PAnim_Walk7			] {self.frame = 6;}
void() PAnim_Walk7		=[   8,     PAnim_Walk8			] {self.frame = 7;}
void() PAnim_Walk8		=[   9,     SUB_Null			] {self.frame = 8;}

// Sprinting
void() PAnim_Sprint 	=[	1,		PAnim_Sprint1		] {self.frame = 25; self.tp_anim_time = time + 0.65;}
void() PAnim_Sprint1 	=[	2,		PAnim_Sprint2		] {self.frame = 26;}
void() PAnim_Sprint2	=[	3,		PAnim_Sprint3		] {self.frame = 27;}
void() PAnim_Sprint3 	=[	4,		PAnim_Sprint4		] {self.frame = 28;}
void() PAnim_Sprint4 	=[	5,		PAnim_Sprint5		] {self.frame = 29;}
void() PAnim_Sprint5 	=[	6,		PAnim_Sprint6		] {self.frame = 30;}
void() PAnim_Sprint6 	=[	7,		SUB_Null			] {self.frame = 31;}

// Reloading
void() PAnim_Reload   	=[	1,		PAnim_Reload1	  	] {self.frame = 11; self.tp_anim_time = time + 1;}
void() PAnim_Reload1  	=[	2,		PAnim_Reload2	  	] {self.frame = 12;}
void() PAnim_Reload2  	=[	3,		PAnim_Reload3	  	] {self.frame = 13;}
void() PAnim_Reload3  	=[	4,		PAnim_Reload4	  	] {self.frame = 14;}
void() PAnim_Reload4  	=[	5,		PAnim_Reload5	  	] {self.frame = 15;}
void() PAnim_Reload5  	=[	6,		PAnim_Reload6	  	] {self.frame = 16;}
void() PAnim_Reload6  	=[	7,		PAnim_Reload7	  	] {self.frame = 17;}
void() PAnim_Reload7  	=[	8,		PAnim_Reload8	 	] {self.frame = 18;}
void() PAnim_Reload8  	=[	9,		PAnim_Reload9 		] {self.frame = 19;}
void() PAnim_Reload9   	=[	10,		PAnim_Reload10		] {self.frame = 20;}
void() PAnim_Reload10 	=[	11,		PAnim_Reload11		] {self.frame = 21;}
void() PAnim_Reload11 	=[	12,		PAnim_Reload12		] {self.frame = 22;}
void() PAnim_Reload12 	=[	13,		PAnim_Reload13		] {self.frame = 23;}
void() PAnim_Reload13 	=[	14,		SUB_Null			] {self.frame = 24;}

// Firing
void() PAnim_Fire 		=[	1,		PAnim_Fire1	  		] {self.frame = 9; self.tp_anim_time = time + 0.25;}
void() PAnim_Fire1 		=[	2,		SUB_Null	  		] {self.frame = 10;}

// Melee
void() PAnim_Melee 		=[	1,		PAnim_Melee1	  	] {self.frame = 49; self.tp_anim_time = time + 0.65;}
void() PAnim_Melee1 	=[	2,		PAnim_Melee2	  	] {self.frame = 50;}
void() PAnim_Melee2 	=[	3,		PAnim_Melee3	  	] {self.frame = 51;}
void() PAnim_Melee3 	=[	4,		PAnim_Melee4	  	] {self.frame = 52;}
void() PAnim_Melee4 	=[	5,		PAnim_Melee5	  	] {self.frame = 53;}
void() PAnim_Melee5 	=[	6,		PAnim_Melee6	  	] {self.frame = 54;}
void() PAnim_Melee6 	=[	7,		SUB_Null	  		] {self.frame = 55;}

// Weapon Swap
void() PAnim_Swap 		=[	1,		PAnim_Swap1	  		] {self.frame = 56; self.tp_anim_time = time + 1;}
void() PAnim_Swap1 		=[	2,		PAnim_Swap2	  		] {self.frame = 57;}
void() PAnim_Swap2 		=[	3,		PAnim_Swap3	  		] {self.frame = 58;}
void() PAnim_Swap3 		=[	4,		PAnim_Swap4	  		] {self.frame = 59;}
void() PAnim_Swap4 		=[	5,		PAnim_Swap5	  		] {self.frame = 60;}
void() PAnim_Swap5 		=[	6,		PAnim_Swap6	  		] {self.frame = 61;}
void() PAnim_Swap6 		=[	7,		PAnim_Swap7	  		] {self.frame = 62;}
void() PAnim_Swap7 		=[	8,		PAnim_Swap8	  		] {self.frame = 63;}
void() PAnim_Swap8 		=[	9,		SUB_Null	  		] {self.frame = 64;}

// Enter Dolphin Dive 
void() PAnim_EnterDive 	=[	1,		PAnim_EnterDive1	] {self.frame = 203; self.tp_anim_time = time + 5;}
void() PAnim_EnterDive1 =[	2,		PAnim_EnterDive2	] {self.frame = 204;}
void() PAnim_EnterDive2 =[	3,		PAnim_EnterDive3	] {self.frame = 205;}
void() PAnim_EnterDive3 =[	4,		PAnim_EnterDive4	] {self.frame = 206;}
void() PAnim_EnterDive4 =[	5,		SUB_Null			] {self.frame = 207;}

// Flop from Dive
void() PAnim_Flop 		=[	1,		PAnim_Flop1			] {self.frame = 208; self.tp_anim_time = time + 1; nzp_rumble(self, 1000, 1200, 75);}
void() PAnim_Flop1 		=[	2,		PAnim_Flop2			] {self.frame = 209;}
void() PAnim_Flop2 		=[	3,		PAnim_Flop3			] {self.frame = 210;}
void() PAnim_Flop3 		=[	4,		SUB_Null			] {self.frame = 211;}

// Enter Stand
void() PAnim_Stand 		=[  1, 		PAnim_Stand1		] {self.frame = 114; self.tp_anim_time = time + 1;}
void() PAnim_Stand1 	=[  2, 		PAnim_Stand2		] {self.frame = 113;}
void() PAnim_Stand2 	=[  3, 		SUB_Null			] {self.frame = 0;}

// Enter Crouch
void() PAnim_Crouch 	=[  1, 		PAnim_Crouch1		] {self.frame = 113; self.tp_anim_time = time + 0.5;}
void() PAnim_Crouch1 	=[  2, 		PAnim_Crouch2		] {self.frame = 114;}
void() PAnim_Crouch2 	=[  3, 		SUB_Null			] {self.frame = 115;}

// Walking, while Crouch
void() PAnim_CrouchWalk =[  1, 		PAnim_CrouchWalk1	] {self.frame = 116; self.tp_anim_time = time + 0.5;}
void() PAnim_CrouchWalk1=[  2, 		PAnim_CrouchWalk2	] {self.frame = 117;}
void() PAnim_CrouchWalk2=[  3, 		PAnim_CrouchWalk3	] {self.frame = 118;}
void() PAnim_CrouchWalk3=[  4, 		PAnim_CrouchWalk4	] {self.frame = 119;}
void() PAnim_CrouchWalk4=[  5, 		PAnim_CrouchWalk5	] {self.frame = 120;}
void() PAnim_CrouchWalk5=[  6, 		PAnim_CrouchWalk6	] {self.frame = 121;}
void() PAnim_CrouchWalk6=[  7, 		PAnim_CrouchWalk7	] {self.frame = 122;}
void() PAnim_CrouchWalk7=[  8, 		PAnim_CrouchWalk8	] {self.frame = 123;}
void() PAnim_CrouchWalk8=[  9, 		SUB_Null			] {self.frame = 124;}

// Reloading, while Crouch
void() PAnim_CrReload   =[	1,		PAnim_CrReload1	  	] {self.frame = 128; self.tp_anim_time = time + 1;}
void() PAnim_CrReload1  =[	2,		PAnim_CrReload2	  	] {self.frame = 129;}
void() PAnim_CrReload2  =[	3,		PAnim_CrReload3	  	] {self.frame = 130;}
void() PAnim_CrReload3  =[	4,		PAnim_CrReload4	  	] {self.frame = 131;}
void() PAnim_CrReload4  =[	5,		PAnim_CrReload5	  	] {self.frame = 132;}
void() PAnim_CrReload5  =[	6,		PAnim_CrReload6	  	] {self.frame = 133;}
void() PAnim_CrReload6  =[	7,		PAnim_CrReload7	  	] {self.frame = 134;}
void() PAnim_CrReload7  =[	8,		PAnim_CrReload8	 	] {self.frame = 135;}
void() PAnim_CrReload8  =[	9,		PAnim_CrReload9 	] {self.frame = 136;}
void() PAnim_CrReload9  =[	10,		SUB_Null			] {self.frame = 115;}

// Firing, while Crouch
void() PAnim_CrouchFire =[	1,		PAnim_CrouchFire1	] {self.frame = 126; self.tp_anim_time = time + 0.25;}
void() PAnim_CrouchFire1=[	2,		SUB_Null	  		] {self.frame = 127;}

// Enter Prone
void() PAnim_Prone 		=[  1, 		PAnim_Prone1		] {self.frame = 154; self.tp_anim_time = time + 1.5;}
void() PAnim_Prone1 	=[  2, 		PAnim_Prone2		] {self.frame = 155;}
void() PAnim_Prone2 	=[  3, 		PAnim_Prone3		] {self.frame = 156;}
void() PAnim_Prone3 	=[  4, 		PAnim_Prone4		] {self.frame = 157;}
void() PAnim_Prone4 	=[  5, 		PAnim_Prone5		] {self.frame = 158;}
void() PAnim_Prone5 	=[  6, 		PAnim_Prone6		] {self.frame = 159;}
void() PAnim_Prone6 	=[  7, 		PAnim_Prone7		] {self.frame = 160;}
void() PAnim_Prone7 	=[  8, 		PAnim_Prone8		] {self.frame = 161;}
void() PAnim_Prone8 	=[  9, 		SUB_Null			] {self.frame = 162;}

// Walking, while Prone
void() PAnim_ProneWalk	=[  1, 		PAnim_ProneWalk1	] {self.frame = 162; self.tp_anim_time = time + 1.5;}
void() PAnim_ProneWalk1	=[  2, 		PAnim_ProneWalk2	] {self.frame = 163;}
void() PAnim_ProneWalk2	=[  3, 		PAnim_ProneWalk3	] {self.frame = 164;}
void() PAnim_ProneWalk3	=[  4, 		PAnim_ProneWalk4	] {self.frame = 165;}
void() PAnim_ProneWalk4	=[  5, 		PAnim_ProneWalk5	] {self.frame = 166;}
void() PAnim_ProneWalk5	=[  6, 		PAnim_ProneWalk6	] {self.frame = 167;}
void() PAnim_ProneWalk6	=[  7, 		PAnim_ProneWalk7	] {self.frame = 168;}
void() PAnim_ProneWalk7	=[  8, 		PAnim_ProneWalk8	] {self.frame = 169;}
void() PAnim_ProneWalk8	=[  9, 		PAnim_ProneWalk9	] {self.frame = 170;}
void() PAnim_ProneWalk9	=[  10, 	PAnim_ProneWalk10	] {self.frame = 171;}
void() PAnim_ProneWalk10=[  11, 	PAnim_ProneWalk11	] {self.frame = 172;}
void() PAnim_ProneWalk11=[  12, 	PAnim_ProneWalk12	] {self.frame = 173;}
void() PAnim_ProneWalk12=[  13, 	SUB_Null			] {self.frame = 174;}

// Reloading, while Prone
void() PAnim_PrReload   =[	1,		PAnim_PrReload1	  	] {self.frame = 176; self.tp_anim_time = time + 1;}
void() PAnim_PrReload1  =[	2,		PAnim_PrReload2	  	] {self.frame = 177;}
void() PAnim_PrReload2  =[	3,		PAnim_PrReload3	  	] {self.frame = 178;}
void() PAnim_PrReload3  =[	4,		PAnim_PrReload4	  	] {self.frame = 179;}
void() PAnim_PrReload4  =[	5,		PAnim_PrReload5	  	] {self.frame = 180;}
void() PAnim_PrReload5  =[	6,		PAnim_PrReload6	  	] {self.frame = 181;}
void() PAnim_PrReload6  =[	7,		SUB_Null	  		] {self.frame = 162;}

// Enter Crouch, from Prone
void() PAnim_UpCrouch 	=[  1, 		PAnim_UpCrouch1		] {self.frame = 161; self.tp_anim_time = time + 1;}
void() PAnim_UpCrouch1 	=[  2, 		PAnim_UpCrouch2		] {self.frame = 160;}
void() PAnim_UpCrouch2 	=[  3, 		PAnim_UpCrouch3		] {self.frame = 159;}
void() PAnim_UpCrouch3 	=[  4, 		PAnim_UpCrouch4		] {self.frame = 158;}
void() PAnim_UpCrouch4 	=[  5, 		PAnim_UpCrouch5		] {self.frame = 157;}
void() PAnim_UpCrouch5 	=[  6, 		PAnim_UpCrouch6		] {self.frame = 156;}
void() PAnim_UpCrouch6 	=[  7, 		PAnim_UpCrouch7		] {self.frame = 155;}
void() PAnim_UpCrouch7 	=[  8, 		PAnim_UpCrouch8		] {self.frame = 154;}
void() PAnim_UpCrouch8 	=[  9, 		SUB_Null			] {self.frame = 115;}

// Enter Last Stand
void() PAnim_GetDown	=[	1, 		PAnim_GetDown1		] {self.frame = 32; self.tp_anim_time = time + 1;};
void() PAnim_GetDown1	=[	2, 		PAnim_GetDown2		] {self.frame = 33;};
void() PAnim_GetDown2	=[	3, 		PAnim_GetDown3		] {self.frame = 34;};
void() PAnim_GetDown3	=[	4, 		PAnim_GetDown4		] {self.frame = 35;};
void() PAnim_GetDown4	=[	5, 		PAnim_GetDown5		] {self.frame = 36;};
void() PAnim_GetDown5	=[	6, 		SUB_Null			] {self.frame = 37;};

// Firing, while in Last Stand
void() PAnim_LastFire 	=[	1,		PAnim_LastFire1		] {self.frame = 36; self.tp_anim_time = time + 0.25;}
void() PAnim_LastFire1  =[	2,		SUB_Null			] {self.frame = 37;} 

// Leave Last Stand
void() PAnim_GetUp 		=[	1,		PAnim_GetUp1		] {self.frame = 39; self.tp_anim_time = time + 1;}
void() PAnim_GetUp1		=[	2,		PAnim_GetUp2		] {self.frame = 40;}
void() PAnim_GetUp2		=[	3,		PAnim_GetUp3		] {self.frame = 41;}
void() PAnim_GetUp3		=[	4,		PAnim_GetUp4		] {self.frame = 42;}
void() PAnim_GetUp4		=[	5,		PAnim_GetUp5		] {self.frame = 43;}
void() PAnim_GetUp5		=[	6,		PAnim_GetUp6		] {self.frame = 44;}
void() PAnim_GetUp6		=[	7,		PAnim_GetUp7		] {self.frame = 45;}
void() PAnim_GetUp7		=[	8,		PAnim_GetUp8		] {self.frame = 46;}
void() PAnim_GetUp8		=[	9,		PAnim_GetUp9		] {self.frame = 47;}
void() PAnim_GetUp9		=[	10,		SUB_Null			] {self.frame = 48;}


#define forward 	0
#define backward 	1
#define left 		2
#define right 		3
#define all_move    -1

float(float dir) checkMovement =
{	
	switch(dir) {
		case forward:
			if (self.movement_x > 0)
				return 1;
		break;
		case backward:
			if (self.movement_x < 0)
				return 1;
		break;
		case right:
			if (self.movement_y > 0)
				return 1;
		break;
		case left:
			if (self.movement_y < 0)
				return 1;
		break;
		case all_move:
			if (self.movement_x || self.movement_y)
				return 1;
		break;
		default:
			return 0;
	}
}

#define Player_RemoveScore(who, value)	Player_ChangeScore(who, -value, false)
#define Player_AddScore(who, value, impacted_by_2x_points) Player_ChangeScore(who, value, impacted_by_2x_points)

//
// Player_ChangeScore(who, value, impacted_by_2x_points)
// Appends the given value to the provided clients
// current score, potentially multiplied if the
// Double Points Power-Up is active.
//
void(entity who, float value, float impacted_by_2x_points) Player_ChangeScore =
{
	if (who.classname != "player" || value == 0)
		return;
	
	if (who.downed && (value < 0 || !game_modifiers.gameplay.player.can_earn_points_in_last_stand))
		return;

	if (value < 0 && who.points < -value) {
		who.points = 0;
		return;
	}

	// Multiply the value if it is to be impacted by Double
	// Points
	if (impacted_by_2x_points && x2_finished > time)
		value *= game_modifiers.gameplay.powerups.powerup_double_points.score_multiplier;

	// The value was positive, so we should do two things:
	// 1. add this to our point threshold check for Power-Up
	//    spawning.
	// 2. add the value to our total score, which is displayed
	//    at the end of the game to rank every player.
	if (value > 0) {
		who.score += value;
		total_powerup_points += value;

		entity old_self = self;
		self = who;
		Gamemode_PlayerAddScore(value);
		self = old_self;
	}

	// Append the value to our current score.
	who.points += value;
};

//
// Player_CanStandHere
// Performs a tracebox and will return true
// if the player can stance in their current
// space.
//
float(entity who) Player_CanStandHere =
{
	// There shouldn't be any real reason we'd care about this since beta maps don't support
	// stance changing impacting the bbox, but still, consistency..
	if (map_compatibility_mode == MAP_COMPAT_BETA)
		tracebox(who.origin, PLAYER_MINS_QUAKE, PLAYER_MAXS_QUAKE, who.origin, true, who);
	else
		tracebox(who.origin, PLAYER_MINS_STANDING, PLAYER_MAXS_STANDING, who.origin, true, who);

	return !trace_startsolid;
}

//
// Player_SetStance(who, preferred_stance, play_animation)
// Lowers the camera height as needed, registers
// preferred stance, plays animation, and sets 
// bounding box (if applicable).
//
void(entity who, float preferred_stance, float play_animation) Player_SetStance =
{
	// Don't bother if we're already the desired stance, or if it wasn't valid
	if (who.stance == preferred_stance || preferred_stance < 0 || preferred_stance > 2)
		return;

	// First check -- if we want to stand, only crouch if there
	// is no space for it.
	if (preferred_stance == PLAYER_STANCE_STAND && !Player_CanStandHere(who))
		preferred_stance = PLAYER_STANCE_CROUCH;

	// Set the bounding box
	if (map_compatibility_mode != MAP_COMPAT_BETA) {
		if (preferred_stance != PLAYER_STANCE_STAND)
			setsize(self, PLAYER_MINS_CROUCHING, PLAYER_MAXS_CROUCHING);
		else
			setsize(self, PLAYER_MINS_STANDING, PLAYER_MAXS_STANDING);
	}

	// NZ:P Beta should change the stances by a different amount,
	// to avoid looking like you're in the ground..
	float height_diff_crouch, height_diff_prone;
	if (map_compatibility_mode == MAP_COMPAT_BETA) {
		height_diff_crouch = PLAYER_CROUCH_DIFFERENCE_QK;
		height_diff_prone = PLAYER_PRONE_DIFFERENCE_QK;
	} else {
		height_diff_crouch = PLAYER_CROUCH_DIFFERENCE_HL;
		height_diff_prone = PLAYER_PRONE_DIFFERENCE_HL;
	}

	// Derive the target height for stances from the standing view height.
	float standing_view_height;
	if (map_compatibility_mode == MAP_COMPAT_BETA)
		standing_view_height = VIEW_OFS_QK[2];
	else
		standing_view_height = VIEW_OFS_HL[2];

	switch (preferred_stance) {
		case PLAYER_STANCE_STAND:
			who.new_ofs_z = standing_view_height;
			break;
		case PLAYER_STANCE_CROUCH:
			who.new_ofs_z = standing_view_height - height_diff_crouch;
			break;
		case PLAYER_STANCE_PRONE:
			who.new_ofs_z = standing_view_height - height_diff_crouch - height_diff_prone;
			break;
	}

	// Set the stance value
	who.stance = preferred_stance;

	// Animation playback
	if (play_animation == true) {
		entity tempe = self;
		self = who;

		switch(who.stance) {
			case PLAYER_STANCE_STAND: PAnim_Stand(); break;
			case PLAYER_STANCE_CROUCH: PAnim_Crouch(); break;
			case PLAYER_STANCE_PRONE: PAnim_Prone(); break;
			default: break;
		}

		self = tempe;
	}
}

void() Player_UpdateViewHeight =
{
	self.changestance = self.view_ofs_z != self.new_ofs_z;
	if (self.view_ofs_z > self.new_ofs_z)
		self.view_ofs_z--;
	else if (self.view_ofs_z < self.new_ofs_z)
		self.view_ofs_z++;

	if (self.view_ofs_z > 32) {
		self.view_ofs_z = 32;
		self.changestance = false;
	}
};

//
// Player_InitiateProgressBar(who, duration, label)
// Kicks-off progress bar for the server to interpret
// and render on the client side.
//
void(entity who, float duration, string label) Player_InitiateProgressBar =
{
	who.progress_bar_time = duration;
	who.progress_bar_start = time;
	who.progress_bar_percent = 0;
	who.progress_bar = 1;
	if (who.bot_slot)
		return;
	msg_entity = who;
	WriteByte(MSG_ONE, SVC_PROGRESSLABEL);
	WriteString(MSG_ONE, label);
};

//
// Player_RemoveProgressBar(who)
// Resets progress bar status for client.
//
void(entity who) Player_RemoveProgressBar =
{
	who.progress_bar = who.progress_bar_start = who.progress_bar_time = who.progress_bar_percent = 0;
};

//
// Player_UpdateProgressBar()
// Increments progress bar percentage for client rendering updates.
//
void() Player_UpdateProgressBar =
{
	if (self.progress_bar_time) {
		if (time > self.progress_bar_start + self.progress_bar_time) {
			Player_RemoveProgressBar(self);
			return;
		}
		self.progress_bar_percent = clamp((time - self.progress_bar_start) / self.progress_bar_time, 0, 1);
		self.progress_bar = 1 + floor(100 * self.progress_bar_percent);
	}
};

//
// Player_UseprintWithWait(who, active_ent, useprint_index, cost)
// For avoiding issues with overlapping bounding boxes for specific
// machines.
//
.entity last_looked_ent;
.float last_looked_time;
void(entity who, entity active_ent, float useprint_index, float cost) Player_UseprintWithWait =
{
	if (who.bot_slot)
		return;
	// Small delay before we can interact with a new entity to
	// mitigate overlapping bboxes causing problems.
	if (who.last_looked_time >= time && active_ent != who.last_looked_ent)
		return false;

	if (who.last_looked_time < time) {
		who.last_looked_time = time + 0.15;
		who.last_looked_ent = active_ent;
	}

	if (who.last_looked_ent == active_ent)
		useprint(who, useprint_index, cost);
};

//
// Player_UseButtonPressed(who, active_ent)
// Logic for checking if the use button is pressed
// and appropriate conditions are met for validity.
//
float(entity who, entity active_ent) Player_UseButtonPressed =
{
	// Bot use is addressed to one trigger, even when several overlap.
	if (who.bot_slot)
		return who.button7 && who.last_looked_ent == active_ent;

#ifdef QUAKEC_TEST

	if (who.button7)
		return true;

	return false;

#else
	// Small delay before we can interact with a new entity to
	// mitigate overlapping bboxes causing problems.
	if (who.last_looked_time >= time && active_ent != who.last_looked_ent)
		return false;

	if (who.button7) {
		return true;
	}

	return false;
#endif // QUAKEC_TEST
};

//
// Player_GetNumPerks(who)
// Returns the quantity of Perk-A-Colas
// a Client currently has.
//
float(entity who) Player_GetNumPerks =
{
	float num_perks = 0;
	if (who.perks & 0x01) num_perks++;
    if (who.perks & 0x02) num_perks++;
    if (who.perks & 0x04) num_perks++;
    if (who.perks & 0x08) num_perks++;
    if (who.perks & 0x10) num_perks++;
    if (who.perks & 0x20) num_perks++;
    if (who.perks & 0x40) num_perks++;
    if (who.perks & 0x80) num_perks++;
    if (who.perks & P_CHERRY) num_perks++;
	return num_perks;
};

//
// Player_CanUseMapControls(client)
// Limits map controls to living players.
//
float(entity client) Player_CanUseMapControls =
{
	return client != world && client.classname == "player"
		&& !client.is_spectator && !client.downed && client.health > 0;
};

//
// Player_RestoreMapMovement(client)
// Restores the movetype before physics or when a movement lock ends.
//
void(entity client) Player_RestoreMapMovement =
{
	if (!client.map_saved_movetype)
		return;

	if (client.movetype == MOVETYPE_NONE)
		client.movetype = client.map_saved_movetype - 1;
	client.map_saved_movetype = 0;
};

//
// Player_SetMapHUD(client, hidden)
// Updates cinematic HUD mode on the specified client.
//
void(entity client, float hidden) Player_SetMapHUD =
{
	if (hidden)
		client.map_control_flags |= PLAYER_CONTROL_HIDEHUD;
	else
		client.map_control_flags &= ~PLAYER_CONTROL_HIDEHUD;

	if (client.flags & FL_CLIENT) {
		if (hidden)
			stuffcmd(client, "cl_cinematic 1\n");
		else
			stuffcmd(client, "cl_cinematic 0\n");
	}
};

//
// Player_ClearMapControls(client)
// Clears map controls and contact cooldowns on death, spawn or disconnect.
//
void(entity client) Player_ClearMapControls =
{
	Player_RestoreMapMovement(client);
	if (client.map_control_flags & PLAYER_CONTROL_HIDEHUD)
		Player_SetMapHUD(client, false);
	client.map_control_flags = 0;
	client.map_lockangles = '0 0 0';

	entity trigger = find(world, classname, "trigger_eachplayer");
	while (trigger != world) {
		EachPlayer_ClearContacts(trigger, client);
		trigger = find(trigger, classname, "trigger_eachplayer");
	}
};

//
// Player_MapControlsStartFrame()
// Vril processes movement input before StartFrame. Restore normal movement
// here so game logic, pushers and player physics see the original movetype.
//
void() Player_MapControlsStartFrame =
{
	entity client = find(world, classname, "player");
	while (client != world) {
		Player_RestoreMapMovement(client);
		if (client.map_control_flags && !Player_CanUseMapControls(client))
			Player_ClearMapControls(client);
		client = find(client, classname, "player");
	}
};

//
// Player_MapControlsEndFrame()
// Suppresses movement input until StartFrame restores player physics.
//
void() Player_MapControlsEndFrame =
{
	entity client = find(world, classname, "player");
	while (client != world) {
		if (client.map_control_flags & PLAYER_CONTROL_FROZEN) {
			// Teleporters can set a new view direction after PlayerPreThink.
			if ((client.map_control_flags & PLAYER_CONTROL_LOCKLOOK) && client.fixangle)
				client.map_lockangles = client.angles;

			if (Player_CanUseMapControls(client) && !client.map_saved_movetype) {
				client.map_saved_movetype = client.movetype + 1;
				client.movetype = MOVETYPE_NONE;
			}
		}
		client = find(client, classname, "player");
	}
};

//
// Player_ApplyMapControls()
// Applies the player's view lock and passive drag while input is suppressed.
//
void() Player_ApplyMapControls =
{
	if (!(self.map_control_flags & PLAYER_CONTROL_FROZEN))
		return;

	self.maxspeed = 0;
	self.button2 = 0;
	if (self.map_control_flags & PLAYER_CONTROL_LOCKLOOK) {
		if (self.fixangle)
			self.map_lockangles = self.angles;
		self.v_angle = self.map_lockangles;
		self.angles = self.map_lockangles;
		self.fixangle = true;
	} else if (!self.fixangle) {
		self.angles_x = -self.v_angle_x / 3;
		self.angles_y = self.v_angle_y;
	}

	// SV_ClientThink normally applies friction along with input acceleration.
	if (self.waterlevel >= 2 && self.movetype != MOVETYPE_NOCLIP) {
		self.velocity *= clamp(1 - frametime * cvar("sv_friction"), 0, 1);
	} else if (self.flags & FL_ONGROUND) {
		vector horizontal = self.velocity;
		horizontal_z = 0;
		float speed = vlen(horizontal);
		if (!speed)
			return;

		vector start = self.origin + horizontal / speed * 16;
		start_z = self.origin_z + self.mins_z;
		traceline(start, start - '0 0 34', true, self);
		float friction = cvar("sv_friction");
		if (trace_fraction == 1)
			friction *= cvar("edgefriction");
		float control = speed;
		if (control < cvar("sv_stopspeed"))
			control = cvar("sv_stopspeed");
		self.velocity *= clamp(speed - frametime * control * friction, 0, speed) / speed;
	}
};

void() PlayerJump =
{
	if ((self.map_control_flags & PLAYER_CONTROL_FROZEN) || !(self.flags & FL_ONGROUND)
	    || !(self.flags & FL_JUMPRELEASED)
		|| self.downed 
		|| self.dive ) {
		return;
	}
			
	self.flags = self.flags - (self.flags & FL_JUMPRELEASED);

	if (self.button2)
		self.button2 = 0;
	
	self.oldz = self.origin_z;

	self.velocity_z = 230;
}

void(float override) JumpCheck =
{
	if (self.movetype == MOVETYPE_NOCLIP || self.map_control_flags & PLAYER_CONTROL_FROZEN)
		return;

#ifndef FTE

	override = 0;

#endif // FTE

	if(self.button2 || override) {
		if (self.downed)
			return;
			
		if (self.stance == PLAYER_STANCE_STAND) {
			PlayerJump();
		} else if (self.view_ofs_z == self.new_ofs_z && (self.flags & FL_ONGROUND)) {
			Player_SetStance(self, PLAYER_STANCE_STAND, true);
		}
	} else
		self.flags = self.flags | FL_JUMPRELEASED;
}


void() EndGame_UpdateClient;

.entity spectator_target;
.float spectator_buttons;
.float watched_until;

float(entity player) Spectator_CanWatch =
{
	return player.classname == "player" && !player.is_spectator && !player.downed && player.health > 0;
};

//
// Spectator_Cycle(reverse)
// Walk the client slots in scoreboard order, wrapping at either end.
//
entity(float reverse) Spectator_Cycle =
{
	entity current = self.spectator_target;
	entity player = world, first = world, next = world;
	while ((player = find(player, classname, "player"))) {
		if (!Spectator_CanWatch(player) || player == self)
			continue;
		if (!first || reverse)
			first = player;
		if (reverse) {
			if (etof(player) < etof(current))
				next = player;
		} else if (etof(player) > etof(current))
			return player;
	}
	return next ? next : first;
};

void() Spectator_Think =
{
	float buttons = (self.button0 ? 1 : 0) | (self.button8 ? 2 : 0);
	float pressed = buttons & ~self.spectator_buttons;
	self.spectator_buttons = buttons;
	if (pressed || !Spectator_CanWatch(self.spectator_target))
		self.spectator_target = Spectator_Cycle(pressed == 2);

	entity target = self.spectator_target;
	if (!target)
		return;
	target.watched_until = time + 0.25;
	if (self.origin != target.origin)
		setorigin(self, target.origin);
};

void() PlayerPreThink =
{
	if (in_endgame_sequence) {
		self.spectator_target = world;
		if (self.classname == "player" || self.is_spectator)
			EndGame_UpdateClient();
		return;
	}

	if (self.is_spectator) {
		Spectator_Think();
		return;
	}

	if (self.downed) {
		self.maxspeed = 30;
	} else {

		// Walk slower to account for NZ:P Beta Scaling.
		if (map_compatibility_mode == MAP_COMPAT_BETA)
			self.maxspeed = 150;
		else
			self.maxspeed = 190;

		if (self.sprinting) {

#ifdef FTE

			// viewbob when running 
			self.punchangle_y = 0.6*sin(time*10);

#endif // FTE

			//playrun1();
			self.maxspeed *= 1.5; // down from 1.66x, to match WaW
		} else if (!self.sprinting && !self.zoom) {

#ifdef FTE
				
			if (checkMovement(-1))
				self.punchangle_x = 0.25*sin(time*15);	

#endif // FTE

		} else if (self.zoom != 3) {
			self.maxspeed *= 0.5;
		} 

		// Speed Penalty
		if (self.speed_penalty_time > time)
		{
			self.maxspeed *= self.speed_penalty;
		} else {
			self.speed_penalty = 1;
		}
		
		switch(self.stance) {
			case 1:
				self.maxspeed *= 0.65;
				break;
			case 0:
				self.maxspeed *= 0.25;
				break;		
		}

#ifdef FTE

		if (checkMovement(backward)) {
			self.maxspeed *= 0.7;
		} else if (checkMovement(left) || checkMovement(right)) {
			self.maxspeed *= 0.8;
		}

#endif // FTE

		if (!self.isBuying)
			self.maxspeed *= GetWeaponWalkSpeed(self.perks, self.weapon);
	}
	Player_ApplyMapControls();
	
	if (waypoint_mode) {
		Waypoint_Logic();
	} else {
		WeaponCore_ClientLogic();
	}

	JumpCheck(0);
	Player_ApplyPushVelocity();

	// Fire effect
	if (self.onfire) {
		Effect_Fire(self.origin);

		if (self.fire_timeout < time)
			self.onfire = false;
	}

	// Flamethrower-based weapon cooldown/refuel process.
	if (self.ltime < time) {
		float weapon_slot = Weapon_PlayerHasWeaponWithFiretype(self, FIRETYPE_FLAME);

		if (weapon_slot == 0)
			return;

		weapon_slot--;
		if (self.weapons[weapon_slot].weapon_magazine == 0 && !self.cooldown) {
			self.cooldown = true;
		}

		if (self.cooldown && self.weapons[weapon_slot].weapon_magazine > 20)
			self.cooldown = false;
		
		if (self.weapons[weapon_slot].weapon_magazine < getWeaponMag(self.weapons[weapon_slot].weapon_id)) {
			self.weapons[weapon_slot].weapon_magazine += 1;
		}

		self.ltime = time + 0.1;
	}
};

.float player_trace_time;
void() PU_UpdateHUD;

void() PlayerPostThink =
{
	if (!self.bot_slot)
		Inventory_SendUpdates();
	if (!self.bot_slot || self.watched_until > time)
		PU_UpdateHUD();

	if (in_endgame_sequence)
		return;

#ifdef FTE

	// Network everything
	self.SendFlags = 1;

	// Used to tell which gun to fire for akimbo weapons
	self.is_using_gamepad = stof(infokey(self, "using_gamepad"));
	
	// Obtain menu state from CSQC via infokeys.
	self.is_in_menu = stof(infokey(self, "in_menu"));
	if (self.is_in_menu != 1)
		if (infokey(self, "chat") == "1")
			self.is_in_menu = 2;
	

#endif // FTE

	if (self.is_spectator) {
		// The last human may be watching a squad of bots.
		Zoning_UpdateAllZones(false);
		return;
	}

	//landsound
	if((self.oldvelocity_z < -212) && (self.flags & FL_ONGROUND))
	{
		Sound_PlaySound(self, "sounds/player/land.wav", SOUND_TYPE_PLAYER_FOOTSTEP, SOUND_PRIORITY_PLAYALWAYS);
		self.lastsound_time = time - 0.15;
	}

	// Walking Animations
	if (self.tp_anim_time < time && self.reload_delay < time && self.reload_delay2 < time 
	&& self.fire_delay < time && self.fire_delay2 < time && self.knife_delay < time) {
		if (vlen(self.velocity) > 20) {
			if (self.sprinting) {
				PAnim_Sprint();
				self.tp_anim_type = PLAYER_ANIM_SPRINT;
			} else {
				self.tp_anim_type = PLAYER_ANIM_WALK;
				switch(self.stance) {
					case 2: PAnim_Walk(); break;
					case 1: PAnim_CrouchWalk(); break;
					case 0: PAnim_ProneWalk(); break;
				}
			}
		} else {
			// Stand still so Crouch Walk isn't stuck in place
			switch(self.stance) {
				case 2: self.frame = 0; break;
				case 1: self.frame = 115; break;
				case 0: self.frame = 162; break;
			}

			// If we're downed force set the last stand idle frame as well
			// so the player doesn't look like they're just prone.
			if (self.downed)
				self.frame = 37;
		}
	}
	
#ifdef FTE

	//footsteps
	if((vlen(self.velocity) > 20) &&(( time - self.lastsound_time > 0.4) || (time - self.lastsound_time > 0.3 && self.sprinting)) && (self.flags & FL_ONGROUND))
	{
		float movelen = vlen(input_movevalues);
		if(movelen > 300)
		{		
			local float ran = random();
			if(ran > 0.8)
				Sound_PlaySound(self, "sounds/player/footstep1.wav", SOUND_TYPE_PLAYER_FOOTSTEP, SOUND_PRIORITY_PLAYALWAYS);
			else if(ran > 0.6)
				Sound_PlaySound(self, "sounds/player/footstep2.wav", SOUND_TYPE_PLAYER_FOOTSTEP, SOUND_PRIORITY_PLAYALWAYS);
			else if(ran > 0.4)
				Sound_PlaySound(self, "sounds/player/footstep3.wav", SOUND_TYPE_PLAYER_FOOTSTEP, SOUND_PRIORITY_PLAYALWAYS);
			else if(ran > 0.2)
				Sound_PlaySound(self, "sounds/player/footstep4.wav", SOUND_TYPE_PLAYER_FOOTSTEP, SOUND_PRIORITY_PLAYALWAYS);
			else
				Sound_PlaySound(self, "sounds/player/footstep5.wav", SOUND_TYPE_PLAYER_FOOTSTEP, SOUND_PRIORITY_PLAYALWAYS);
			self.lastsound_time = time;
		}
	}

#endif // FTE
	
	// Health Regeneration
	if (self.health_delay < time && self.health != self.max_health && !self.downed)
	{
		// If we weren't super low on health, regen is instant.
		if (self.health_was_very_low == true) {
			self.health += 120 * frametime * game_modifiers.gameplay.player.health_regeneration.regeneration_multiplier;
		} else {
			// Was 100% instant, but this delays it by only a few
			// frames so the graphic doesn't just vanish when healed.
			self.health += 300 * frametime * game_modifiers.gameplay.player.health_regeneration.regeneration_multiplier;
		}

		// Make sure we mark that we weren't just super hurt anymore.
		if (self.max_health <= self.health) {
			self.health = self.max_health;
			self.health_was_very_low = false;
		}
	}

	if (self.downed && self.firer != world) {
		// Has our revivee left the vicinity of our revive trigger?
		if (fabs(vlen(self.origin - self.firer.origin)) >= 72) {
			LastStand_UnlinkRevivee(self);
		}
	}

	// Keep track of any active progress bars.
	Player_UpdateProgressBar();

	if (self.sprinting) {
		self.sprint_timer = self.sprint_duration + (time - self.sprint_start_time);
		
#ifndef FTE

		if (!self.velocity || self.stance != 2) {
			W_SprintStop();
		}

#else

		if (!self.velocity || !checkMovement(0) || self.stance != 2) { //moto (FIXME) -- move me!
			W_SprintStop();
		}

#endif // FTE
		
		if (self.perks & P_STAMIN) {
			if (self.sprint_timer > sprint_max_time * game_modifiers.gameplay.perksacola.perk_staminup_stamina_recharge_multiplier) {
				W_SprintStop();
			}
		}
		else
		{
			if (self.sprint_timer > sprint_max_time) {
				W_SprintStop();
			}
		}

	} else if (self.sprint_duration > 0.0) 	{
		self.sprint_rest_time = (time - self.sprint_stop_time);
	}

	self.oldvelocity = self.velocity;

	// Perform a traceline to keep track of entities directly
	// in front of the player.
	// Also don't do it every frame because that's really tough
	// on perf.
	if ((!self.bot_slot || self.watched_until > time) && self.player_trace_time <= time) {
		vector source;

		makevectors (self.v_angle);
		source = self.origin + self.view_ofs;

#ifdef FTE

		self.dimension_hit = HITBOX_DIM_LIMBS | HITBOX_DIM_ZOMBIES;

#endif // FTE

		traceline (source, source + v_forward*800*1.2, 0, self);

#ifdef FTE

		self.dimension_hit = HITBOX_DIM_ZOMBIES;

#endif // FTE


		// use .head here to avoid expanding ent struct
		if (!self.bot_slot)
			self.head = trace_ent;

		// check whether we're looking at an entity separately to communicate
		// with the client more reasonably
		if (trace_ent.classname == "ai_zombie" || trace_ent.classname == "ai_zombie_head" 
		|| trace_ent.classname == "ai_zombie_rarm" ||trace_ent.classname == "ai_zombie_larm" 
		|| trace_ent.classname == "ai_dog")
			self.facingenemy = true;
		else
			self.facingenemy = false;

		self.player_trace_time = time + 0.05;
	}

	Gamemode_PlayerPostThink();
	if (self.bot_slot && self.watched_until <= time)
		return;
	if (WepDef_WeaponSecondaryModelIsAttachment(self.weapon))
		self.weapon2frame = self.weaponframe;
	Equipment_UpdateHUD();
	if (self.bot_slot)
		return;

	// check if we need to update zones
	Zoning_UpdateAllZones(false);

#ifdef QUAKEC_TEST

	if (time_before_gamestart != 0) {
		Test_RunAllTests();
	}

#endif // QUAKEC_TEST
};

void() ClientKill = {};

//called when a client connects to the server
void() ClientConnect =
{
	Bank_ResetClient();
	Locker_ResetClient();
	Inventory_ResetClient();
	if(cvar("developer") || player_count > 1) {
		bprint(PRINT_HIGH, self.netname); //print player name
		bprint(PRINT_HIGH, " connected.\n");
	}	
};

//
// Player_PickSpawnPoint()
// Picks a valid spawn point for the
// newly spawning player, as well as
// assigns any spawn-specific fields
// (e.g., starting weapon).
//
void() Player_PickSpawnPoint =
{
	entity spawn_point = world;
	float found_viable_spawn = false;

#ifndef FTE

	// Eliminate random spawn points during automated testing.
	if (!self.bot_slot && cvar("sys_testmode") != 0) {
		spawn_point = find(world, classname, SPAWN_1_CLASS);
		found_viable_spawn = true;
	}

#endif // FTE

	// A bot can join with every start occupied. Never spin the server
	// looking for an empty one. Try the four starts in cyclic order.
	float attempts = 0;
	float first = self.playernum - 1;
	while(!found_viable_spawn) {
		float index = self.bot_slot ? ((first + attempts++) & 3) * 0.25 : random();

		// assign one of the spawnpoints
		if (self.playernum < 5) {
			if (index < 0.25)
				spawn_point = find(world, classname, SPAWN_1_CLASS);
			else if (index < 0.50)
				spawn_point = find(world, classname, SPAWN_2_CLASS);
			else if (index < 0.75)
				spawn_point = find(world, classname, SPAWN_3_CLASS);
			else
				spawn_point = find(world, classname, SPAWN_4_CLASS);
		} else {
			if (index < 0.25)
				spawn_point = find(world, classname, SPAWN_5_CLASS);
			else if (index < 0.50)
				spawn_point = find(world, classname, SPAWN_6_CLASS);
			else if (index < 0.75)
				spawn_point = find(world, classname, SPAWN_7_CLASS);
			else
				spawn_point = find(world, classname, SPAWN_8_CLASS);
		}

		float found_player_here = false;

		entity ents_in_spawn_range = findradius(spawn_point.origin, 32);

		// check if there's a player in the way
		while(ents_in_spawn_range != world) {
			if (ents_in_spawn_range.classname == "player")
				found_player_here = true;

			ents_in_spawn_range = ents_in_spawn_range.chain;
		}

		// no player in the way, this spawn is good.
		if (!found_player_here || attempts >= 4)
			found_viable_spawn = true;
	}

	// Give them their name
	self.name = spawn_point.name;

	// Set their location
	self.origin = spawn_point.origin + '0 0 1';
	self.angles = spawn_point.angles;

	// Assign their starting weapon
	Weapon_AssignWeapon(0, spawn_point.weapon, spawn_point.currentmag, spawn_point.currentammo, 0);

	// Activate anything the Spawn was targeting
	entity tempe = self;
	self = spawn_point;
	SUB_UseTargets();
	self = tempe;
};

void() SpectatorSpawn;
void(optional float spawn_round) PlayerSpawn =
{	
	Player_ClearMapControls(self);
	entity spawnpoint = world;
	if (!self.bot_slot)
		local_client = self;

	self.spectator_target = world;
	self.is_spectator = false;
	self.classname = "player";
	self.solid = SOLID_BBOX;
	self.flags = self.bot_slot ? 0 : FL_CLIENT;
	self.last_looked_time = 0;

	self.onfire = false;
	self.fire_timeout = 0;

	// We can only collide with zombies (and not their limbs)

#ifdef FTE

	self.dimension_hit = HITBOX_DIM_ZOMBIES;

#endif // FTE

	setmodel(self, "models/player.mdl");
	self.movetype = MOVETYPE_WALK;

	switch(cvar("sv_difficulty")) {
		case 0: self.max_health = self.health = PLAYER_START_HEALTH_NORMAL; break;
		case 1: self.max_health = self.health = PLAYER_START_HEALTH_EASY; break;
		case 2: self.max_health = self.health = PLAYER_START_HEALTH_HARD; break;
		case 3: self.max_health = self.health = PLAYER_START_HEALTH_NIGHTMARE; break;
		default: break;
	}

	self.max_health *= game_modifiers.gameplay.player.start_health / 100;
	self.max_health = self.health = Gamemode_GetMaxHealthForPlayer(self.max_health, self.perks);
	
	// Pick an available slot from 1-8 inclusive.
	if (!self.playernum) {
		for (float i = 1; i <= 8; i++) {
			entity potential_player = findfloat(world, playernum, i);
			if (potential_player == world) {
				self.playernum = i;

#ifdef FTE
				clientcommand(self, sprintf("setinfo client_index %d\n", self.playernum));
#endif // FTE

				break;
			}
		}

		// All client slots are occupied.
		if (!self.playernum) {
			SpectatorSpawn();
			return;
		}
	}

	// Assign them a spawn location.
	Player_PickSpawnPoint();
	
	self.fixangle = true;

	// NZ:P Beta used Quake BSP 29, so set bounding box accordingly.
	if (map_compatibility_mode == MAP_COMPAT_BETA) {
		self.view_ofs = VIEW_OFS_QK;
		setsize(self, PLAYER_MINS_QUAKE, PLAYER_MAXS_QUAKE);
	} else {
		self.view_ofs = VIEW_OFS_HL;
		setsize(self, PLAYER_MINS_STANDING, PLAYER_MAXS_STANDING);
	}

	self.has_bowie_knife = false;
	self.stance = PLAYER_STANCE_STAND;
	self.new_ofs_z = self.view_ofs_z;
	self.oldz = self.origin_z;
	Equipment_Reset();

	if (spawn_round == 0)
		spawn_round = rounds;

	float starting_points = spawn_round >= 7 ? PLAYER_STARTPOINTS_LATE : PLAYER_STARTPOINTS_NORMAL;
	if (self.points < starting_points)
		Player_AddScore(self, starting_points - self.points, false);

	self.weaponmodel = GetWeaponModel(self.weapon, 0);// Give weapon model
	self.weapon2model = GetWeapon2Model(self.weapon, self.has_bowie_knife);

	self.stamina = 3;
	self.reviving = 0;
	self.perks = 0;

	// Make sure we send the gamemode to the Client
	// before drawing introduction text.
	nzp_setclientmode(cvar("sv_gamemode"));
	
#ifdef FTE

	self.viewzoom = 1;
	self.SendEntity = Player_SendEntity;
	self.weapon_animduration = getWeaponDelay(self.weapon, FIRE);

	WorldText(world.chaptertitle, world.location, world.date, world.person, self);

	ReportMapMode(map_compatibility_mode, self);
	
#else 

	self.Flash_Offset = GetWeaponFlash_Offset(self.weapon);
	self.Flash_Size = GetWeaponFlash_Size(self.weapon);
	self.ADS_Offset = GetWeaponADSOfs(self.weapon);

#endif // FTE

	self.Weapon_Name = GetWeaponName(self.weapon, self.weapons[0].weapon_tier);

	if (!rounds) {
		rounds = clamp(cvar("sv_startround") - 1, 0, 1000);
	}

	// Make sure players joining after game start are still allowed
	// to see their name.
	if (time >= 5 && self.name != "")
		nzp_setplayername(self, self.name);

	Gamemode_PlayerSpawn();
	if (self.bot_slot)
		Bot_OnSpawn();
	nzp_setroundcolor(game_modifiers.interface.rounds.color);
};

void() SpectatorSpawn =
{
	Player_ClearMapControls(self);
	entity spawnpoint = find(world, classname, "info_player_1_spawn");
	if (!self.bot_slot)
		local_client = self;

	self.is_spectator = true;
	self.spectator_target = world;
	self.spectator_buttons = 3;
	self.equipment_action.item_id = self.equipment_action.state = 0;
	self.classname = "spectator";
	self.solid = SOLID_NOT;
	self.flags = self.bot_slot ? 0 : FL_CLIENT;

	self.onfire = false;
	self.fire_timeout = 0;

	setmodel(self, "models/sprites/null.spr");
	self.movetype = MOVETYPE_NONE;
	self.velocity = '0 0 0';
	self.max_health = self.health = 100;
	
	self.fixangle = true;

	// NZ:P Beta used Quake BSP 29, so set bounding box accordingly.
	if (map_compatibility_mode == MAP_COMPAT_BETA) {
		self.view_ofs = VIEW_OFS_QK;
		setsize(self, PLAYER_MINS_QUAKE, PLAYER_MAXS_QUAKE);
	} else {
		self.view_ofs = VIEW_OFS_HL;
		setsize(self, PLAYER_MINS_STANDING, PLAYER_MAXS_STANDING);
	}
	
#ifdef FTE

	self.viewzoom = 1;
	self.SendEntity = Player_SendEntity;

#endif // FTE

	setorigin(self, spawnpoint.origin + '0 0 20');
	if (!self.bot_slot)
		Spectator_Think();
};

void() Player_JoinMatch =
{
	PlayerSpawn();

	// BO2 starts players with 500 points per selected round.
	// Apply this only on joining, leaving respawn points unchanged.
	float starting_points = PLAYER_STARTPOINTS_NORMAL * clamp(cvar("sv_startround"), 1, 50);
	if (self.points < starting_points)
		Player_AddScore(self, starting_points - self.points, false);
};

// Called when a client loads a map.
float spawns_initialized;
void() PutClientInServer =
{
	// cl_cinematic is archived by the client; do not carry map-owned HUD
	// state into a new map or a new connection.
	stuffcmd(self, "cl_cinematic 0\n");
	for (float i = 1; i < useprint_count; i++)
		useprint_send(self, i, useprint_strings[i], useprint_colors[i]);
	useprint_registration_locked = true;

	// Init Spawn Points
	if (!spawns_initialized) {
		Spawns_Init();
		spawns_initialized = true;
	}

	player_count++;
	UpdatePlayerCount(player_count);

	if(cvar("developer") || player_count > 1) {
		bprint(PRINT_HIGH, self.netname);
		bprint(PRINT_HIGH, " has joined the game.\n");
	}
	
	if (!in_endgame_sequence && (spawn_time > time || !rounds))
		Player_JoinMatch();
	else
		SpectatorSpawn();

#ifdef FTE
	// Force the client to always be networked to other clients, even when
	// outside of the same PVS.
	self.pvsflags |= PVSF_IGNOREPVS;
	FTE_IncrementRound(rounds);

#endif // FTE

	Perk_ResetPerkaColas();
};

void() RestartDedicatedServer =
{
	bprint(PRINT_HIGH, "[INFO]: Issuing server restart as player is connecting to an empty server.\n");
	localcmd("restart\n");
}

//
// Player_CleanupReviveOnDisconnect(client)
// Breaks any active revive relationship before the disconnecting client's
// player state is invalidated.
//
void(entity client) Player_CleanupReviveOnDisconnect =
{
	if (client.downed) {
		if (client.firer != world)
			LastStand_UnlinkRevivee(client);

		DisableReviveIcon(client.playernum);
	} else if (client.firer != world && client.firer.downed && client.firer.firer == client) {
		LastStand_UnlinkRevivee(client.firer);
	}
};

//called when client disconnects from the server
void() ClientDisconnect =
{
	BotChat_Left(self);
	bprint(PRINT_HIGH, self.netname);
	bprint(PRINT_HIGH, " has left the game.\n");
	player_count--;
	UpdatePlayerCount(player_count);
	DeathMachine_Stop();
	Wunderfizz_Disconnect(self);
	Inventory_ReleaseParts(self);
	Player_CleanupReviveOnDisconnect(self);
	Player_ClearMapControls(self);
	
	self.classname = "disconnected";
	self.solid = SOLID_NOT;
	self.nextthink = -1;
	self.playernum = 0;
	self.spectator_target = world;
	self.is_spectator = false;
	setmodel(self, "models/sprites/null.spr");

	Perk_ResetPerkaColas();

#ifdef FTE

	// Network everything
	self.SendFlags = 1;
	self.is_in_menu = 0;

#endif // FTE

	// We can encounter a player count of zero if we are in a dedicated
	// server. If this is the case we should restart the current level
	// to prevent issues with a player joining mid-match stuck in spectator
	// mode, or spawning in at a high round not able to progress.
	if (player_count == 0) {
		// We need to use a temp entity for this to add a delay, else this
		// will interfere with SP games.
		entity tempe = spawn();
		tempe.think = RestartDedicatedServer;
		tempe.nextthink = time + 0.25;
	}
};


void() SetNewParms =
{
};

void() SetChangeParms =
{
};

#ifdef FTE

void() SV_RunClientCommand =
{
	runstandardplayerphysics(self);
}

#endif // FTE
