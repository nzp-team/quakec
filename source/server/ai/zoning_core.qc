/*
	server/ai/standard/zoning_core.qc

	Zoning System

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
float zone_timer;

float num_zones;
// offset zone check delay to every 2.75 seconds 
// in attempt to reduce calculation load
// tested against values produced by ai_delay_time
// to ensure we are running seperately from pathfinding
float zone_timer_delay = 2.75;
// Spawns are shared by the squad. Cache the union so a zone change
// never disables another player's room or walks the spawn list per bot.
float zone_active[MAX_ZONES];
string zone_start_target;
float zone_player_count;
// the following store players current and previous zone
.float current_zone;
.float previous_zone;

// version 1.1.0 of the zone tool does not yet strip
// data from the map file, so we remove the entity here
void() spawn_zone =
{
    remove(self);
    return;
}

float(float adj_zone, float match) Zoning_IsOpen =
{
    entity door;
    door = find(world, wayTarget, stored_zones[adj_zone].way_target[match]);
    if (door != world) {
        if (door.state == STATE_BOTTOM) {
            return 0;
        } 
    }

    return 1;
}

//
// Zoning_CheckDoors (players, adj_zone)
//
float(entity players, float adj_zone) Zoning_CheckDoors =
{
    float current = players.current_zone;
    float shared_door = false;
    for (float i = 0; i < stored_zones[adj_zone].num_way_targets; i++) {
        string link = stored_zones[adj_zone].way_target[i];
        if (link == "")
            continue;
        for (float j = 0; j < stored_zones[current].num_way_targets; j++) {
            if (stored_zones[current].way_target[j] == link) {
                shared_door = true;
                if (Zoning_IsOpen(adj_zone, i))
                    return true;
            }
        }
    }
    return !shared_door;
}

void(entity player) Zoning_MarkSpawns =
{
    float current = player.current_zone;
    zone_active[current] = true;
    for (float i = 0; i < stored_zones[current].num_adj_zones; i++) {
        float adjacent = stored_zones[current].adj_zone_id[i];
        for (float j = 0; j < num_zones; j++) {
            if (stored_zones[j].id == adjacent) {
                if (!zone_active[j])
                    zone_active[j] = Zoning_CheckDoors(player, j);
                break;
            }
        }
    }
}

float(entity point) Zoning_SpawnActive =
{
    // Untagged spawns belong to the starting room. The first player
    // to leave it may already be several rooms away on the next check.
    string group = point.targetname;
    if (group == "")
        group = zone_start_target;
    for (float i = 0; i < num_zones; i++) {
        if (zone_active[i] && stored_zones[i].targets == group)
            return true;
    }
    return false;
}

void(string active, string inactive) Zoning_UpdateSpawns =
{
    // Leave relay-disabled (spawn_*_in) entities under map control.
    entity point = world;
    while ((point = find(point, classname, active))) {
        if (!Zoning_SpawnActive(point))
            point.classname = inactive;
    }
    while ((point = find(point, classname, inactive))) {
        if (Zoning_SpawnActive(point))
            point.classname = active;
    }
}

//
// Zoning_GetCurrentZone (players)
// Stores each players current zone
// inside of a global .float
// players.current_zone
//
void(entity players) Zoning_GetCurrentZone =
{
    vector brush_mins;
    vector brush_maxs;

    brush_mins = '0.0 0.0 0.0';
    brush_maxs = '0.0 0.0 0.0';

    float player_x = players.origin[0];
    float player_y = players.origin[1];
    float player_z = players.origin[2];

    // check which zone this player is currently in.
    // start by looking through possible zones
    for (float i = 0; i < num_zones; i++) {
        // iterate through all brushes in this zone
        for (float k = 0; k < stored_zones[i].num_brushes; k++) {
            brush_mins = stored_zones[i].brush_mins[k];
            brush_maxs = stored_zones[i].brush_maxs[k];
            // check to see if there's a player inside of a known brush
            if (player_x >= brush_mins[0] && player_x <= brush_maxs[0]) {
                if (player_y >= brush_mins[1] && player_y <= brush_maxs[1]) {
                    if (player_z >= brush_mins[2] && player_z <= brush_maxs[2]) {
                        players.current_zone = i;
                        break;
                    }
                }
            }
        }
    }
}

void() Zoning_SpawnEnts =
{
#ifdef DEBUG
    vector brush_mins;
    vector brush_maxs;

    vector plot_point;

    float j = 0;

    brush_mins = '0.0 0.0 0.0';
    brush_maxs = '0.0 0.0 0.0';
    
    plot_point = '0.0 0.0 0.0';

    for (float i = 0; i < num_zones; i++) {
        for (float k = 0; k < stored_zones[i].num_brushes; k++) {

            brush_mins = stored_zones[i].brush_mins[k];
            brush_maxs = stored_zones[i].brush_maxs[k];

            dprint("spawning info for zone ");
            dprint(stored_zones[i].name);    
            dprint("\n");
            dprint("num_brushes ");
            dprint(ftos(stored_zones[i].num_brushes));
            dprint("\n");

            dprint("mins ");
            dprint(ftos(brush_mins[0]));
            dprint(" ");
            dprint(ftos(brush_mins[1]));
            dprint(" ");
            dprint(ftos(brush_mins[2]));
            dprint("\n");
            dprint("maxs ");
            dprint(ftos(brush_maxs[0]));
            dprint(" ");
            dprint(ftos(brush_maxs[1]));
            dprint(" ");
            dprint(ftos(brush_maxs[2]));
            dprint("\n");

            // min x 
            // min y
            // min z

            plot_point[0] = brush_mins[0];
            plot_point[1] = brush_mins[1];
            plot_point[2] = brush_mins[2];

            entity zone_view;
            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/instakill!.mdl");
            setmodel(zone_view, "models/pu/instakill!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;

            // min x 
            // max y
            // min z

            plot_point[0] = brush_mins[0];
            plot_point[1] = brush_maxs[1];
            plot_point[2] = brush_mins[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/x2!.mdl");
            setmodel(zone_view, "models/pu/x2!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;

            // min x 
            // min y
            // max z

            plot_point[0] = brush_mins[0];
            plot_point[1] = brush_mins[1];
            plot_point[2] = brush_maxs[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/pack!.mdl");
            setmodel(zone_view, "models/pu/pack!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;

            // max x 
            // min y
            // min z

            plot_point[0] = brush_maxs[0];
            plot_point[1] = brush_mins[1];
            plot_point[2] = brush_mins[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/points!.mdl");
            setmodel(zone_view, "models/pu/points!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;

            // max x 
            // max y
            // max z

            plot_point[0] = brush_maxs[0];
            plot_point[1] = brush_maxs[1];
            plot_point[2] = brush_maxs[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/nuke!.mdl");
            setmodel(zone_view, "models/pu/nuke!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;

            // max x 
            // max y
            // min z

            plot_point[0] = brush_maxs[0];
            plot_point[1] = brush_maxs[1];
            plot_point[2] = brush_mins[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/carpenter!.mdl");
            setmodel(zone_view, "models/pu/carpenter!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;


            // min x 
            // max y
            // max z

            plot_point[0] = brush_mins[0];
            plot_point[1] = brush_maxs[1];
            plot_point[2] = brush_maxs[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/maxammo!.mdl");
            setmodel(zone_view, "models/pu/maxammo!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;

            // max x 
            // min y
            // max z

            plot_point[0] = brush_maxs[0];
            plot_point[1] = brush_mins[1];
            plot_point[2] = brush_maxs[2];

            zone_view = spawn();

            setorigin(zone_view, plot_point);
            zone_view.solid = SOLID_NOT;
            precache_model("models/pu/perkbottle!.mdl");
            setmodel(zone_view, "models/pu/perkbottle!.mdl");
            zone_view.classname = "zone_view";
	        zone_view.effects = EF_FULLBRIGHT;
        }
    }
#endif
}

//
// Zoning_SetFog (players)
// Sets a zones custom fog value
// which is updated per player
// individually
//
void(entity players) Zoning_SetFog =
{
    if (players == world)
		return;

    string fog_value = "";

    // if this round is a dog round
    if (rounds == dogRound && map_has_hellhounds) {
        roundtype = 2;
        fog_value = strcat(game_modifier_hellhound_fog_color, "\n");
    } else {
        // zombie round
        roundtype = 1;
        
        if (has_zone_file) {
            // get which zone this player is currently in
            Zoning_GetCurrentZone(players);

            // no fog value stored in this zone
            if (stored_zones[players.current_zone].fog_value == "") {
                if (game_modifier_default_fog_color != "")
                            // use whole map fog if available
                            fog_value = strcat(game_modifier_default_fog_color, "\n");
                        else
                            fog_value = "0 0 0 0 0\n";
            } else {
                // we have custom fog for this zone
                fog_value = strcat(stored_zones[players.current_zone].fog_value, "\n");
            }
        } else {
            // use values set for the map
            if (game_modifier_default_fog_color != "") {
				fog_value = strcat(game_modifier_default_fog_color, "\n");
            } else {
                fog_value = "0 0 0 0 0\n";
            }
        }
    }
    if (!players.bot_slot)
        stuffcmd(players, strcat("fog ", fog_value));
}

//
// Zoning_PrintZones (players)
// Unused debug function
// leftover in case of future bugs
//
#ifdef DEBUG
void(entity players) Zoning_PrintZones =
{
    dprint("====================");
    dprint("\n");
    dprint("Current Zone: ");
    dprint(stored_zones[players.current_zone].name);
    dprint("\n");

    dprint("Previous Zone: ");
    dprint(stored_zones[players.previous_zone].name);
    dprint("\n");

    for (float i = 0; i < stored_zones[players.current_zone].num_adj_zones; i++) {
        float adj_zone = stored_zones[players.current_zone].adj_zone_id[i];
        for (float k = 0; k < num_zones; k++) {
            if (stored_zones[k].id == adj_zone) {
                dprint("Adj Zone Name: ");
                dprint(stored_zones[k].name);
                dprint("\n");
            }
        }
    }
    dprint("\n");
    dprint("====================");
    dprint("\n");

    entity zombies = find (world, classname, "spawn_zombie");
    while (zombies != world) {
        for (float i = 0; i < num_zones; i++) {
            if(stored_zones[i].targets == zombies.targetname) {
                dprint("spawn active in zone ");
                dprint(stored_zones[i].name);
                dprint("\n");
                break;
            }
        }
        zombies = find(zombies, classname, "spawn_zombie");
    }

    zombies = find (world, classname, "spawn_zombie_disabled");
    while (zombies != world) {
        for (float i = 0; i < num_zones; i++) {
            if(stored_zones[i].targets == zombies.targetname) {
                dprint("spawn INACTIVE in zone ");
                dprint(stored_zones[i].name);
                dprint("\n");
                break;
            }
        }
        zombies = find(zombies, classname, "spawn_zombie_disabled");
    }
}
#endif // DEBUG

//
// Zoning_UpdateAllZones (power_flipped)
// Updates each players current zone 
// on a timer set for ~3 seconds
// which fires spawn and fog logic
//
void(float force_update) Zoning_UpdateAllZones =
{
    if (!has_zone_file || !num_zones || (!force_update && zone_timer > time))
        return;

    float changed = force_update;
    float count = 0;
    entity player = world;
    while ((player = find(player, classname, "player"))) {
        if (player.is_spectator)
            continue;
        Zoning_GetCurrentZone(player);
        if (!count && !zone_player_count)
            zone_start_target = stored_zones[player.current_zone].targets;
        count++;
        if (!zone_player_count || force_update || player.previous_zone != player.current_zone) {
            changed = true;
            Zoning_SetFog(player);
        }
        player.previous_zone = player.current_zone;
#ifdef DEBUG
        Zoning_PrintZones(player);
#endif // DEBUG
    }
    zone_timer = time + zone_timer_delay;
    if (!count || (!changed && count == zone_player_count))
        return;
    zone_player_count = count;

    for (float i = 0; i < num_zones; i++)
        zone_active[i] = false;
    player = world;
    while ((player = find(player, classname, "player"))) {
        if (!player.is_spectator)
            Zoning_MarkSpawns(player);
    }
    Zoning_UpdateSpawns("spawn_zombie", "spawn_zombie_disabled");
    Zoning_UpdateSpawns("spawn_dog", "spawn_dog_disabled");

    // The random spawn selector expects dense IDs on active spawns.
    zombie_spawn_points = 0;
    entity point = world;
    while ((point = find(point, classname, "spawn_zombie")))
        point.spawn_id = zombie_spawn_points++;
}

//
// Zoning_ParseZoneFile (zone_file)
// Parses a zone file supplied by mapper
// and stores the data of each zone
// into stored_zones[num_zones]
//
void(float zone_file) Zoning_ParseZoneFile =
{
    string h;
    string zone_firstline;
    string zone_header;
    string zone_version;
    float parsing = 1;

    while (parsing) {
        // read the header to validate that
        // this is a zone file
        h = fgets(zone_file);
        zone_firstline = strzone(h);
        zone_header = strzone(substring(zone_firstline, 0, 17));
        if (zone_header != "zone_file_version") {
            parsing = 0;
        }

        // version of the zone file
        zone_version = strzone(substring(zone_firstline, 19, 24));
        // number of zones in map
        h = fgets(zone_file);
        num_zones = stof(substring(h, 17, 20));

        for(float i = 0; i < num_zones; i++) {
            // zone name
            h = fgets(zone_file);
            stored_zones[i].name = strzone(strtrim(h));
            // zone id
            h = fgets(zone_file);
            stored_zones[i].id = stof(strzone(strtrim(h)));
            // zone targets
            h = fgets(zone_file);
            stored_zones[i].targets = strzone(strtrim(h));
            // zone custom fog value
            h = fgets(zone_file);
            stored_zones[i].fog_value = strzone(strtrim(h));
            // number of adjacent zones
            h = fgets(zone_file);
            stored_zones[i].num_adj_zones = stof(strzone(strtrim(h)));
            // adjacent zones id's
            for(float j = 0; j < stored_zones[i].num_adj_zones; j++) {
                h = fgets(zone_file);
                stored_zones[i].adj_zone_id[j] = stof(strzone(strtrim(h)));
            }
            // number of brushes in this zone
            h = fgets(zone_file);
            stored_zones[i].num_brushes = stof(strzone(strtrim(h)));
            // all brush mins/maxs
            for (float k = 0; k < stored_zones[i].num_brushes; k++) {
                h = fgets(zone_file);
                string brush_mins = strzone(strtrim(h));
                vector brush_mins_vec = stov(brush_mins);
                stored_zones[i].brush_mins[k][0] = brush_mins_vec[0];
                stored_zones[i].brush_mins[k][1] = brush_mins_vec[1];
                stored_zones[i].brush_mins[k][2] = brush_mins_vec[2];
                h = fgets(zone_file);
                string brush_maxs = strzone(strtrim(h));
                vector brush_maxs_vec = stov(brush_maxs);
                stored_zones[i].brush_maxs[k][0] = brush_maxs_vec[0];
                stored_zones[i].brush_maxs[k][1] = brush_maxs_vec[1];
                stored_zones[i].brush_maxs[k][2] = brush_maxs_vec[2];
            }

            if (zone_version != "1.0.0") {
                // number of wayTargets
                h = fgets(zone_file);
                string num_way_targets = strzone(strtrim(h));
                stored_zones[i].num_way_targets = stof(num_way_targets);
                // wayTargets in this zone
                for (float l = 0; l < stored_zones[i].num_way_targets; l++) {
                    h = fgets(zone_file);
                    stored_zones[i].way_target[l] = strzone(strtrim(h));
                }
            } else {
                stored_zones[i].num_way_targets = 0;
                stored_zones[i].way_target[0] = "";
            }
        }
        parsing = 0;
    }

    has_zone_file = 1;
}

//
// Zoninng_LoadData ()
// Open the zone file we
// want to parse
//
void() Zoning_LoadData =
{
    float file;
    string h;

    h = strcat(mappath, ".nsz");
	file = fopen (h, FILE_READ);

    if (file == -1) {
        dprint("Zone file not present\n");
        has_zone_file = 0;
        return;
    }

    Zoning_ParseZoneFile(file);

    fclose(file);
}