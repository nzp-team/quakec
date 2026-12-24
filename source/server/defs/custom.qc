/*
	server/defs/custom.qc

	put custom server-only globals and fields here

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

#ifndef STANDARD
#pragma target fte_5768
#endif // STANDARD

#define true 				1
#define false 				0

#define FL_JUMPRELEASED  	4096

#define STR_NOTENOUGHPOINTS	"Not Enough Points\n"	// To help aid consistency with these..

#define SPAWN_1_CLASS       "info_player_1_spawn"
#define SPAWN_2_CLASS       "info_player_2_spawn"
#define SPAWN_3_CLASS       "info_player_3_spawn"
#define SPAWN_4_CLASS       "info_player_4_spawn"
#define SPAWN_5_CLASS       "info_player_5_spawn"
#define SPAWN_6_CLASS       "info_player_6_spawn"
#define SPAWN_7_CLASS       "info_player_7_spawn"
#define SPAWN_8_CLASS       "info_player_8_spawn"

float cheats_have_been_activated;
float current_month_of_year;

// Map entity spawn restrictions. Nonzero masks override legacy selectors.
.float gamemode_limiter;
.float month_limiter;
.float gamemode_mask;
.float month_mask;

#define COMMAND_SUCCESS 0
#define COMMAND_FAILURE 1

void(vector where, float type) Spawn_Powerup;

float pathfind_test_running;
void() Pathfind_TestFrame;
float(string params) Pathfind_TestBegin;

// cypress - NOTE
// on/off are inverted compared to goldsrc for
// compatibility with existing nzp content.
#define TRIGGERSTATE_ON			0
#define TRIGGERSTATE_OFF		1
#define TRIGGERSTATE_TOGGLE		2

.float 	triggerstate;

string 	string_null;
.string killtarget;
entity 	activator;
float 	framecount;

float music_override;

.float 	round_delay;
.float	round_delay_end;
.float	recoil_delay;
.float 	cur_spread;

#ifndef FTE

void(string com) SV_ParseClientCommand;
.float	gravity;
.float 	mapversion;
.float	ammo;
.float 	frags;

#endif // FTE

// achievement tracking
.float 	ach_tracker_npnp;
.float 	ach_tracker_abst;
.float 	ach_tracker_coll;
float 	ach_tracker_col2;
float 	ach_tracker_barr;
float 	ach_tracker_spin;

float global_trace_damage_multiplier;

.float has_ads_toggle;
.float ads_release;
.float toggle_ads;
.float aim_hold;
.float aim_button_down;
.float has_doubletap_damage_buff;

.vector oldvelocity;
.float lastsound_time;
string mappath;
#define MAX_CLIENT_SLOTS 16 // Vril MAX_SCOREBOARD, client edicts are numbered 1 through 16.
float player_count;
.string fog;		// used for hacking in changing fog from world.fog for legacy maps

entity local_client;
.float stance;
.float stancereset;
.float changestance;
.vector new_ofs;

// Point Cost Values
.float cost;
.float cost2;
.float pap_cost;

//stats
.float score;

#ifdef FTE

.float facingenemy;

#endif // FTE

//doors
.float state;
#define STATE_TOP		0
#define STATE_BOTTOM	1
#define STATE_UP		2
#define STATE_DOWN		3
.float /*worldtype,*/ delay, wait, lip, /*light_lev,*/ speed, style/*, skill*/;

.float requirespower;

//player funcs

#ifdef FTE

.float zoom;

#endif // FTE

.float damage_timer;								// Used for time-based damage infliction such as Traps.
.float speed_penalty;								// A multiplier for limiting player speed. Also 
													// prohibits sprinting.
.float speed_penalty_time;							// A timer for how long speed_penalty is applied for.

float sprint_max_time;
.float sprinting;
.float weaponskin;
.float stamina;
.float sprint_timer;
.float sprint_duration;
.float sprint_timer_stopped;
.float sprint_start_time;
.float sprint_stop_time;
.float sprint_rest_time;
.float tp_anim_time;
.float tp_anim_type;
void() W_SprintStop;
.float into_sprint;
.float dive;
.float dive_delay;
.vector movement;

