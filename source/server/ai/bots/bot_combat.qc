/*
	server/ai/bots/bot_combat.qc

	Threat assessment, aiming and weapon selection.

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
// Bot_Scan()
// Share one scan across the squad. Pooled enemies may die between scans.
//
void() Bot_Scan =
{
	bot_scan_time = time + BOT_INTERVAL;
	bot_hostile_count = 0;
	entity actor = world;
	while (bot_hostile_count < BOT_HOSTILES && (actor = findfloat(actor, iszomb, 1))) {
		if (Bot_Hostile(actor))
			bot_hostiles[bot_hostile_count++] = actor;
	}
};

//
// Bot_ThreatSpeed(actor)
// Estimate closing speed while an attack animation stops movement.
//
float(entity actor) Bot_ThreatSpeed =
{
	float speed = 48;
	if (actor.classname == "ai_dog")
		speed = 240;
	else if (actor.crawling)
		speed = 32;
	else if (actor.walktype >= 5)
		speed = 150;
	else if (actor.walktype == 4 || actor.walktype == 1)
		speed = 90;

	vector motion = actor.velocity;
	motion_z = 0;
	if (motion * motion > speed * speed)
		speed = vlen(motion);
	return speed;
};

float(entity actor) Bot_AttackReach =
{
	return actor.classname == "ai_dog" ? 160 : 80;
};

float(entity actor, float distance) Bot_ContactTime =
{
	float reach = Bot_AttackReach(actor);
	return (distance - reach) / Bot_ThreatSpeed(actor);
};

float(entity actor) Bot_HasHead =
{
	return actor.head && actor.head.solid != SOLID_NOT && actor.currentHitBoxSetup;
};

vector(entity actor, float headshot) Bot_AimPoint =
{
	if (headshot && Bot_HasHead(actor))
		return Bot_Center(actor.head);
	if (actor.classname == "ai_dog" || actor.crawling)
		return Bot_Center(actor);
	return actor.origin + '0 0 16';
};

float(entity actor, float headshot, float close_defense) Bot_ClearShot =
{
	traceline(self.origin + self.view_ofs, Bot_AimPoint(actor, headshot), MOVE_HITMODEL, self);
	float hits_target = trace_ent == actor || trace_ent.owner == actor;
	if (trace_startsolid)
		return close_defense && hits_target && !trace_allsolid && trace_fraction < 1;
	return hits_target || trace_fraction == 1;
};

//
// Bot_WantsHead(bot, headshots_only, head_available, spread_width, previous)
// Delay another head trace when the previous shot was blocked.
//
float(bot_state *bot, float headshots_only, float head_available, float spread_width, float previous) Bot_WantsHead =
{
	if (headshots_only)
		return true;
	if (!head_available || (previous && bot->retry_head > time))
		return false;
	return spread_width <= (bot->skill == BOT_PRO ? 18 : 11);
};

entity(entity attacker, float skill) Bot_OutdoorPost =
{
	if (!attacker || attacker.outside != true)
		return world;
	entity post = attacker.goalentity;
	float links = skill == BOT_PRO ? 3 : 1;
	for (float i = 0; i < links && post.classname == "path_corner"; i++) {
		if (!post.target || (post.spawnflags & 1))
			return world;
		post = find(world, targetname, post.target);
	}
	return post.classname == "window" ? post : world;
};

//
// Bot_Observe(bot)
// Trace at most three targets. Count threats behind the player for revives.
//
void(bot_state *bot) Bot_Observe =
{
	bot->crowded = false;
	bot->inside_danger = false;
	bot->nearest = 4096;
	bot->kite_threat_count = 0;
	float kite_ranges[4];
	bot->contact = bot->rescue_contact = 99;
	bot->pressure = '0 0 0';
	float shotgun = bot->skill && !W_SpreadAffectedByADS(self.weapon);
	float avoid_masked = bot->skill && rounds >= 5 && !self.downed && bot->retry_targets > time;
	entity targets[3];
	float ranks[3];
	for (float i = 0; i < 3; i++) {
		targets[i] = world;
		ranks[i] = 2048;
	}

	entity partner = bot->rescue ? bot->rescue.owner : bot->cover;
	vector player_center = Bot_Center(self);
	float predict_motion = bot->skill == BOT_PRO && rounds > 1;
	float checking_patient = partner && partner.downed;
	float yield_posts = rounds <= 3 && !partner && bot->skill && human_count;
	float window_margin = ZOMBIE_WINDOW_SWIPE_RADIUS + 16;
	float nearest_swipe = window_margin * window_margin;
	for (float i = 0; i < bot_hostile_count; i++) {
		entity actor = bot_hostiles[i];
		if (!Bot_Hostile(actor))
			continue;
		vector delta = self.origin - actor.origin;
		float distance = vlen(delta);
		// Board health predicts entry into the room. It doesn't protect
		// a player who is already within the through-window swipe.
		if (bot->skill && actor.outside == true && actor.is_attacking &&
			actor.goalentity.classname == "window" && actor.swipe_end_time > time) {
			vector gap = player_center - actor.origin;
			float swipe_distance = gap * gap;
			if (swipe_distance < nearest_swipe) {
				nearest_swipe = swipe_distance;
				bot->window_threat = actor;
				bot->window_safe_after = qc_max(bot->window_safe_after, actor.swipe_end_time + 0.15);
			}
		}
		float range = distance;
		if (checking_patient) {
			float near_partner = vlen(actor.origin - partner.origin);
			if (near_partner < range)
				range = near_partner;
		}

		float speed = 0;
		if (range < 1400) {
			speed = Bot_ThreatSpeed(actor);
			float reach = Bot_AttackReach(actor);
			float eta = (distance - reach) / speed;
			if (actor.outside != true && (distance < 240 || eta < 2))
				bot->inside_danger = true;
			if (eta < bot->contact)
				bot->contact = eta;
			if (range < distance)
				eta = (range - reach) / speed;
			// The first board can break on the current swing. Count
			// only the subsequent swings before the zombie can climb.
			if (actor.outside == true && actor.goalentity.classname == "window" && actor.goalentity.health > 1) {
				float breach = (actor.goalentity.health - 1) * (rounds <= 5 ? 1.5 : 0.75);
				eta = qc_max(eta, breach);
			}
			// A landed Monkey Bomb buys time until its fuse expires.
			if (bot->skill && partner && actor.enemy.lure_range && actor.enemy.grenade_delay > time &&
				!actor.is_attacking && range > 90)
				eta = qc_max(eta, actor.enemy.grenade_delay - time);
			if (eta < bot->rescue_contact)
				bot->rescue_contact = eta;
		}

		if (distance < 400 && fabs(delta_z) < 80 &&
			(actor.outside != true || (distance < 96 &&
			(actor.goalentity.classname != "window" || actor.goalentity.health <= 1)))) {
			if (predict_motion && !actor.outside) {
				for (float k = 0; k < 4; k++) {
					if (k < bot->kite_threat_count && distance >= kite_ranges[k])
						continue;
					for (float l = clamp(bot->kite_threat_count - 1, -1, 2); l >= k; l--) {
						bot->kite_threats[l + 1] = bot->kite_threats[l];
						bot->kite_threat_velocity[l + 1] = bot->kite_threat_velocity[l];
						kite_ranges[l + 1] = kite_ranges[l];
					}
					bot->kite_threats[k] = actor.origin;
					vector threat_motion = actor.velocity;
					threat_motion_z = 0;
					if (threat_motion * threat_motion < 400 && time < actor.path_move_time + 0.25)
						threat_motion = actor.path_move_direction * speed;
					bot->kite_threat_velocity[k] = threat_motion;
					kite_ranges[k] = distance;
					if (bot->kite_threat_count < 4)
						bot->kite_threat_count++;
					break;
				}
			}
			if (distance < bot->nearest)
				bot->nearest = distance;
			delta_z = 0;
			bot->pressure += normalize(delta) * (400 - distance);
		}

		if (yield_posts && actor.outside == true) {
			entity post = Bot_OutdoorPost(actor, bot->skill);
			if (post.health > 1 && Bot_YieldWindow(bot, post))
				continue;
		}
		float rank = distance;
		if (actor.outside)
			rank += 120;
		if (shotgun && !actor.outside && distance < 240)
			rank *= 0.72;
		if (rounds == 1 && bot->skill && bot->anchor && actor.goalentity == bot->anchor)
			rank *= 0.55;
		if (actor == bot->target)
			rank *= 0.78;
		if (actor.classname == "ai_dog")
			rank *= 0.65;
		if (partner && range < 320 && distance > 160)
			rank *= 0.55;
		if (actor.enemy == self)
			rank *= 0.85;
		if (avoid_masked && (actor == bot->masked_targets[0] || actor == bot->masked_targets[1] || actor == bot->masked_targets[2]))
			rank += 170;
		if (rank >= ranks[2])
			continue;
		for (float j = 0; j < 3; j++) {
			if (rank >= ranks[j])
				continue;
			for (float k = 2; k > j; k--) {
				targets[k] = targets[k - 1];
				ranks[k] = ranks[k - 1];
			}
			ranks[j] = rank;
			targets[j] = actor;
			break;
		}
	}

	// Vril WALK slides against the map only. Separate overlapping
	// teammates before they block each other's view and weapon traces.
	for (float i = 0; i < bot_count + human_count; i++) {
		entity ally = i < bot_count ? bots[i].actor : human_players[i - bot_count];
		if (ally == self || !Bot_Alive(ally))
			continue;
		vector offset = self.origin - ally.origin;
		float gap = vlen(offset);
		if (gap < 44) {
			if (gap < 1)
				offset = [bot->side, 1, 0];
			// Separate without letting one nearby teammate outweigh
			// a zombie already in striking range.
			bot->pressure += normalize(offset) * (58 - gap) * 3;
			bot->crowded = true;
		}
	}

	entity previous = bot->target;
	bot->target = world;
	float traces = 3;
	float inspected = 0;
	float trace_weapon = Weapon_FiresTraceshot(self.weapon);
	float close_defense = bot->skill == BOT_PRO && rounds >= 5 && bot->nearest < 85 && trace_weapon;
	float headshots_only = cvar("sv_headshotonly");
	float adaptive_aim = bot->skill && rounds >= 5 && !shotgun && trace_weapon;
	float spread_per_unit = 0;
	if (adaptive_aim && !headshots_only) {
		float spread = WeaponCore_AdjustTraceSpread(self.weapon, WepDef_WeaponSpread(self.weapon, self.stance), self.zoom);
		spread_per_unit = spread * WEAPON_TRACE_SPREAD_SCALE / WEAPON_TRACE_LENGTH;
	}
	for (float i = 0; i < 3; i++) {
		entity candidate = targets[i];
		if (!candidate || !traces)
			break;
		inspected = i + 1;
		float headshot = bot->headshot;
		if (adaptive_aim) {
			float spread_width = vlen(candidate.origin - self.origin) * spread_per_unit;
			headshot = Bot_WantsHead(bot, headshots_only, Bot_HasHead(candidate), spread_width, candidate == previous);
		} else if (candidate != previous)
			headshot = headshots_only || random() < 0.1 + bot->skill * 0.38;
		if (shotgun && !headshots_only)
			headshot = false;
		float retry_head = candidate == previous ? bot->retry_head : 0;
		traces--;
		if (!Bot_ClearShot(candidate, headshot, close_defense)) {
			// A rail or lintel can hide the head while the body is open.
			if (!headshot || headshots_only || !traces || (!adaptive_aim && (bot->skill != BOT_PRO || bot->nearest > 180)))
				continue;
			traces--;
			if (!Bot_ClearShot(candidate, false, close_defense))
				continue;
			headshot = false;
			retry_head = time + (bot->skill == BOT_PRO ? 0.25 : 0.6);
		}
		if (previous != candidate)
			bot->fire_after = time + 0.24 - 0.1 * bot->skill;
		bot->headshot = headshot;
		bot->retry_head = retry_head;
		bot->target = candidate;
		bot->last_seen = candidate.origin;
		bot->remember_until = time + 0.8 + bot->skill;
		bot->search_after = time + 5 + bot->caution * 2;
		break;
	}
	// In a packed lane, the same blocked enemies can fill all three slots
	// on successive scans. Try the next prospects while the bot moves.
	if (!bot->target && inspected && bot->skill && rounds >= 5 && !self.downed && bot->nearest < 220 && !avoid_masked) {
		for (float i = 0; i < 3; i++)
			bot->masked_targets[i] = i < inspected ? targets[i] : world;
		bot->retry_targets = time + (bot->skill == BOT_PRO ? 0.27 : 0.4);
	}
};

float(float delta) Bot_WrapAngle =
{
	return delta - 360 * floor((delta + 180) / 360);
};

float(vector point, float turn) Bot_Face =
{
	vector look = vectoangles(point - (self.origin + self.view_ofs));
	float yaw = Bot_WrapAngle(look_y - self.v_angle_y);
	self.v_angle_y = Bot_WrapAngle(self.v_angle_y + clamp(yaw, -turn, turn));
	self.v_angle_x = -Bot_WrapAngle(look_x);
	// Vril truncates vectoangles to whole degrees. Refine the small
	// residual in view space, otherwise a clear headshot can miss by
	// an entire head width at the far side of a room.
	if (fabs(yaw) <= turn) {
		makevectors(self.v_angle);
		vector direction = normalize(point - self.origin - self.view_ofs);
		self.v_angle_y -= (direction * v_right) * 57.29578;
		self.v_angle_x -= (direction * v_up) * 57.29578;
	}
	self.angles_y = self.v_angle_y;
	self.angles_x = -self.v_angle_x / 3;
	return fabs(yaw) <= turn + 1;
};

float() Bot_Ammo =
{
	return self.weapons[0].weapon_magazine + self.weapons[0].weapon_magazine_left + self.weapons[0].weapon_reserve;
};

float(bot_state *bot) Bot_RoundOneMelee =
{
	return rounds == 1 && bot->skill && !self.downed &&
		game_modifiers.gameplay.player.can_use_melee && !cvar("sv_headshotonly");
};

//
// Bot_WeaponRange(skill, gun, spread, zoom)
// Limit spread at the target. Shotguns need several pellets to connect.
//
float(float skill, float gun, float spread, float zoom) Bot_WeaponRange =
{
	float limit = 900 + skill * 280;
	if (!skill)
		return limit;
	if (GetFiretype(gun) == FIRETYPE_FLAME)
		return 300;
	if (!Weapon_FiresTraceshot(gun) && !WepDef_IsTemporary(gun))
		return limit;
	spread = WeaponCore_AdjustTraceSpread(gun, spread, zoom);
	// A rifle can justify some imperfect shots while the bot retreats.
	// A shell needs multiple pellets on target to justify the same risk.
	float width = W_SpreadAffectedByADS(gun) ? 76 - skill * 4 : 32 - skill * 4;
	return clamp(width * WEAPON_TRACE_LENGTH / qc_max(1, spread * WEAPON_TRACE_SPREAD_SCALE), 120, limit);
};

float(float gun) Bot_UsesADSForRange =
{
	return Weapon_FiresTraceshot(gun) && W_SpreadAffectedByADS(gun) &&
		!WepDef_DoesNotADS(gun) && !IsDualWeapon(gun);
};

//
// Bot_SwitchBackup(bot)
// Compare loaded weapons between attacks and during reloads.
//
float(bot_state *bot) Bot_SwitchBackup =
{
	float backup = self.weapons[1].weapon_id;
	if (bot->skill != BOT_PRO || self.downed || WepDef_IsTemporary(self.weapon) || !backup || backup == SPAWN_START_WEAPON ||
		self.switch_delay > time || self.new_anim_stop || self.weapon_anim_type == RELOAD ||
		Bot_HasUpgrade(bot->objective) || bot->objective.touch == MBOX_Touch)
		return false;
	float held_rounds = self.weapons[0].weapon_magazine + self.weapons[0].weapon_magazine_left;
	float backup_rounds = self.weapons[1].weapon_magazine + self.weapons[1].weapon_magazine_left;
	if (bot->contact < 2) {
		if (!held_rounds)
			return backup_rounds > 0;
		if (rounds >= 5 && held_rounds <= 2 && backup_rounds >= 5)
			return getWeaponDelay(self.weapon, PUTOUT) + getWeaponDelay(backup, TAKEOUT) < WeaponCore_ReloadTime(self.weapon, self.weapons[0].weapon_magazine);
		return false;
	}
	if (bot->contact < 3 || time < bot->next_loadout)
		return false;
	bot->next_loadout = time + 1;
	if (!bot->target && bot->contact > WeaponCore_ReloadTime(backup, 0) + 2 &&
		held_rounds > 2 && !backup_rounds && self.weapons[1].weapon_reserve)
		return true;
	return backup_rounds > 0 && Bot_BoxRating(backup, self.weapons[1].weapon_tier) >
		Bot_BoxRating(self.weapon, self.weapons[0].weapon_tier) + 250;
};

//
// Bot_Fight(bot)
// Set weapon inputs for the current target.
//
void(bot_state *bot) Bot_Fight =
{
	if (Bot_RoundOneMelee(bot))
		return;
	if (self.isBuying || (self.firer && !self.downed))
		return;

	// Let the machine finish its handoff without starting a reload
	// or swapping out the temporary weapon.
	if (!self.weapon || (!bot->target && Bot_HasUpgrade(bot->objective)))
		return;

	// Do not interrupt the clip change with fire or a weapon swap.
	if (WeaponCore_ChangingClip())
		return;

	float temporary = WepDef_IsTemporary(self.weapon);
	float empty = !temporary && !Bot_Ammo();
	float moving = bot->move != '0 0 0';
	float distance = 0;
	vector point = '0 0 0';
	float harvest = false;
	if (bot->target) {
		// Spend lower damage rounds for hit points only while a
		// healthy barricade separates the target from the squad.
		if (bot->skill == BOT_PRO && rounds >= 4 && self.points < 2500 &&
			game_modifiers.gameplay.ai.score_system == SCORE_SYSTEM_DEFAULT && !cvar("sv_headshotonly") &&
			!bot->inside_danger && bot->target.outside == true && bot->target.goalentity.classname == "window" &&
			bot->target.goalentity.health >= 4 && vlen(bot->target.origin - self.origin) < 185 &&
			!self.downed && !self.sprinting && !Bot_HasUpgrade(bot->objective) && bot->objective.touch != MBOX_Touch) {
			float spare = self.weapons[1].weapon_id;
			float held_damage = getWeaponDamage(self.weapon, self.weapons[0].weapon_tier);
			float spare_damage = getWeaponDamage(spare, self.weapons[1].weapon_tier);
			if (spare && getWeaponMag(spare) >= 16 && GetFiretype(spare) == FIRETYPE_FULLAUTO &&
				Weapon_FiresTraceshot(spare) &&
				GetWeaponShotcount(spare) == 1 && spare_damage < held_damage * 0.7 &&
				self.weapons[1].weapon_magazine >= 12 && Bot_Ammo() >= getWeaponMag(self.weapon) &&
				time >= self.switch_delay && !self.new_anim_stop && !self.new_anim2_stop) {
				self.button4 = !(self.semi_actions & SEMIACTION_WEAPONSWAP);
				return;
			}
			harvest = spare && getWeaponMag(self.weapon) >= 16 && GetFiretype(self.weapon) == FIRETYPE_FULLAUTO &&
				GetWeaponShotcount(self.weapon) == 1 &&
				held_damage < spare_damage * 0.7 && Bot_Ammo() >= 12;
			if (harvest)
				bot->headshot = false;
		}
		point = Bot_AimPoint(bot->target, bot->headshot);
		distance = vlen(point - self.origin - self.view_ofs);
	}
	float fire_range = 900 + bot->skill * 280;
	float aim_range = fire_range;
	float backup_in_range = true;
	float swap_for_range = false;
	if (bot->skill && bot->target) {
		float spread = WepDef_WeaponSpread(self.weapon, self.stance);
		if (moving)
			spread = qc_max(spread, WepDef_WeaponMaxSpread(self.weapon, self.stance) + CrossHairWeapon(self.weapon, self.stance) * 0.5);
		fire_range = Bot_WeaponRange(bot->skill, self.weapon, spread, moving ? 0 : self.zoom);
		aim_range = fire_range;
		if (!moving && Bot_UsesADSForRange(self.weapon))
			aim_range = Bot_WeaponRange(bot->skill, self.weapon, spread, 1);
		float backup = self.weapons[1].weapon_id;
		if (backup) {
			float backup_spread = WepDef_WeaponMaxSpread(backup, self.stance) + CrossHairWeapon(backup, self.stance) * 0.5;
			float backup_zoom = !moving && Bot_UsesADSForRange(backup) ? 1 : 0;
			float backup_range = Bot_WeaponRange(bot->skill, backup, backup_spread, backup_zoom);
			backup_in_range = distance <= backup_range;
			swap_for_range = distance > aim_range + 32 && backup_in_range &&
				(self.weapons[1].weapon_magazine || self.weapons[1].weapon_magazine_left) &&
				time >= self.switch_delay && !Bot_HasUpgrade(bot->objective);
		}
	}
	float safe_reload = bot->skill == BOT_PRO && !self.weapons[0].weapon_magazine && !self.weapons[0].weapon_magazine_left &&
		self.weapons[0].weapon_reserve && bot->contact > WeaponCore_ReloadTime(self.weapon, self.weapons[0].weapon_magazine) + 1;
	float keep_starter = !bot->inside_danger && Bot_KeepStarter(bot);
	float swap = empty || (!keep_starter && !harvest && !safe_reload && backup_in_range &&
		(self.weapon == SPAWN_START_WEAPON || swap_for_range || Bot_SwitchBackup(bot)));
	if (swap && !self.downed && self.weapons[1].weapon_id &&
		(self.weapons[1].weapon_magazine || self.weapons[1].weapon_magazine_left || self.weapons[1].weapon_reserve)) {
		self.button4 = !(self.semi_actions & SEMIACTION_WEAPONSWAP);
		return;
	}

	// A wall refill puts rounds in reserve, even with an empty gun.
	if (!temporary && !self.weapons[0].weapon_magazine && self.weapons[0].weapon_reserve) {
		self.button5 = true;
		return;
	}

	// Use the gap created by a retreat before the magazine runs dry.
	if (bot->skill == BOT_PRO && !temporary && !self.downed &&
		bot->kite_until > time && self.weapons[0].weapon_reserve &&
		self.weapons[0].weapon_magazine <= getWeaponMag(self.weapon) * 0.3 &&
		bot->contact > WeaponCore_ReloadTime(self.weapon, self.weapons[0].weapon_magazine) + 0.7) {
		self.button5 = true;
		return;
	}

	if (!bot->target) {
		if (bot->move != '0 0 0')
			Bot_Face(self.origin + self.view_ofs + bot->move * 128, 32);
		// A corner can hide a runner for less than a full reload.
		if (!temporary && self.weapons[0].weapon_reserve &&
			self.weapons[0].weapon_magazine < getWeaponMag(self.weapon) * 0.7) {
			if (bot->contact > WeaponCore_ReloadTime(self.weapon, self.weapons[0].weapon_magazine) + 0.4)
				self.button5 = true;
		}
		return;
	}

	// Let an advanced teammate finish a purchase while the last
	// zombie is at a safe distance. The squad uses one timer per wave.
	float can_keep_training = bot->skill == BOT_PRO && bot->target.classname == "ai_zombie" &&
		bot->nearest > 95 && self.health >= self.max_health * 0.65;
	if (bot->skill && !self.downed && (bot->contact > 2.5 || can_keep_training)) {
		if (Bot_SaveLastZombie())
			return;
	}

	if (!Bot_Face(point, 23 + bot->skill * 19))
		return;
	float aim = distance > 110 && !moving && !self.downed && !empty;
	if (aim && !IsDualWeapon(self.weapon) && (!bot->skill || Bot_UsesADSForRange(self.weapon)))
		self.button8 = true;
	if (time < bot->fire_after)
		return;

	// Finish a wounded attacker already within reach. Never close the
	// distance just for a knife kill.
	float finish = false;
	if (game_modifiers.gameplay.player.can_use_melee && !cvar("sv_headshotonly") && bot->skill && distance < 80 && !self.downed && !self.zoom && self.knife_delay <= time)
		finish = bot->target.health <= WepDef_CalculateMeleeDamage(self.weapon, self.has_bowie_knife);
	if (finish || empty || (bot->skill != BOT_PRO && self.weapon_anim_type == RELOAD && bot->nearest < 60)) {
		if (game_modifiers.gameplay.player.can_use_melee && !cvar("sv_headshotonly") && !self.downed && distance < WepDef_GetWeaponMeleeRange(self.weapon))
			self.button6 = !(self.semi_actions & SEMIACTION_MELEE);
		return;
	}
	if (distance > fire_range) {
		if (bot->skill && distance > aim_range && !moving && !self.downed &&
			bot->action == "defend" && bot->contact > 2.5 && bot->nearest > 180 && !bot->target.outside) {
			// Close a little against an isolated target. Let crowds
			// come into range and never reverse an ongoing retreat.
			vector step = bot->target.origin - self.origin;
			step_z = 0;
			step = normalize(step);
			if (Bot_CanStep(step))
				bot->move = step * 0.65;
		}
		return;
	}
	if (IsDualWeapon(self.weapon))
		self.button8 = true;
	self.button0 = true;
};
