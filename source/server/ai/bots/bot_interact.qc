/*
	server/ai/bots/bot_interact.qc

	Crafting, inventory and shootable map objectives.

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

float(entity item) Bot_TaskPart =
{
	if (item.entity_removed)
		return 0;
	if (item.touch == Inventory_Touch)
		return item.inventory_index;
	if (item.classname != "trigger_interact" || item.target == "")
		return 0;
	entity grant = find(world, targetname, item.target);
	if (grant.classname == "target_inventory" && (grant.inventory_action == "" || grant.inventory_action == "give"))
		return grant.inventory_index;
	return 0;
};

float(entity item) Bot_ShootableTask =
{
	if (!item.takedamage)
		return false;
	return !item.entity_removed && item.solid != SOLID_NOT && item.th_die && item.target != "" &&
		(item.classname == "teddy_spawn" || (item.solid == SOLID_BSP && item.classname == "func_button"));
};

float(entity item) Bot_MayShootTask =
{
	return Bot_ShootableTask(item) && Weapon_FiresTraceshot(self.weapon) &&
		(item.classname != "func_button" || Damage_ElligibleWeaponForBrushDamage(FUNC_ALLOW_BULLET, item, self));
};

float(entity item) Bot_IsMapTask =
{
	if (item.touch == Craft_Touch)
		return true;
	if ((item.touch == Inventory_Touch || item.classname == "trigger_interact") && Bot_TaskPart(item))
		return true;
	return Bot_ShootableTask(item);
};

float(entity item, vector point) Bot_TaskVisible =
{
	traceline(self.origin + self.view_ofs, point, MOVE_HITMODEL, self);
	return trace_ent == item || trace_fraction == 1;
};

float(bot_state *bot, entity item, float distance) Bot_MapTaskValue =
{
	if (!bot->skill || rounds < 1 || (item == bot->avoided && time < bot->avoid_until))
		return 0;
	if (item.touch == Craft_Touch) {
		for (float r = 1; r <= inventory_recipe_count; r++)
			if (Craft_Available(item, self, r))
				return 3800;
		return 0;
	}
	float part = Bot_TaskPart(item);
	if (part) {
		if ((item.touch != Inventory_Touch && item.touch != trigger_interact_touch) ||
			part > inventory_part_count || inventory_parts[part].state ||
			self.points < floor(item.cost * game_modifiers.gameplay.global.all_items_cost_multiplier))
			return 0;
		if (inventory_parts[part].capacity > 0) {
			float carried = 0;
			for (float i = 1; i <= inventory_part_count; i++) {
				if (inventory_parts[i].state == INVENTORY_STATE_AVAILABLE &&
					inventory_parts[i].group == inventory_parts[part].group &&
					(inventory_parts[part].shared || inventory_parts[i].carrier == self))
					carried++;
			}
			if (carried >= inventory_parts[part].capacity)
				return 0;
		}
		for (float r = 1; r <= inventory_recipe_count; r++) {
			for (float i = 0; i < inventory_recipes[r].count; i++) {
				if (inventory_recipes[r].parts[i] == part)
					return inventory_parts[part].shared ? 2950 : 2150;
			}
		}
		return 0;
	}
	if (distance > (bot->skill == BOT_PRO ? 1600 : 400) || !Bot_Ammo() || !Bot_MayShootTask(item))
		return 0;
	if (!Bot_TaskVisible(item, Bot_Center(item)))
		return bot->skill == BOT_PRO && item.classname == "teddy_spawn" ? 1650 : 0;
	return bot->skill == BOT_PRO ? 2450 : 1750;
};

float(bot_state *bot, entity item) Bot_DoMapTask =
{
	vector point = Bot_Center(item);
	float distance = vlen(point - self.origin);
	if (bot->contact < 2 || !Bot_MapTaskValue(bot, item, distance))
		return false;
	if (Bot_ShootableTask(item)) {
		if (!Bot_TaskVisible(item, point) || distance > 800) {
			bot->action = "map interaction";
			Bot_Approach(bot, item, point);
			return true;
		}
		if ((Bot_RoundOneMelee(bot) && Remaining_Zombies > 0) || (bot->target && bot->contact < 4))
			return false;
		bot->action = "shoot object";
		if (!self.weapons[0].weapon_magazine && self.weapons[0].weapon_reserve) {
			self.button5 = true;
			return true;
		}
		if (Bot_Face(point, 55)) {
			makevectors(self.v_angle);
			vector eye = self.origin + self.view_ofs;
			traceline(eye, eye + v_forward * (distance + 64), MOVE_HITMODEL, self);
			self.button0 = trace_ent == item;
		}
		return true;
	}
	bot->action = "map interaction";
	if (item.touch == Craft_Touch && self.zoom)
		W_AimOut();
	vector lo = self.absmin - item.absmax;
	vector hi = item.absmin - self.absmax;
	if (lo_x > 0 || lo_y > 0 || lo_z > 0 || hi_x > 0 || hi_y > 0 || hi_z > 0) {
		Bot_Approach(bot, item, point);
		return true;
	}
	if (Bot_Face(point, 55)) {
		if (item.touch != Inventory_Touch && !PlayerIsLooking(self, item)) {
			Bot_Approach(bot, item, point);
			return true;
		}
		self.last_looked_ent = item;
		self.button7 = true;
	}
	return true;
};
