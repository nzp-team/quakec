/*
	server/tests/test_weapons.qc

	Weapon related unit tests.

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
float(float condition, string message) Test_Assert;
void(string message) Test_Skip;

//
//
// Weapon System
//
//

//
// Test_Weapons_Gewehr_MagazineSize()
// Asserts the Gewehr and it's Pack-A-Punched
// form have the correct magazine sizes.
// (https://github.com/nzp-team/nzportable/issues/1102)
//
void() Test_Weapons_Gewehr_MagazineSize =
{
    Test_Assert((getWeaponMag(W_GEWEHR) == 10), "Gewehr has incorrect magazine size!");
    Test_Assert((getWeaponMag(W_COMPRESSOR) == 12), "Upgraded Gewehr has incorrect magazine size!");
};

//
// Test_Weapons_DualWield_ReloadLowReserveRightLeft()
// Asserts if we are attempting to reload a Dual Wield
// weapon while the reserve is too small to fill both
// mags, that we do not give out more ammo than intended.
// This triggers the Right side first, then Left.
// (https://github.com/nzp-team/nzportable/issues/1096)
//
void() Test_Weapons_DualWield_ReloadLowReserveRightLeft =
{
    Weapon_RemoveWeapon(0);
    Weapon_GiveWeapon(W_BIATCH, 0, 0, 0);

    self.weapons[0].weapon_magazine = 3;
    self.weapons[0].weapon_magazine_left = 1;
    self.weapons[0].weapon_reserve = 7;

    W_Give_Ammo(S_RIGHT);
    W_Give_Ammo(S_LEFT);

    Test_Assert((self.weapons[0].weapon_magazine == 6), sprintf("Expected [6] for right magazine size, got [%d]!", self.weapons[0].weapon_magazine));
    Test_Assert((self.weapons[0].weapon_magazine_left == 5), sprintf("Expected [5] for left magazine size, got [%d]!", self.weapons[0].weapon_magazine_left));
    Test_Assert((self.weapons[0].weapon_reserve == 0), sprintf("Expected [0] for reserve size, got [%d]!", self.weapons[0].weapon_reserve));
};

//
// Test_Weapons_DualWield_ReloadLowReserveLeftRight()
// Asserts if we are attempting to reload a Dual Wield
// weapon while the reserve is too small to fill both
// mags, that we do not give out more ammo than intended.
// This triggers the Right side first, then Left.
// (https://github.com/nzp-team/nzportable/issues/1096)
//
void() Test_Weapons_DualWield_ReloadLowReserveLeftRight =
{
    Weapon_RemoveWeapon(0);
    Weapon_GiveWeapon(W_BIATCH, 0, 0, 0);

    self.weapons[0].weapon_magazine = 3;
    self.weapons[0].weapon_magazine_left = 1;
    self.weapons[0].weapon_reserve = 7;

    W_Give_Ammo(S_LEFT);
    W_Give_Ammo(S_RIGHT);

    Test_Assert((self.weapons[0].weapon_magazine == 5), sprintf("Expected [5] for right magazine size, got [%d]!", self.weapons[0].weapon_magazine));
    Test_Assert((self.weapons[0].weapon_magazine_left == 6), sprintf("Expected [6] for left magazine size, got [%d]!", self.weapons[0].weapon_magazine_left));
    Test_Assert((self.weapons[0].weapon_reserve == 0), sprintf("Expected [0] for reserve size, got [%d]!", self.weapons[0].weapon_reserve));
};

//
// Test_Weapons_BowieKnife_RemovedAfterRespawn()
// Asserts that upon respawning a client loses the
// Bowie Knife.
// (https://github.com/nzp-team/nzportable/issues/922)
//
void() Test_Weapons_BowieKnife_RemovedAfterRespawn =
{
    self.has_bowie_knife = true;
    PlayerSpawn();
    Test_Assert((self.has_bowie_knife == false), "Client still has Bowie Knife!");
};

void() Test_Weapons_BleedoutClearsInventory =
{
    float saved_player_count = player_count;
    player_count = 2;
    self.weapon = self.weapons[0].weapon_id = W_COLT;
    self.weapons[1].weapon_id = W_GEWEHR;
    self.weapons[2].weapon_id = W_RAY;
    self.weapons[2].weapon_reserve = 10;
    self.weapons[2].is_mulekick_weapon = true;
    self.downed = true;
    self.beingrevived = false;

    LastStand_KillPlayer(self);
    Test_Assert(self.is_spectator && !self.weapons[0].weapon_id && !self.weapons[1].weapon_id
        && !self.weapons[2].weapon_id, "Bleed-out must clear every weapon slot.");
    Test_Assert(!self.weapons[2].weapon_reserve && !self.weapons[2].is_mulekick_weapon,
        "Bleed-out must clear the old Mule Kick slot state.");

    PlayerSpawn();
    Test_Assert(!self.is_spectator && self.weapons[0].weapon_id && self.weapon == self.weapons[0].weapon_id
        && !self.weapons[1].weapon_id && !self.weapons[2].weapon_id, "Respawn must grant only the starting weapon.");
    player_count = saved_player_count;
};

//
// Test_Weapons_HoldTwoWeapons()
// Asserts we can hold more than just a single 
// weapon.
// (https://github.com/nzp-team/nzportable/issues/786)
//
void() Test_Weapons_HoldTwoWeapons =
{
    Weapon_GiveWeapon(W_COLT, 0, 0, 0);
    Weapon_GiveWeapon(W_GEWEHR, 0, 0, 0);

    Test_Assert((self.weapons[0].weapon_id != 0), "No weapon in slot zero!");
    Test_Assert((self.weapons[1].weapon_id != 0), "No weapon in slot one!");

    Weapon_RemoveWeapon(1);
};

void() Test_Weapons_HumanWallPurchase =
{
    entity saved_self = self;
    entity saved_other = other;
    float saved_compatibility = map_compatibility_mode;
    float saved_multiplier = game_modifiers.gameplay.global.all_items_cost_multiplier;
    map_compatibility_mode = MAP_COMPAT_BETA;
    game_modifiers.gameplay.global.all_items_cost_multiplier = 1;

    entity buyer = spawn();
    buyer.classname = "player";
    buyer.health = 100;
    buyer.points = 1000;
    buyer.weapon = buyer.weapons[0].weapon_id = W_COLT;

    entity wall = spawn();
    wall.weapon = W_GEWEHR;
    wall.cost = 600;
    wall.touch = WallWeapon_TouchTrigger;
    self = buyer;
    Test_SimulateUse(wall);

    Test_Assert(Weapon_PlayerHasWeapon(buyer, W_GEWEHR, false) && buyer.points == 400,
        "A human wall purchase must award the weapon and deduct its price.");

    remove(wall);
    remove(buyer);
    self = saved_self;
    other = saved_other;
    map_compatibility_mode = saved_compatibility;
    game_modifiers.gameplay.global.all_items_cost_multiplier = saved_multiplier;
};

//
// Test_Weapons_HoldThreeWeapons()
// Gives the client Mule Kick and asserts we can
// hold three weapons.
//
void() Test_Weapons_HoldThreeWeapons =
{
    GivePerk(P_MULE);

    Weapon_GiveWeapon(W_COLT, 0, 0, 0);
    Weapon_GiveWeapon(W_GEWEHR, 0, 0, 0);
    Weapon_GiveWeapon(W_KAR, 0, 0, 0);

    Test_Assert((self.weapons[0].weapon_id != 0), "No weapon in slot zero!");
    Test_Assert((self.weapons[1].weapon_id != 0), "No weapon in slot one!");
    Test_Assert((self.weapons[2].weapon_id != 0), "No weapon in slot two!");

    Weapon_RemoveWeapon(1);
    Weapon_RemoveWeapon(2);
    self.perks = 0;
};

//
// Test_Weapons_UpgradedSound()
// Validates certain weapons are set to not
// play an upgraded sound.
//
void() Test_Weapons_UpgradedSound =
{
    float weapon_list[] = { W_DG3, W_PORTER, W_FIW };

    for (float i = 0; i < weapon_list.length; i++) {
        Test_Assert((WepDef_DoesNotPlayUpgradedSound(weapon_list[i]) == true), sprintf("Weapon [%s] plays an upgraded sound!", GetWeaponName(weapon_list[i], -1)));
    }

	return false;
};

//
// Test_Weapons_RayGunClassification()
// Ensures every base and upgraded Ray Gun is in the same weapon family.
//
void() Test_Weapons_RayGunClassification =
{
	Test_Assert(WepDef_IsRayGun(W_RAY), "Ray Gun is not classified as a Ray Gun!");
	Test_Assert(WepDef_IsRayGun(W_PORTER), "Porter's X2 is not classified as a Ray Gun!");
	Test_Assert(WepDef_IsRayGun(W_RAYMK2), "Ray Gun Mark II is not classified as a Ray Gun!");
	Test_Assert(WepDef_IsRayGun(W_PORTERMK2), "Porter's Mark II is not classified as a Ray Gun!");
	Test_Assert(!WepDef_IsRayGun(W_COLT), "A non-Ray Gun is classified as a Ray Gun!");
};

//
// Test_Weapons_BurstCannotBeInterruptedBySwap()
// Ensures a weapon swap cannot replace the animation callback responsible for
// completing a burst and leave the player permanently action-locked.
// (https://github.com/nzp-team/nzportable/issues/1342)
//
void() Test_Weapons_BurstCannotBeInterruptedBySwap =
{
	float old_weapon1 = self.weapons[1].weapon_id;
	float old_burst_count = self.weapon_burst_count;
	float old_semi_actions = self.semi_actions;
	float old_switch_delay = self.switch_delay;
	float old_is_buying = self.isBuying;
	float old_downed = self.downed;

	self.weapons[1].weapon_id = W_COLT;
	self.weapon_burst_count = 2;
	self.semi_actions &= ~SEMIACTION_WEAPONSWAP;
	self.switch_delay = 0;
	self.isBuying = false;
	self.downed = false;

	W_PutOut();

	Test_Assert(!(self.semi_actions & SEMIACTION_WEAPONSWAP), "Weapon swap started during an active burst!");
	Test_Assert((self.weapon_burst_count == 2), "Weapon swap interrupted the active burst!");

	self.weapons[1].weapon_id = old_weapon1;
	self.weapon_burst_count = old_burst_count;
	self.semi_actions = old_semi_actions;
	self.switch_delay = old_switch_delay;
	self.isBuying = old_is_buying;
	self.downed = old_downed;
};

void() Test_Weapons_AutoSemiTrigger =
{
	entity old_self = self;
	float repeat_delay = 0.20;

	self = spawn();
	self.semi_actions = SEMIACTION_FIRE_RIGHT | SEMIACTION_FIRE_LEFT;
	self.fire_delay = time - repeat_delay + 0.01;
	self.fire_delay2 = time - repeat_delay - 0.01;
	Test_Assert(!WeaponCore_SemiTriggerReady(S_RIGHT), "Default semi-auto repeated without a trigger release!");

	self.auto_semiauto = true;
	Test_Assert(!WeaponCore_SemiTriggerReady(S_RIGHT), "Assisted shot ignored its extra repeat delay!");
	Test_Assert(WeaponCore_SemiTriggerReady(S_LEFT), "Left-hand repeat used the right-hand cooldown!");

	self.fire_delay = time - repeat_delay - 0.01;
	Test_Assert(WeaponCore_SemiTriggerReady(S_RIGHT), "Assisted trigger did not repeat after cooldown!");

	self.auto_semiauto_ready = time + 0.01;
	Test_Assert(!WeaponCore_SemiTriggerReady(S_RIGHT), "Burst repeat ignored its final shot cooldown!");

	self.auto_semiauto_ready = time - 0.01;
	Test_Assert(WeaponCore_SemiTriggerReady(S_RIGHT), "Completed burst cooldown blocked assisted repeat!");

	self.auto_semiauto_ready = time + 1;
	self.semi_actions &= ~SEMIACTION_FIRE_RIGHT;
	self.fire_delay = time;
	Test_Assert(WeaponCore_SemiTriggerReady(S_RIGHT), "Manual trigger release inherited the assisted repeat delay!");

	remove(self);
	self = old_self;
};

void() Test_Weapons_ADSToggle =
{
	entity old_self = self;

	self = spawn();
	self.weapon = W_COLT;
	self.impulse = 26;
	Impulse_Functions();
	Test_Assert(self.ads_release, "Impulse 26 did not toggle ADS on!");

	self.impulse = 26;
	Impulse_Functions();
	Test_Assert(!self.ads_release, "Impulse 26 did not toggle ADS off!");

	self.toggle_ads = true;
	self.button8 = true;
	WeaponCore_UpdateADSToggle();
	Test_Assert(self.ads_release, "First Aim press did not toggle ADS on!");

	WeaponCore_UpdateADSToggle();
	Test_Assert(self.ads_release, "Holding Aim repeatedly toggled ADS!");

	self.button8 = false;
	WeaponCore_UpdateADSToggle();
	Test_Assert(self.ads_release, "Releasing Aim cancelled toggled ADS!");

	self.button8 = true;
	WeaponCore_UpdateADSToggle();
	Test_Assert(!self.ads_release, "Second Aim press did not toggle ADS off!");

	self.button8 = false;
	WeaponCore_UpdateADSToggle();
	self.aim_hold = self.button8 = true;
	WeaponCore_UpdateADSToggle();
	Test_Assert(!self.ads_release, "Combined ADS/fire changed the separate ADS toggle!");

	self.ads_release = true;
	self.toggle_ads = false;
	WeaponCore_UpdateADSToggle();
	Test_Assert(!self.ads_release, "Disabling toggle ADS left it latched!");

	self.toggle_ads = true;
	self.aim_hold = self.button8 = false;
	self.weapon = W_BIATCH;
	WeaponCore_UpdateADSToggle();
	self.button8 = true;
	WeaponCore_UpdateADSToggle();
	Test_Assert(!self.has_ads_toggle && !self.ads_release, "ADS toggle latched akimbo secondary fire!");

	remove(self);
	self = old_self;
};

//
// Test_Weapons_BurstTriggerAndCrosshair()
// Ensures a weapon swap cannot replace the animation callback responsible for
// completing a burst and leave the player permanently action-locked.
// (https://github.com/nzp-team/nzportable/issues/1604)
//
void() Test_Weapons_BurstTriggerAndCrosshair =
{
	entity old_self = self;
	float weapon_list[] = { W_RAYMK2, W_PORTERMK2 };

	for (float i = 0; i < weapon_list.length; i++) {
		self = spawn();
		self.weapon = self.weapons[0].weapon_id = weapon_list[i];
		self.weapons[0].weapon_magazine = 6;
		self.origin = old_self.origin;
		self.view_ofs = old_self.view_ofs;
		self.stance = PLAYER_STANCE_STAND;

		W_Fire(S_RIGHT);
		Test_Assert((self.weapons[0].weapon_magazine == 5 && self.weapon_burst_count == 2), "Trigger pull did not start a burst!");
		Test_Assert(!self.grenade_delay, "Burst selected the grenade crosshair!");
		Test_Assert((self.throw_delay > time), "Burst did not block equipment use!");

		// Animation callbacks must finish the burst despite the trigger lock.
		W_Fire_Burst(S_RIGHT);
		W_Fire_Burst(S_RIGHT);
		Test_Assert((self.weapons[0].weapon_magazine == 3 && !self.weapon_burst_count), "Trigger lock prevented the burst from finishing!");
		Test_Assert(!self.grenade_delay, "Completed burst left the grenade crosshair selected!");
		Test_Assert(self.auto_semiauto_ready > time + 0.20, "Burst did not include its final shot cooldown in assisted repeat timing!");

		self.fire_delay = self.reload_delay = 0;
		W_Fire(S_RIGHT);
		Test_Assert((self.weapons[0].weapon_magazine == 3 && !self.weapon_burst_count), "Holding the trigger started another burst!");
		WeaponCore_FireButtonReleased();
		W_Fire(S_RIGHT);
		Test_Assert((self.weapons[0].weapon_magazine == 2 && self.weapon_burst_count == 2), "Releasing the trigger did not allow another burst!");

		entity projectile = find(world, classname, "projectile_raylaser");
		while (projectile != world) {
			entity next_projectile = find(projectile, classname, "projectile_raylaser");
			if (projectile.owner == self)
				remove(projectile);
			projectile = next_projectile;
		}
		remove(self);
	}

	self = old_self;
};

//
// Test_Weapons_StationarySprintPreservesReload()
// Ensures pressing sprint without horizontal movement leaves the reload intact.
// (https://github.com/nzp-team/nzportable/issues/1607)
//
void() Test_Weapons_StationarySprintPreservesReload =
{
	entity old_self = self;
	self = spawn();
	self.weapon = W_COLT;
	self.flags = FL_ONGROUND;
	self.sprintflag = true;
	self.reload_delay = time + 2;
	self.reload_delay2 = time + 3;
	self.weaponframe = 10;
	self.animend = ReturnWeaponModel;

	W_SprintStart();
	Test_Assert(!self.sprinting, "Stationary player started sprinting!");
	Test_Assert((self.reload_delay == time + 2 && self.reload_delay2 == time + 3), "Stationary sprint cancelled reload delays!");
	Test_Assert((self.weaponframe == 10 && self.animend == ReturnWeaponModel), "Stationary sprint replaced the reload animation!");

	self.velocity = '0 0 100';
	W_SprintStart();
	Test_Assert(!self.sprinting, "Vertical movement alone allowed sprinting!");
	Test_Assert((self.reload_delay == time + 2 && self.reload_delay2 == time + 3), "Vertical movement allowed sprint to cancel a reload!");

	self.velocity = '190 0 0';
	W_SprintStart();
	Test_Assert(self.sprinting, "Moving player could not start sprinting!");
	Test_Assert((self.reload_delay == 0 && self.reload_delay2 == 0), "Moving sprint did not cancel the reload!");

	remove(self);
	self = old_self;
};

//
// Test_MysteryBox_RayGunsAreMutuallyExclusive()
// Ensures a player carrying either Ray Gun variant cannot receive another.
//
void() Test_MysteryBox_RayGunsAreMutuallyExclusive =
{
	float old_weapon0 = self.weapons[0].weapon_id;
	float old_weapon1 = self.weapons[1].weapon_id;
	float old_weapon2 = self.weapons[2].weapon_id;

	self.weapons[0].weapon_id = W_RAY;
	self.weapons[1].weapon_id = W_NOWEP;
	self.weapons[2].weapon_id = W_NOWEP;
	Test_Assert(!MBOX_CanPlayerReceiveWeapon(self, W_RAYMK2), "Player with Ray Gun could receive Mark II!");

	self.weapons[0].weapon_id = W_NOWEP;
	self.weapons[2].weapon_id = W_PORTERMK2;
	Test_Assert(!MBOX_CanPlayerReceiveWeapon(self, W_RAY), "Player with upgraded Mark II could receive Ray Gun!");
	Test_Assert(MBOX_CanPlayerReceiveWeapon(self, W_COLT), "Ray Gun incorrectly blocked an unrelated weapon!");

	self.weapons[0].weapon_id = old_weapon0;
	self.weapons[1].weapon_id = old_weapon1;
	self.weapons[2].weapon_id = old_weapon2;
};

//
// Test_MysteryBox_MarkTwoIsOptIn()
// Ensures an omitted Mark II remains disabled for both MB2 list modes.
// (https://github.com/nzp-team/nzportable/issues/1348)
//
void() Test_MysteryBox_MarkTwoIsOptIn =
{
	Test_Assert(!MBOX_WeaponAllowedByDefault(true, W_RAYMK2), "Allow mode enabled an omitted Mark II!");
	Test_Assert(!MBOX_WeaponAllowedByDefault(false, W_RAYMK2), "Deny mode enabled an omitted Mark II!");
	Test_Assert(!MBOX_WeaponAllowedByDefault(true, W_STICKY) && !MBOX_WeaponAllowedByDefault(false, W_STICKY), "Omitting the sticky grenade must keep it out of the box");
	Test_Assert(MBOX_WeaponAllowedByDefault(false, W_COLT), "Deny mode failed to enable an omitted normal weapon!");
};

//
// Test_Weapons_ShotgunPenetration()
// Validates shotgun penetration is set
// correctly.
// (https://github.com/nzp-team/nzportable/issues/652)
//
void() Test_Weapons_ShotgunPenetration =
{
    float weapon_list[] = { W_DB, W_BORE, W_SAWNOFF, W_SNUFF, W_TRENCH, W_GUT };

    for (float i = 0; i < weapon_list.length; i++) {
        Test_Assert((getWeaponPenetration(weapon_list[i], 2) != 0), sprintf("Weapon [%s] not correctly penetrating!", GetWeaponName(weapon_list[i], -1)));
    }
};

//
// Test_Weapons_WunderWaffe_UpgradedReserve()
// Validates correct reserve ammo count for DG-3.
// (https://github.com/nzp-team/nzportable/issues/651)
//
void() Test_Weapons_WunderWaffe_UpgradedReserve =
{
    Test_Assert(getWeaponAmmo(W_DG3) == 30, "Incorrect reserve ammo!");
};

//
// Test_Weapons_FeverWallAmmoUsesRefillCost()
// Ensures Fever mode preserves a wall weapon's configured ammo refill cost
// instead of replacing it with the weapon purchase cost.
// (https://github.com/nzp-team/nzportable/issues/1323)
//
void() Test_Weapons_FeverWallAmmoUsesRefillCost =
{
    float ammo_cost = 500;
    float weapon_cost = 10000;

    Test_Assert(
        Gamemode_Festive_GetCostForWeaponAmmo(ammo_cost, weapon_cost, W_DB, false, 0) == ammo_cost,
        "Fever mode replaced the wall ammo refill cost with the weapon purchase cost!"
    );
};

//
// Test_Weapons_WunderWaffe_FireAtBarrel()
// Simulates firing the DG-2 at an explosive barrel
// and validates it does not count as a kill and
// does not award points.
// (https://github.com/nzp-team/nzportable/issues/584)
//
void() Test_Weapons_WunderWaffe_FireAtBarrel =
{
    Test_Skip("Skipped while facing odd traceline behavior");
#if 0
    float kills_pre = self.kills;
    float score_pre = self.points;

    makevectors(self.angles);

    entity barrel = spawn();
    entity old_self = self;
    self = barrel;
    setorigin(self, old_self.origin + (v_forward * 50) + '0 0 16');
    explosive_barrel();
    self = old_self;

    Weapon_GiveWeapon(W_TESLA, 0, 0, 0);
    W_FireTesla();

    float kills_post = self.kills;
    float score_post = self.points;

    Test_Assert((kills_pre == kills_post), "Explosive barrel counted as kill!");
    Test_Assert((score_pre == score_post), "Explosive barrel earned score!");
#endif
};

//
//
// Wall Weapons
//
//

//
// Test_WallWeapons_Message()
// Asserts a written message field gets removed
// from a buy_weapon()
//
void() Test_WallWeapons_Message =
{
    entity weapon = spawn();
    entity old_self = self;
    self = weapon;

    self.message = "test";

    buy_weapon();

    Test_Assert((self.message == ""), "Message field was not removed!");

    self = old_self;
    remove(weapon);
};

//
// Test_WallWeapons_ActivatesAllTargets()
// Validates that when a buy_weapon entity
// uses its targets, all 8 are activated.
// (https://github.com/nzp-team/nzportable/issues/961)
//
void() Test_WallWeapons_ActivatesAllTargets =
{
    float i;

    entity weapon = spawn();
    entity old_self = self;
    entity targets[8];

    for (i = 0; i < 8; i++) {
        targets[i] = spawn();
        targets[i].health = 2;
        targets[i].targetname = sprintf("test_target_%d", i);

        self = targets[i];
        game_counter();
    }

    self = weapon;
    self.target  = "test_target_0";
    self.target2 = "test_target_1";
    self.target3 = "test_target_2";
    self.target4 = "test_target_3";
    self.target5 = "test_target_4";
    self.target6 = "test_target_5";
    self.target7 = "test_target_6";
    self.target8 = "test_target_7";
    buy_weapon();
    SUB_UseTargets();

    for(i = 0; i < 8; i++) {
        Test_Assert((targets[i].frags == 1), sprintf("Target #%d did not increment!", i));
        remove(targets[i]);
    }

    self = old_self;
    remove(weapon);
};

//
// Test_Weapons_ReplacementClearsPendingReload()
// An empty weapon must not queue a reload on its replacement in Gun Game.
// (https://github.com/nzp-team/nzportable/issues/1421)
//
void() Test_Weapons_ReplacementClearsPendingReload =
{
	entity old_self = self;
	self = spawn();
	Weapon_GiveWeapon(W_BIATCH, 0, 0, 0);
	self.weapons[0].weapon_magazine = 0;
	self.weapons[0].weapon_magazine_left = 0;
	WeaponCore_CheckForReload();
	Test_Assert((self.weapon_autoreload_pending && self.weapon2_autoreload_pending), "Empty magazines did not queue reloads!");

	Weapon_GiveWeapon(W_KAR, 0, 0, 0);
	Weapon_RemoveWeapon(1);
	Test_Assert((self.weapon == W_KAR), "Replacement weapon was not equipped!");
	Test_Assert((!self.weapon_autoreload_pending && !self.weapon2_autoreload_pending), "Replacement inherited pending reloads!");

	// Also cover replacing the current weapon when all slots are occupied.
	Weapon_GiveWeapon(W_TRENCH, 0, 0, 0);
	self.weapon_autoreload_pending = self.weapon2_autoreload_pending = true;
	Weapon_GiveWeapon(W_COLT, 0, 0, 0);
	Test_Assert((!self.weapon_autoreload_pending && !self.weapon2_autoreload_pending), "Full inventory replacement inherited pending reloads!");

	remove(self);
	self = old_self;
};

//
// Test_Weapons_CyclingStaysWithWeapon()
// Switching weapons must preserve each weapon's pending bolt or pump action.
// (https://github.com/nzp-team/nzportable/issues/1070)
//
void() Test_Weapons_CyclingStaysWithWeapon =
{
	entity old_self = self;
	self = spawn();
	Weapon_GiveWeapon(W_KAR, 0, 0, 0);
	Weapon_GiveWeapon(W_TRENCH, 0, 0, 0);
	// Begin just after firing, before the pump animation has completed.
	self.weapons[0].weapon_magazine--;
	self.weapons[0].weapon_need_load = true;
	float magazine = self.weapons[0].weapon_magazine;

	Weapon_SwapWeapons(true);
	float frame = self.weaponframe;
	W_LoadAmmo();
	Test_Assert((self.weapon == W_KAR && !self.weapons[0].weapon_need_load), "Unfired rifle inherited the shotgun's pump action!");
	Test_Assert((self.weaponframe == frame), "Unfired rifle started cycling!");

	Weapon_SwapWeapons(true);
	Test_Assert((self.weapon == W_TRENCH && self.weapons[0].weapon_need_load), "Shotgun lost its pending pump action!");
	self.new_anim_stop = self.fire_delay = self.reload_delay = 0;
	W_Fire(S_RIGHT);
	Test_Assert((self.weapons[0].weapon_magazine == magazine), "Shotgun fired before pumping!");
	W_LoadAmmoDone();
	Test_Assert(!self.weapons[0].weapon_need_load, "Completed pump did not clear cycling state!");

	self.weapons[1].weapon_need_load = true;
	Weapon_RemoveWeapon(0);
	Test_Assert((self.weapons[0].weapon_id == W_KAR && self.weapons[0].weapon_need_load), "Inventory compaction lost cycling state!");
	Weapon_GiveWeapon(W_TRENCH, 0, 0, 0);
	Test_Assert(!self.weapons[0].weapon_need_load, "New weapon inherited cycling state!");

	remove(self);
	self = old_self;
};
