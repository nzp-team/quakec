/*
	server/ai/standard/waypoints_core.qc

	non-pc waypoint impulsing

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

float waypoint_action;

const float waypoint_mode_active = 2;

void() Waypoint_InitMode =
{
	if (cvar("waypoint_mode") == waypoint_mode_active)
		cvar_set("waypoint_mode", "0");
};

void(entity ent, optional float recycling) Zombie_Death_Cleanup;
void(entity ent) Dog_Death_Cleanup;
void() removeZombie;

void(string actor_class) Waypoint_RemoveActors =
{
	entity oldself = self;
	while ((self = find(world, classname, actor_class))) {
		if (!self.goaldummy) {
			remove(self);
			continue;
		}

		if (actor_class == "ai_zombie")
			Zombie_Death_Cleanup(self, true);
		else
			Dog_Death_Cleanup(self);
		removeZombie();
	}
	self = oldself;
};

void(string door_class) Waypoint_DisableDoorCollision =
{
	for (entity door = find(world, classname, door_class); door; door = find(door, classname, door_class)) {
		door.solid = SOLID_NOT;
		setorigin(door, door.origin);
	}
};

void() Waypoint_UpdateMode =
{
	float mode = cvar("waypoint_mode");
	if (waypoint_mode) {
		if (mode != waypoint_mode_active)
			cvar_set("waypoint_mode", ftos(waypoint_mode_active));
		return;
	}
	if (!mode)
		return;

	waypoint_mode = true;
	cvar_set("waypoint_mode", ftos(waypoint_mode_active));
	Waypoint_RemoveActors("ai_zombie");
	Waypoint_RemoveActors("ai_dog");
	for (entity node = find(world, classname, "waypoint"); node; node = find(node, classname, "waypoint"))
		setmodel(node, node.targetname != "" ? "models/way/normal_way_door.spr" : "models/way/normal_way.spr");

	Waypoint_DisableDoorCollision("door_nzp_cost");
	Waypoint_DisableDoorCollision("door_nzp");
	Waypoint_DisableDoorCollision("door");
};

void () Waypoint_Functions =
{
	switch (self.impulse)
	{
		case 15:
			Make_Special_Waypoint();
			break;
		case 10:
			Move_Waypoint();
			break;
		case 18:
			Remove_Waypoint ();
			break;
		case 21:
			Link_Waypoints ();
			break;
		case 20: 
			Dual_Link_Waypoints();
			break;
		case 22: 
			Auto_Link_Waypoints();
			break;
		case 101:
			Save_Waypoints();
			break;
		case 102:
			Load_Waypoints();
			break;
	}
	
	if(self.button8 && !(self.semi_actions & SEMIACTION_WAYPOINT))
	{
		self.semi_actions |= SEMIACTION_WAYPOINT;
		Dual_Link_Waypoints();
		waypoint_action = waypoint_action + 1;
	}
	if (self.button0 && !(self.semi_actions & SEMIACTION_WAYPOINT))
	{
		self.semi_actions |= SEMIACTION_WAYPOINT;
		Create_New_Waypoint();
		waypoint_action = waypoint_action + 1;
	}
	
	if (self.button7 && !(self.semi_actions & SEMIACTION_WAYPOINT))
	{
		self.semi_actions |= SEMIACTION_WAYPOINT;
		Select_Waypoint();
		waypoint_action = waypoint_action + 1;
	}
	
	if(self.button4 && !(self.semi_actions & SEMIACTION_WAYPOINT))
	{
		self.semi_actions |= SEMIACTION_WAYPOINT;
		waypoint_action = waypoint_action + 1;
		Move_Waypoint();
	}
	if(self.button6 && !(self.semi_actions & SEMIACTION_WAYPOINT))
	{
		self.semi_actions |= SEMIACTION_WAYPOINT;
		Remove_Waypoint ();
		waypoint_action = waypoint_action + 1;
	}
	if(self.button5 && !(self.semi_actions & SEMIACTION_WAYPOINT))
	{
		self.semi_actions |= SEMIACTION_WAYPOINT;
		Make_Special_Waypoint();
		waypoint_action = waypoint_action + 1;
	}
	
	if(!self.button0 && !self.button7 && !self.button4 && !self.button5 && !self.button6 && !self.button8)
	{
		self.semi_actions &= ~SEMIACTION_WAYPOINT;
	}
	
	self.impulse = 0;
};

void () Waypoint_Logic =
{
	if (waypoint_action > 20) {
		if (cvar("autosave_waypoint"))
			Save_Waypoints();
		waypoint_action = 0;
	}
		
	Waypoint_Functions();
};