#define PLAYER_CONTROL_FROZEN		1
#define PLAYER_CONTROL_LOCKLOOK		2
#define PLAYER_CONTROL_HIDEHUD		4

.float map_control_flags;
.float map_saved_movetype;				// Movetype + 1 while input is suppressed, otherwise 0.
.vector map_lockangles;

.float hunt_count; // How many Hellhounds are hunting a client

//Weaponsystem defines
void GetUp();
void WeaponCore_ClientLogic();
void (float shotcount, float sprd, float Damage, float side) FireTrace;
.float downed;
.float fire_delay;
.float fire_delay2;
.float reload_delay;
.float reload_delay2;
.float switch_delay;
.float health_delay;
.float health_was_very_low;
.float progress_bar;
.float progress_bar_time;
.float progress_bar_start;
.float progress_bar_percent;
.float weaponbk;
.float tierbk;
.float currentmag;
.float currentmag2;
.float currentmagbk;
.float currentmagbk2;
.float currentammobk;
.string weapon2model;
.float weapon2frame;
.float reloadinterupted;
.float hitcount;
.float viewmodel_effects;
.float viewmodel2_effects;
.float weapon_burst_count;
.float weapon_burst_override;
.float weapon_autoreload_pending;
.float weapon2_autoreload_pending;

#ifdef FTE

.float weapon2modelindex;

#endif // FTE

#define SEMIACTION_FIRE_RIGHT	1
#define SEMIACTION_FIRE_LEFT 	2
#define SEMIACTION_USE			4
#define SEMIACTION_GRENADE		8
#define SEMIACTION_MELEE		16
#define SEMIACTION_WAYPOINT		32
#define SEMIACTION_WEAPONSWAP	64
#define SEMIACTION_TACTICAL		128

// Semi-automatic actions (requires button release)
.float semi_actions;

.float auto_semiauto;
.float auto_semiauto_ready;
.float auto_semiauto_ready2;

#define MAX_PLAYER_WEAPONS 		3
#define MULEKICK_WEAPON_SLOT	3

var struct guninventory_struct
{
	float 	weapon_id;
	float 	weapon_magazine;
	float 	weapon_magazine_left;
	float 	weapon_reserve;
	float 	weapon_skin;
	float 	weapon_tier;
	float	launcher_loaded;
	float	launcher_reserve;
	float 	weapon_need_load;
	float 	is_mulekick_weapon;
};

.guninventory_struct weapons[MAX_PLAYER_WEAPONS];
.float weapon_count;

//Reviving
.float invoke_revive;
.float reviving;
.float revived;
.float beingrevived;
.float downedloop;

#define S_LEFT 0
#define S_RIGHT 1
#define S_BOTH 2

//Knife 
.float knife_delay;
.float has_bowie_knife;

#define MAX_PLAYER_EQUIPMENT 4
#define GRENADE_THROW_SPEED 1400
#define EQUIPMENT_SLOT_FRAG 0
#define EQUIPMENT_SLOT_BETTY 1
#define EQUIPMENT_SLOT_MONKEY 2
#define EQUIPMENT_SLOT_UNDERBARREL 3

#define EQUIPMENT_FRAG 1
#define EQUIPMENT_BETTY 2
#define EQUIPMENT_MONKEY 3
#define EQUIPMENT_STICKY 4
#define EQUIPMENT_UNDERBARREL 5
#define UNDERBARREL_MAX_RESERVE 8

#define EQUIPMENT_READY 1
#define EQUIPMENT_PRIMING 2
#define EQUIPMENT_HOLDING 3
#define EQUIPMENT_RELEASING 4
#define EQUIPMENT_DRAWING 5

#define EQUIPMENT_INPUT_GRENADE 1
#define EQUIPMENT_INPUT_TACTICAL 2

