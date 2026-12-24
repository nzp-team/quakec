/*
	server/entities/inventory.qc

	Map inventory and crafting.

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

#define INVENTORY_MAX_RECIPES 32
#define INVENTORY_MAX_INGREDIENTS 16

.string inventory_key, inventory_action, inventory_value;
.float inventory_index;

var struct inventory_part {
	string key, group, model, sound, return_target, add_target;
	float capacity, shared, swap, return_on_death, prompt, state, changed, installed_by;
	vector home_origin;
	entity carrier, pickup;
} inventory_parts[65];

var struct inventory_recipe {
	string key, pool, complete_target, add_target;
	float prompt, choice_prompt, all, duration, count, parts[INVENTORY_MAX_INGREDIENTS], changed, installed;
	entity station;
} inventory_recipes[INVENTORY_MAX_RECIPES + 1];

var struct inventory_layer {
	string category, title, icon, installed_icon, phase, value;
	float part, recipe, slot, entry, overlay, popup, team_popup, pinned;
} inventory_layers[128];

var struct inventory_phase {
	string key, value;
	float changed;
} inventory_phases[32];

var struct crafting_hold {
	entity station;
	float recipe, start, cycle;
};

.crafting_hold craft;
.float inventory_cursor, inventory_seen, inventory_sweep;
float inventory_part_count, inventory_recipe_count, inventory_layer_count, inventory_phase_count;
float inventory_revision;

//
// Inventory_String(node, key, fallback)
// Keeps mapper strings after the configuration document is released.
//
string(float node, string key, string fallback) Inventory_String =
{
	return strzone(Json_GetStringPath(node, key, fallback));
};

float(string key) Inventory_FindPart =
{
	for (float i = 1; i <= inventory_part_count; i++)
		if (inventory_parts[i].key == key)
			return i;
	error(sprintf("Unknown inventory part '%s'\n", key));
	return 0;
};

float(string key) Inventory_FindPhase =
{
	for (float i = 0; i < inventory_phase_count; i++)
		if (inventory_phases[i].key == key)
			return i;
	error(sprintf("Unknown inventory phase '%s'\n", key));
	return 0;
};

//
// Inventory_Load()
// Registers the map's parts, recipes and scoreboard entries at worldspawn.
//
void() Inventory_Load =
{
	string path = strzone(sprintf("data/inventory/%s.json", mapname));
	float root = Json_ParseFile(path);
	if (!root && json_file_missing) {
		strunzone(path);
		return;
	}
	if (!root)
		error(sprintf("Inventory %s: %s\n", path, json_error_msg));
	if (Json_Type(root) != JNODE_OBJECT)
		error(sprintf("Inventory %s: expected an object\n", path));
	strunzone(path);
	inventory_revision = 1;
	float groups = Json_ObjectGet(root, "groups");
	float parts = Json_ObjectGet(root, "parts");
	inventory_part_count = json_get_length(parts);
	if (inventory_part_count > 64)
		error("Inventory exceeds 64 parts");
	for (float i = 1; i <= inventory_part_count; i++) {
		float node = json_get_child_at_index(parts, i - 1);
		inventory_parts[i].key = strzone(json_get_name(node));
		string group = Inventory_String(node, "group", "");
		inventory_parts[i].group = group;
		float rules = Json_ObjectGet(groups, group);
		if (!rules)
			error(sprintf("Unknown inventory group '%s'\n", group));
		float solo = Json_ObjectGet(rules, "solo");
		if (solo && !coop && !deathmatch)
			rules = solo;
		inventory_parts[i].shared = Json_GetBoolPath(rules, "shared", false);
		inventory_parts[i].capacity = Json_GetFloatPath(rules, "capacity", 0);
		inventory_parts[i].swap = Json_GetBoolPath(rules, "swap", false);
		inventory_parts[i].return_on_death = Json_GetBoolPath(rules, "return_on_death", true);
		if (inventory_parts[i].capacity < 0 || inventory_parts[i].capacity != floor(inventory_parts[i].capacity))
			error(sprintf("Invalid capacity for %s", group));
		inventory_parts[i].add_target = Inventory_String(node, "contribution_target", "");
		inventory_parts[i].model = Inventory_String(node, "model", "");
		inventory_parts[i].sound = Inventory_String(node, "sound", "");
		inventory_parts[i].return_target = Inventory_String(node, "return_target", "");
		if (inventory_parts[i].model != "")
			precache_model(inventory_parts[i].model);
		if (inventory_parts[i].sound != "")
			precache_sound(inventory_parts[i].sound);
		string title = Json_GetStringPath(node, "name", inventory_parts[i].key);
		inventory_parts[i].prompt = Useprint_Register(sprintf("Hold %%b to take %s", title), '1 1 1');
	}
	float recipes = Json_ObjectGet(root, "recipes");
	inventory_recipe_count = json_get_length(recipes);
	if (inventory_recipe_count > INVENTORY_MAX_RECIPES)
		error("Inventory exceeds 32 recipes");
	for (float r = 1; r <= inventory_recipe_count; r++) {
		float def = json_get_child_at_index(recipes, r - 1);
		inventory_recipes[r].key = strzone(json_get_name(def));
		inventory_recipes[r].pool = Inventory_String(def, "pool", "");
		inventory_recipes[r].complete_target = Inventory_String(def, "target", "");
		inventory_recipes[r].add_target = Inventory_String(def, "contribution_target", "");
		inventory_recipes[r].duration = Json_GetFloatPath(def, "duration", 3);
		inventory_recipes[r].all = Json_GetBoolPath(def, "require_all", false);
		string name = Inventory_String(def, "name", inventory_recipes[r].key);
		inventory_recipes[r].prompt = Useprint_Register(sprintf("Hold %%b to build %s", name), '1 1 1');
		if (inventory_recipes[r].pool != "")
			inventory_recipes[r].choice_prompt = Useprint_Register(sprintf("Tap %%b to cycle / Hold to build %s", name), '1 1 1');
		strunzone(name);
		float items = Json_ObjectGet(def, "parts");
		float n = Json_ArrayLen(items);
		if (!n || n > INVENTORY_MAX_INGREDIENTS || inventory_recipes[r].duration <= 0)
			error(sprintf("Invalid recipe '%s'", inventory_recipes[r].key));
		inventory_recipes[r].count = n;
		for (float j = 0; j < n; j++) {
			float part = Inventory_FindPart(Json_ArrayStringAt(items, j, ""));
			for (float k = 0; k < j; k++)
				if (inventory_recipes[r].parts[k] == part)
					error("Duplicate recipe ingredient");
			inventory_recipes[r].parts[j] = part;
		}
	}
	float phases = Json_ObjectGet(root, "phases");
	inventory_phase_count = json_get_length(phases);
	if (inventory_phase_count > 32)
		error("Inventory exceeds 32 phases");
	for (float p = 0; p < inventory_phase_count; p++) {
		float phase = json_get_child_at_index(phases, p);
		inventory_phases[p].key = strzone(json_get_name(phase));
		inventory_phases[p].value = strzone(Json_AsString(phase, ""));
	}
	float entries = Json_ObjectGet(root, "entries");
	for (float e = 0; e < Json_ArrayLen(entries); e++) {
		float entry = Json_ArrayAt(entries, e);
		string category = Inventory_String(entry, "category", "");
		string label = Inventory_String(entry, "name", "");
		float cells = Json_ObjectGet(entry, "cells");
		for (float c = 0; c < Json_ArrayLen(cells); c++) {
			float cell = Json_ArrayAt(cells, c);
			float l = inventory_layer_count++;
			if (l >= 128 || e >= 128)
				error("Inventory exceeds 128 display layers");
			inventory_layers[l].category = category;
			inventory_layers[l].title = label;
			inventory_layers[l].entry = e;
			inventory_layers[l].slot = Json_GetFloatPath(cell, "slot", c);
			if (inventory_layers[l].slot != floor(inventory_layers[l].slot) || inventory_layers[l].slot < 0 ||
				inventory_layers[l].slot >= 12)
				error("Inventory slot outside 0..11");
			string part_key = Json_GetStringPath(cell, "part", "");
			if (part_key != "")
				inventory_layers[l].part = Inventory_FindPart(part_key);
			string recipe_key = Json_GetStringPath(cell, "recipe", "");
			if (recipe_key != "") {
				for (float recipe = 1; recipe <= inventory_recipe_count; recipe++)
					if (inventory_recipes[recipe].key == recipe_key)
						inventory_layers[l].recipe = recipe;
				if (!inventory_layers[l].recipe || inventory_layers[l].part)
					error(sprintf("Invalid display recipe '%s'", recipe_key));
			}
			inventory_layers[l].icon = Inventory_String(cell, "icon", "");
			inventory_layers[l].installed_icon = Inventory_String(cell, "installed_icon", "");
			inventory_layers[l].phase = Inventory_String(cell, "phase", "");
			if (inventory_layers[l].phase != "")
				Inventory_FindPhase(inventory_layers[l].phase);
			inventory_layers[l].value = Inventory_String(cell, "value", "");
			if (strlen(category) > 47 || strlen(label) > 47 || strlen(inventory_layers[l].icon) >= 64 ||
				strlen(inventory_layers[l].installed_icon) >= 64)
				error("Inventory HUD label or image path is too long");
			inventory_layers[l].overlay = Json_GetBoolPath(cell, "overlay", false);
			inventory_layers[l].popup = Json_GetBoolPath(entry, "popup", true);
			inventory_layers[l].team_popup = Json_GetBoolPath(entry, "team_popup", false);
			inventory_layers[l].pinned = Json_GetBoolPath(cell, "pin_carried", false);
		}
	}
	json_free(root);
};

float(float l) Inventory_Visible =
{
	if (inventory_layers[l].phase == "")
		return true;
	return inventory_phases[Inventory_FindPhase(inventory_layers[l].phase)].value == inventory_layers[l].value;
};

//
// Inventory_SendUpdates()
// Sends bounded snapshots on join and only changed layers afterwards.
//
void() Inventory_SendUpdates =
{
	if (!inventory_layer_count || self.inventory_seen == inventory_revision)
		return;
	if (!self.inventory_cursor)
		self.inventory_sweep = inventory_revision;
	float sent = 0;
	while (self.inventory_cursor < inventory_layer_count && sent < 2) {
		float l = self.inventory_cursor++;
		float part = inventory_layers[l].part;
		float r = inventory_layers[l].recipe;
		if (self.inventory_seen && inventory_parts[part].changed <= self.inventory_seen &&
			inventory_recipes[r].changed <= self.inventory_seen) {
			if (inventory_layers[l].phase == "")
				continue;
			if (inventory_phases[Inventory_FindPhase(inventory_layers[l].phase)].changed <= self.inventory_seen)
				continue;
		}
		msg_entity = self;
		WriteByte(MSG_ONE, SVC_INVENTORY);
		WriteByte(MSG_ONE, self.inventory_seen ? INVENTORY_MSG_STATE : INVENTORY_MSG_LAYOUT);
		WriteByte(MSG_ONE, l);
		if (!self.inventory_seen) {
			WriteByte(MSG_ONE, inventory_layers[l].entry);
			WriteByte(MSG_ONE, inventory_layers[l].slot);
			WriteByte(MSG_ONE, inventory_layers[l].overlay * INVENTORY_FLAG_OVERLAY +
				inventory_layers[l].pinned * INVENTORY_FLAG_PINNED);
			WriteString(MSG_ONE, inventory_layers[l].category);
			WriteString(MSG_ONE, inventory_layers[l].title);
			WriteString(MSG_ONE, inventory_layers[l].icon);
			WriteString(MSG_ONE, inventory_layers[l].installed_icon);
		}
		float state = part ? inventory_parts[part].state : INVENTORY_STATE_AVAILABLE;
		if (r) {
			if (inventory_recipes[r].installed == inventory_recipes[r].count)
				state = INVENTORY_STATE_INSTALLED;
			else if (inventory_recipes[r].installed > 0)
				state = INVENTORY_STATE_AVAILABLE;
			else
				state = INVENTORY_STATE_MISSING;
		}
		if (!Inventory_Visible(l) || (inventory_layers[l].overlay && !state))
			state = INVENTORY_STATE_HIDDEN;
		WriteByte(MSG_ONE, state);
		WriteEntity(MSG_ONE, inventory_parts[part].carrier);
		sent++;
	}
	if (self.inventory_cursor == inventory_layer_count) {
		self.inventory_cursor = 0;
		self.inventory_seen = self.inventory_sweep;
	}
};

void(float part, entity player) Inventory_Popup =
{
	for (float l = 0; l < inventory_layer_count; l++) {
		if (!inventory_layers[l].popup || inventory_layers[l].part != part || !Inventory_Visible(l))
			continue;
		entity client = world;
		while ((client = find(client, classname, "player"))) {
			if (client.bot_slot || (client != player && !inventory_layers[l].team_popup))
				continue;
			msg_entity = client;
			WriteByte(MSG_ONE, SVC_INVENTORY);
			WriteByte(MSG_ONE, INVENTORY_MSG_POPUP);
			WriteByte(MSG_ONE, inventory_layers[l].entry);
		}
		return;
	}
};

void(string name, entity player) Inventory_FireTarget =
{
	if (name == "")
		return;
	entity previous = self;
	entity old_activator = activator;
	self = spawn();
	self.target = name;
	self.enemy = activator = player;
	SUB_UseTargets();
	remove(self);
	self = previous;
	activator = old_activator;
};

void() Inventory_Touch;

void(float i, vector position, float on_floor) Inventory_SpawnPickup =
{
	entity ent = spawn();
	ent.inventory_index = i;
	ent.classname = "inventory_pickup";
	ent.touch = Inventory_Touch;
	ent.solid = SOLID_TRIGGER;
	if (inventory_parts[i].model != "")
		setmodel(ent, inventory_parts[i].model);
	if (on_floor)
		position_z -= ent.mins_z;
	setsize(ent, '-16 -16 -16', '16 16 16');
	setorigin(ent, position);
	inventory_parts[i].pickup = ent;
};

void(float i, entity player, float home) Inventory_Drop =
{
	inventory_parts[i].carrier = world;
	inventory_parts[i].state = INVENTORY_STATE_MISSING;
	inventory_parts[i].installed_by = 0;
	inventory_parts[i].changed = ++inventory_revision;
	if (inventory_parts[i].pickup)
		remove(inventory_parts[i].pickup);
	inventory_parts[i].pickup = world;
	vector position = player.origin;
	if (!home) {
		traceline(position, position - '0 0 256', true, player);
		if (trace_startsolid || trace_fraction == 1)
			home = true;
		position = trace_endpos;
		float contents = pointcontents(position + '0 0 1');
		if (contents == CONTENT_SOLID || contents == CONTENT_SKY || contents == CONTENT_LAVA || contents == CONTENT_SLIME)
			home = true;
	}
	if (home && inventory_parts[i].return_target != "") {
		Inventory_FireTarget(inventory_parts[i].return_target, player);
		return;
	}
	Inventory_SpawnPickup(i, home ? inventory_parts[i].home_origin : position, !home);
};

void(entity player) Inventory_ReleaseParts =
{
	for (float i = 1; i <= inventory_part_count; i++)
		if (inventory_parts[i].carrier == player)
			Inventory_Drop(i, player, inventory_parts[i].return_on_death);
};

//
// Inventory_Take(part, player)
// Transfers a unique part and handles a full carry group.
//
float(float i, entity player) Inventory_Take =
{
	if (inventory_parts[i].state || (!inventory_parts[i].shared && player.classname != "player"))
		return false;
	float oldest = 0, count = 0;
	for (float j = 1; j <= inventory_part_count; j++) {
		if (inventory_parts[j].group != inventory_parts[i].group || inventory_parts[j].state != INVENTORY_STATE_AVAILABLE)
			continue;
		if (!inventory_parts[i].shared && inventory_parts[j].carrier != player)
			continue;
		count++;
		if (!oldest || inventory_parts[j].changed < inventory_parts[oldest].changed)
			oldest = j;
	}
	if (inventory_parts[i].capacity > 0 && count >= inventory_parts[i].capacity) {
		if (!inventory_parts[i].swap)
			return false;
		Inventory_Drop(oldest, player, player.classname != "player");
		if (inventory_parts[i].state || inventory_parts[oldest].state)
			return false;
	}
	if (inventory_parts[i].pickup)
		remove(inventory_parts[i].pickup);
	inventory_parts[i].pickup = world;
	inventory_parts[i].carrier = inventory_parts[i].shared ? world : player;
	inventory_parts[i].state = INVENTORY_STATE_AVAILABLE;
	inventory_parts[i].changed = ++inventory_revision;
	if (inventory_parts[i].sound != "" && player.classname == "player")
		Sound_PlaySound(player, inventory_parts[i].sound, SOUND_TYPE_ENV_OBJECT, SOUND_PRIORITY_PLAYALWAYS);
	Inventory_Popup(i, player);
	return true;
};

void() Inventory_Touch =
{
	if (other.classname != "player" || other.downed || other.isBuying || other.is_spectator ||
		other.weapon == W_DEATH || other.health <= 0 || (other.map_control_flags & PLAYER_CONTROL_FROZEN))
		return;
	Player_UseprintWithWait(other, self, inventory_parts[self.inventory_index].prompt, 0);
	if (!Player_UseButtonPressed(other, self) || other.semi_actions & SEMIACTION_USE)
		return;
	if (Inventory_Take(self.inventory_index, other))
		other.semi_actions |= SEMIACTION_USE;
};

void() Inventory_Activate =
{
	if (self.inventory_action == "phase") {
		float phase = self.inventory_index;
		if (inventory_phases[phase].value == self.inventory_value)
			return;
		strunzone(inventory_phases[phase].value);
		inventory_phases[phase].value = strzone(self.inventory_value);
		inventory_phases[phase].changed = ++inventory_revision;
	} else if (self.inventory_action == "reset") {
		float r = self.inventory_index;
		for (float j = 0; j < inventory_recipes[r].count; j++) {
			float part = inventory_recipes[r].parts[j];
			if (inventory_parts[part].installed_by == r)
				Inventory_Drop(part, activator, true);
		}
		if (inventory_recipes[r].station && inventory_recipes[r].station.inventory_index == r)
			inventory_recipes[r].station.inventory_index = 0;
		inventory_recipes[r].station = world;
		inventory_recipes[r].installed = 0;
		inventory_recipes[r].changed = ++inventory_revision;
	} else {
		if (!Inventory_Take(self.inventory_index, activator))
			return;
		inventory_parts[self.inventory_index].home_origin = self.origin;
	}
	self.enemy = activator;
	SUB_UseTargets();
};

//
// target_inventory()
// Registers a target-driven grant, recipe reset or phase change.
//
void() target_inventory =
{
	self.use = Inventory_Activate;
	if (self.inventory_action == "phase") {
		self.inventory_index = Inventory_FindPhase(self.inventory_key);
	} else if (self.inventory_action == "reset") {
		for (float r = 1; r <= inventory_recipe_count; r++)
			if (inventory_recipes[r].key == self.inventory_key)
				self.inventory_index = r;
		if (!self.inventory_index)
			objerror("Unknown inventory recipe to reset");
	} else {
		if (self.inventory_action != "" && self.inventory_action != "give")
			objerror("Unknown inventory action");
		self.inventory_index = Inventory_FindPart(self.inventory_key);
	}
};

//
// Craft_Available(station, player, recipe)
// Counts the parts this player can install at this station right now.
//
float(entity station, entity player, float r) Craft_Available =
{
	if (station.inventory_index && station.inventory_index != r)
		return 0;
	if (inventory_recipes[r].station && inventory_recipes[r].station != station)
		return 0;
	if (station.inventory_key != inventory_recipes[r].key && station.inventory_key != inventory_recipes[r].pool)
		return 0;
	float count = 0;
	for (float j = 0; j < inventory_recipes[r].count; j++) {
		float part = inventory_recipes[r].parts[j];
		if (inventory_parts[part].state == INVENTORY_STATE_AVAILABLE && (!inventory_parts[part].carrier ||
			inventory_parts[part].carrier == player))
			count++;
		else if (inventory_recipes[r].all && inventory_parts[part].installed_by != r)
			return 0;
	}
	return count;
};

void() Inventory_ResetClient =
{
	self.inventory_cursor = self.inventory_seen = self.inventory_sweep = 0;
	self.craft.station = world;
	self.craft.cycle = 0;
};

void() W_TakeOut;
void(entity player) W_HideCrosshair;

void() Craft_Stop =
{
	entity station = self.craft.station;
	if (!station)
		return;
	self.craft.station = world;

	entity builder = find(world, classname, "player");
	while (builder && builder.craft.station != station)
		builder = find(builder, classname, "player");
	if (!builder)
		Sound_StopSound(MSG_ALL, station, CHAN_ITEM);
	Sound_StopSound(MSG_ALL, self, CHAN_ITEM);
	self.isBuying = false;
	Player_RemoveProgressBar(self);
	self.weaponmodel = "";
	if (self.health > 0 && !self.downed && !self.is_spectator)
		W_TakeOut();
};

//
// Craft_UpdateHold()
// Advances the active hold and commits the contribution on completion.
//
float() Craft_UpdateHold =
{
	entity station = self.craft.station;
	if (!station)
		return false;
	float r = self.craft.recipe;
	if (!self.button7 || (self.map_control_flags & PLAYER_CONTROL_FROZEN) || self.downed || self.health <= 0 ||
		!PlayerIsLooking(self, station) || !Craft_Available(station, self, r)) {
		if (!self.button7 && time - self.craft.start < 0.25)
			self.craft.cycle++;
		Craft_Stop();
		return false;
	}
	vector lo = self.absmin - station.absmax;
	vector hi = station.absmin - self.absmax;
	if (lo_x > 0 || lo_y > 0 || lo_z > 0 || hi_x > 0 || hi_y > 0 || hi_z > 0) {
		Craft_Stop();
		return false;
	}
	float elapsed = time - self.craft.start;
	float duration = inventory_recipes[r].duration;
	float crack_duration = duration < 2.5 ? duration : 2.5;
	self.impulse = 0;
	if (elapsed < duration) {
		if (elapsed < crack_duration)
			self.weaponframe = 1 + floor(50 * elapsed / crack_duration);
		else
			self.weaponmodel = "";
		return true;
	}
	station.inventory_index = r;
	inventory_recipes[r].station = station;
	float done = 0, added = 0;
	float installed[INVENTORY_MAX_INGREDIENTS];
	for (float j = 0; j < inventory_recipes[r].count; j++) {
		float i = inventory_recipes[r].parts[j];
		if ((!added || inventory_recipes[r].all) && inventory_parts[i].state == INVENTORY_STATE_AVAILABLE &&
			(!inventory_parts[i].carrier || inventory_parts[i].carrier == self)) {
			inventory_parts[i].state = INVENTORY_STATE_INSTALLED;
			inventory_parts[i].carrier = world;
			inventory_parts[i].installed_by = r;
			inventory_parts[i].changed = ++inventory_revision;
			installed[added++] = i;
		}
		if (inventory_parts[i].installed_by == r)
			done++;
	}
	inventory_recipes[r].installed = done;
	inventory_recipes[r].changed = ++inventory_revision;
	Craft_Stop();
	self.semi_actions |= SEMIACTION_USE;
	for (float n = 0; n < added; n++)
		Inventory_FireTarget(inventory_parts[installed[n]].add_target, self);
	Inventory_FireTarget(inventory_recipes[r].add_target, self);
	if (done == inventory_recipes[r].count) {
		sound(station, CHAN_AUTO, "sounds/machines/crafting/assemble.wav", 0.6, 2);
		if (station.spawnflags & 1)
			station.inventory_index = 0;
		Inventory_FireTarget(inventory_recipes[r].complete_target, self);
		entity player = self;
		entity old_activator = activator;
		self = station;
		self.enemy = activator = player;
		SUB_UseTargets();
		self = player;
		activator = old_activator;
	}
	return true;
};

void() Craft_Touch =
{
	if (other.classname != "player" || other.downed || other.is_spectator || other.health <= 0 || other.isBuying ||
		other.weapon == W_DEATH || other.equipment_action.item_id || other.zoom || other.sprinting)
		return;
	if (other.weapon_anim_type || other.weapon2_anim_type || (other.map_control_flags & PLAYER_CONTROL_FROZEN))
		return;
	if (other.reload_delay > time || other.fire_delay > time || other.knife_delay > time ||
		other.grenade_delay > time || !PlayerIsLooking(other, self))
		return;
	float choices[INVENTORY_MAX_RECIPES], count = 0;
	for (float r = 1; r <= inventory_recipe_count; r++)
		if (Craft_Available(self, other, r))
			choices[count++] = r;
	if (!count)
		return;
	float recipe = choices[other.craft.cycle % count];
	Player_UseprintWithWait(other, self, count > 1 ? inventory_recipes[recipe].choice_prompt : inventory_recipes[recipe].prompt, 0);
	if (!Player_UseButtonPressed(other, self) || other.semi_actions & SEMIACTION_USE)
		return;
	other.craft.station = self;
	other.craft.recipe = recipe;
	other.craft.start = time;
	other.isBuying = true;
	other.weaponmodel = "models/v_crack.mdl";
	other.weapon2model = "";
	other.weaponframe = 1;
	other.viewmodel_effects = 0;
	sound(self, CHAN_ITEM, "sounds/machines/crafting/craft.wav", 0.3, 2);
	sound(other, CHAN_ITEM, "sounds/machines/crafting/crack.wav", 0.85, 2, 100, SOUNDFLAG_FOLLOW);
	Player_InitiateProgressBar(other, inventory_recipes[recipe].duration, "Crafting...");
	W_HideCrosshair(other);
};

//
// trigger_craft()
// Sets up a brush that accepts a recipe or a pool of recipes.
//
void() trigger_craft =
{
	if (self.inventory_key == "")
		objerror("Missing crafting recipe or pool");
	float found = false;
	for (float r = 1; r <= inventory_recipe_count; r++)
		if (inventory_recipes[r].key == self.inventory_key || inventory_recipes[r].pool == self.inventory_key)
			found = true;
	if (!found)
		objerror("Unknown crafting recipe or pool");
	precache_model("models/v_crack.mdl");
	precache_sound("sounds/machines/crafting/craft.wav");
	precache_sound("sounds/machines/crafting/assemble.wav");
	precache_sound("sounds/machines/crafting/crack.wav");
	InitTrigger();
	self.touch = Craft_Touch;
};