#define EQUIPMENT_ALLOWED 2
#define EQUIPMENT_SUPPORTED 16
#define EQUIPMENT_UNDERBARREL_HINT 32
#define EQUIPMENT_UNDERBARREL_ACTIVE 64
#define EQUIPMENT_SELECT_IMPULSE 40

var struct equipmentinventory_struct
{
	float item_id;
	float count;
};

var struct equipmentaction_struct
{
	float item_id;
	float state;
	float input;
};

.equipmentinventory_struct equipment[MAX_PLAYER_EQUIPMENT];
.equipmentaction_struct equipment_action;
.float equipment_selected;
.float equipment_hud[MAX_PLAYER_EQUIPMENT];

.float bk_nade;
.float grenade_delay;
.float throw_delay;
.float lure_range;
.float bolt_taunt_until;
.entity lure_next;
.float monkey_waiting;
.float monkey_check_zone;

void() Lure_UpdateTargets;
void() Monkey_Precache;
void(entity bomb) Monkey_Hurt;

float(float weapon_id) Equipment_WeaponSlot;
float(entity player, float weapon_id) Equipment_CanReceive;
float(float slot) Equipment_MaxAmmo;
void() Equipment_SendNames;
void() Equipment_Reset;
void(float delay) Equipment_Finish;
void(entity player, float new_round) Equipment_Refill;
void() Equipment_UpdateHUD;
float() Equipment_HoldFrame;
void() Equipment_Frame;
void() Betty_Clear;

//weapon frames
void Set_W_Frame (float startframe, float endframe, float duration, float funccalledin, float animtype, void(optional float t) endanimfunc, string set_model, float dontstartnew, float side, float lock_viewmodel);
.float weapon_animduration;
.float weapon2_animduration;
.float weapon_anim_type;
.float weapon2_anim_type;
.float anim_weapon_time;
.float anim_weapon2_time;
.float weaponframe_end;
.float weapon2frame_end;
.float weapon_tier;
.float callfuncat;
.float callfuncat2;
.float new_anim_stop;
.float new_anim2_stop;
.float anim_reversed;
.float anim2_reversed;
.void() animend;
.void(optional float t) animend2;

string(string path) Compat_ConvertOldAssetPath;

//Null functions
void() SUB_Null = {};
void() SUB_Null2 = {};

#define 	VEC_HULL_MIN  		'-16 -16 -36'
#define 	VEC_HULL_MAX  		'16 16 36'
#define 	VEC_HULL2_MIN   	'-32 -32 -24'
#define 	VEC_HULL2_MAX  		'32 32 64'

#define 	VIEW_OFS_HL 		'0 0 32'
#define 	VIEW_OFS_QK			'0 0 22'

.string name;
vector	trace_plane_normal;

.float dmg;
.float fire_timeout;
.float velocity_retention;

//
// AI definitions
// Used for global one-zombie-at-a-time type ai
//
void Do_Zombie_AI();
void Z_ElectroShock();

.float electro_targeted; 							// Marks Zombie as waiting to die via Electro-Shock
.float death_timer; 								// A timer that will kill a Zombie when it expires.
.float death_timer_activated; 						// To prevent Zombies just dying because of this..
.float is_attacking; 								// Returns true if Zombie is in the middle of an attack.
.vector swipe_times;
.vector swipe_extra_times;
.float swipe_end_time;
.void() swipe_resume;
.float swipe_resume_time;

#ifndef FTE

entity lastzombie;									// Used by non-FTE to update zombie AI one ent at a time.

#endif // FTE

.string aistatus;
float zombie_spawn_delay; // time before spawning, in seconds.
float zombie_spawn_timer; // the actual timer for spawn delay
//Other AI definitions
.vector box1, box2, box3;//used for windows and zombies
.vector idlebox;
.vector hop_spot;//used for windows (zombies hop to these)
.vector goalorigin;

.float teslacount; // TODO - Remove this

.float tesla_n_kills; // Player - Number of kills remaining for the current tesla shot
.float tesla_next_arc_time; // Zombie - Time at which zombie should try arcing
.float tesla_arc_num; // Zombie - current arc number
.entity tesla_arc_parent; // Zombie - Track the entity that we arced from
.entity tesla_arc_owner; // Zombie - Player ent that fired the tesla
void(vector pos) tesla_spark;


.float iszomb;
.float onfire;
.entity firer;
float crawler_num;
float zombie_spawn_points;
//==== Reference Vars ====
#define 	WWINDOW		1
#define 	WBOX1 		2
#define 	WBOX2 		4
#define 	WBOX3 		8
#define		WIDLEBOX 	16
//========================

// Definitions for the `.dimension_hit` and `.dimension_solid` fields
// Used to let limbs be non-solid to player bbox but still be hit by player tracelines
#define HITBOX_DIM_LIMBS 1
#define HITBOX_DIM_ZOMBIES 2

//we're using usedent for who is currently hopping the window
//Used for windows to keep track of what zombies are at windows
.entity box1owner, box2owner, box3owner;

.entity usedent;
//.float used;//used for the window boxes//not anymore
.float outside;//used for knowing if a zomibe has hopped window yet
.float chase_enemy_time;
.float chase_time;
.float enemy_timeout;
//.float pathing;
.float calc_time; 									// used as a delay thing (so zombie ai doesn't run
													// 100% of the time
.string zappername;									// An identifier similar to targetname used to link
													// Electric Trap components.
.string target2;
.string target3;
.string target4;
.string target5;
.string target6;
.string target7;
.string target8;
.string wayTarget;
.entity active_door;								// Set in waypoint mode
.string targetname;									// the name of an entitys
.string useprint_string_1;
.string useprint_string_2;
.string useprint_string_3;
.string useprint_string_4;
.vector useprint_color_1;
.vector useprint_color_2;
.vector useprint_color_3;
.vector useprint_color_4;
.float useprint_index_1;
.float useprint_index_2;
.float useprint_index_3;
.float useprint_index_4;
entity lastspawn;									// last spawn point used by spawning code
.entity goaldummy; 									// Used to store the origin of the zombies target
.float goalway; 									// Used to store the origin of the zombies target
.float walktype;									// decides animations and moving speeds for zombies
.float spawn_id;									// assigned to spawn point ents, for grabbing one at random.
.void() th_walk;
//.void() th_run;
.void() th_die;
.void() th_melee;
.void() th_idle;
.void() th_windowhop;
.void() th_diewunder;

.void() th_fall;
.void() th_falling;
.void() th_land;

.void() th_jump;
.void() th_grabledge;
.float tries;
.float hop_step;//KEEPS TRACK OF WHERE WE ARE ON THE HOPPING PART

float INACTIVE = 1;

float tracemove(vector start, vector min, vector max, vector end, float nomonsters, entity forent);

.float way_path[40];
.float way_cur;

//
// Zombie Sound System
//

#define ZOMBIE_SOUND_TYPE_MELEE		0
#define ZOMBIE_SOUND_TYPE_WALK		1
#define ZOMBIE_SOUND_TYPE_CRAWL		2
#define ZOMBIE_SOUND_TYPE_SPRINT	3
#define ZOMBIE_SOUND_TYPE_DEATH		4

.float sound_time;
.float s_time;

.float fall;
//.vector lastOrg;//Zombie's last origin, for checking stuckness
//.float OrgStuckCount;
.float crawling;

#define HIT_REGION_HEAD 		1
#define HIT_REGION_ARM 			2
#define HIT_REGION_TORSO_LOWER 	3
#define HIT_REGION_TORSO_UPPER	4

.float washit;
.float hit_region;
.float hitamount;

.float laststep;
void(entity who) makeCrawler;
.float state;//used to delay making a crawler, ex) when zombie is rising from ground or climbing over barrier, turn zombie into a crawler afterwards

void() spawnAllZombEnts;
void() set_z_health;
float() spawn_a_zombieA;
float map_has_hellhounds;
float dogRound;
float dogWave;
float dog_round_count;
float z_health;
.float bleedingtime;
.float time_to_die;

.float distance_cleanup_time;
.float distance_respawn_health;
.float distance_respawn_round;
.float respawn_timer;
.float respawn_iterator;

float crandom();


// Door
.void() think1;
.vector finaldest;
.vector pos1, pos2/*, mangle*/;
.vector finalangle;
.float distance;
.float sequence;
.entity active_door;
.string door_model_target;
.string door_model_name;

//Perk and Power system

#define PERK_QUICKREVIVE_DEFAULT_MODEL	"models/machines/quake_scale/quick_revive.mdl"
#define PERK_JUGGERNOG_DEFAULT_MODEL	"models/machines/quake_scale/juggernog.mdl"
#define PERK_SPEEDCOLA_DEFAULT_MODEL	"models/machines/quake_scale/speed_cola.mdl"
#define PERK_DOUBLETAP_DEFAULT_MODEL	"models/machines/quake_scale/double_tap.mdl"
#define PERK_PHDFLOPPER_DEFAULT_MODEL	"models/machines/quake_scale/flopper.mdl"
#define PERK_STAMINUP_DEFAULT_MODEL		"models/machines/quake_scale/staminup.mdl"
#define PERK_DEADSHOT_DEFAULT_MODEL		"models/machines/quake_scale/deadshot.mdl"
#define PERK_MULEKICK_DEFAULT_MODEL		"models/machines/quake_scale/mulekick.mdl"
#define PERK_CHERRY_DEFAULT_MODEL 		"models/machines/hl_scale/cherry.mdl"

float isPowerOn;
float num_power_switches;
float activated_power_switches;
.float isBuying; // naievil -- used for checking if a perk is being consumed, limits glitching
.float perks;
.float player_mode;
.float perk_mask;
.float perk_delay;

.float perk_purchase_count;
.float perk_purchase_limit_solo;
.float perk_purchase_limit_coop;
.float perk_requires_power_solo;
.float perk_requires_power_coop;

void(entity player) Wunderfizz_Disconnect;

// Mystery Box
#define MAX_MB1_WEAPONS		28
#define MAX_BOX_WEAPONS		(MAX_MB1_WEAPONS + 4)

.float 	boxstatus;
.entity boxweapon;
.float 	spins;
.float 	papState;

var struct mbox_struct
{
	float weapon_id; 			// ID for the relevant weapon.
	float allowed;				// 1 for allowed, 0 for denied.
	float rarity;				// 0-100 (float) percent change for obtaining. -1 for normal.
	float already_obtained;		// true if only one allowed and a client already holds it.
} mystery_box_weapons[MAX_BOX_WEAPONS] = {};

float 	mystery_box_count;
float 	mystery_box_leave_count;
float 	mystery_box_cost;
string 	mystery_box_model;
string 	mystery_box_glow_model;
string 	mystery_box_open_sound;
string 	mystery_box_close_sound;
entity 	mystery_boxes[16];
vector 	mystery_box_start_origin;

// Zoning
#define MAX_ZONES					32
#define MAX_ZONE_BRUSHES			8
#define MAX_ADJ_ZONE				8
#define MAX_ZONE_WAY_TARGETS		6

var struct zone_struct
{
	string 	name;
	float 	id;
	string 	targets;
	string 	fog_value;
	float 	num_adj_zones;
	float 	adj_zone_id [MAX_ADJ_ZONE];
	float 	num_brushes;
	vector	brush_mins [MAX_ZONE_BRUSHES];
	vector	brush_maxs [MAX_ZONE_BRUSHES];
	float	num_way_targets;
	string	way_target [MAX_ZONE_WAY_TARGETS];
} stored_zones[MAX_ZONES] = {};

float has_zone_file;

#ifdef FTE

.float powerup_icons;
.string	Weapon_Name;
.string	useprint_touch;

#endif // FTE

.string powerup_vo;
float instakill_finished;
float bonfire_sale_finished;
float x2_finished;

.float death_machine_finished;
.float death_machine_spin;
.float viewmodel2_spin;
.string death_machine_sound;
.float death_machine_sound_end;
void() DeathMachine_Stop;

float total_windows_down;
float total_powerup_points;
float powerup_score_threshold;
float powerup_activate;
float carp_powerup_active;
float nuke_powerup_active;
float nuke_powerups_activated;
float nuke_powerup_spawndelay;

//rounds
float roundinit;
float roundtype;
float Current_Zombies;
float Total_Zombies;
float Remaining_Zombies;
float Delay_Time;
float spawn_time;
float round_changetime;
float blink_return;
float delay_at_round;
float spawn_delay;
float totalpowerups;

float barricade_reward_maximum;
.float barricade_reward;

float rounds;
float rounds_change;

//Waypoints
void () Waypoint_Logic;
entity current_way;
float waypoint_mode;
entity active_way;

#define MAX_WAY_TARGETS		10
.string waynum;
.string targets[MAX_WAY_TARGETS];


//pathfinds
#define MAX_WAYPOINTS 512 //max waypoints
void LoadWaypointData();
typedef struct
{
	vector org;
	float id;
	float g, f;
	float next, prev;
	float step;
	float target_id [MAX_WAY_TARGETS]; // Targets array number
	string targetdoor; //special tag is required for the closed waypoints
	float dist [MAX_WAY_TARGETS]; // Distance to the next waypoints
	float set;
} waypoint_ai;

#define SET_NONE	0
#define SET_OPEN	1
#define SET_CLOSED	2

#ifdef FTE

waypoint_ai waypoints[MAX_WAYPOINTS];

#endif // FTE

#define UT_HUD 				1
#define UT_ROUNDS_CHANGE 	2
#define UT_HM				3
#define UT_ZOOM2			4
#define UT_CROSSHAIR		5

//Misc patch definitions
.string teddyremovetarget;
.float entity_removed;

.float oldz;		// used for fall damage that does not truly work correctly

.float sprint_delay;

//soft restart stuff for doors
.string oldmodel;
.vector oldorigin;
.float oldstate;
.float state;
.float isopen;
.entity trigger_field;

//world
.string chaptertitle;
.string location;
.string date;
.string person;
.string song;

.float activated;

//teleporter
.entity tele_target;
.float mode;
.float cooldown;
.float isLinked;
.float waitLink;
.float tpTimer;
.float isTimed;
.entity host;
.entity entities[4];

// GIBBING
.entity larm;
.entity rarm;
.entity head;
.vector	bbmins, bbmaxs;	
.float currentHitBoxSetup;

.float sprintflag;

// hl stuff
.float rendermode;
.float renderamt;
.vector rendercolor;


// MARK: AI Horde Control
.vector path_progress_origin;
.float path_progress_time;
.float path_retry_time;
.float path_direct_retry_time;
.vector path_goal_origin;
.float path_status;

.entity crowd_neighbors[4];
.float crowd_update_time;
.entity crowd_blocker;
.float crowd_avoid_side;

.vector crowd_wish_factors;
.vector crowd_wish_heading;
.vector crowd_wish_origin;
.float crowd_wish_time;
.entity crowd_wish_enemy;
.float path_update_pending;

.vector path_lookahead_point;
.vector path_lookahead_anchor;
.float path_lookahead_time;
.vector path_move_direction;
.float path_move_time;

.vector crowd_progress_origin;
.float crowd_progress_time;

.vector path_lookahead_origin;

.entity path_goal_enemy;
.float path_target_update_time;

.vector path_move_origin;

.float path_wait_ground;

.float dog_run_check_time;

// MARK: Equipment

.entity tossback_grenade;
.entity grenade_pickup_trigger;

.float equipment_state;
.float grenade_returning;
.float equipment_attack_latched;

// Map inventory and crafting
void() Inventory_Load;
void() Inventory_ResetClient;
void() Inventory_SendUpdates;
void(entity player) Inventory_ReleaseParts;
float() Craft_UpdateHold;
void() Craft_Stop;

// Persistent player storage
void() Bank_ResetClient;
void() Bank_ReceiveBalance;
float() Bank_SetBalance;

void() Locker_ResetClient;
void() Locker_ReceiveWeapon;
