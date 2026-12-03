class_name AdConfig
extends Resource
## Central AdMob configuration, per-placement Ad Unit IDs, and player-friendly
## frequency guardrails.
##
## Safety contract:
##   - Debug builds (OS.is_debug_build() == true) ALWAYS resolve to Google's
##     official Test Ad Unit IDs regardless of production IDs configured here,
##     preventing invalid-traffic policy violations during development.
##   - Release builds (OS.is_debug_build() == false) use the configured
##     production Ad Unit IDs unless force_test_ads is explicitly set to true.

const TEST_ANDROID_APP_ID := "ca-app-pub-3940256099942544~3347511713"
const TEST_ANDROID_REWARDED_ID := "ca-app-pub-3940256099942544/5224354917"
const TEST_ANDROID_INTERSTITIAL_ID := "ca-app-pub-3940256099942544/1033173712"

const TEST_IOS_APP_ID := "ca-app-pub-3940256099942544~1458002511"
const TEST_IOS_REWARDED_ID := "ca-app-pub-3940256099942544/1712485313"
const TEST_IOS_INTERSTITIAL_ID := "ca-app-pub-3940256099942544/4411468910"

const TEST_ACCOUNT_PREFIX := "ca-app-pub-3940256099942544"

const PLACEMENT_REWARDED_REMATCH := &"duel_rematch"
const PLACEMENT_REWARDED_RESPIN := &"wheel_respin"
const PLACEMENT_REWARDED_WARUNG := &"market_sale_bonus"
const PLACEMENT_REWARDED_CEPATCASH := &"market_fee_waiver"
const PLACEMENT_INTERSTITIAL_CLOSE_WARUNG := &"market_exit"
const PLACEMENT_INTERSTITIAL_DUEL_FINISH := &"result_exit"

@export var enabled: bool = true
## Set true temporarily if testing a --export-release build on a personal device
## without registering a test device ID below. Debug builds ALWAYS force test ads.
@export var force_test_ads: bool = false
## Optional AdMob test device IDs forwarded to RequestConfiguration so release
## QA builds on your own phone receive safe test ads.
@export var test_device_ids: PackedStringArray = PackedStringArray()

@export_group("Android Rewarded Ad Unit IDs")
@export var android_rewarded_rematch_unit_id: String = ""
@export var android_rewarded_respin_unit_id: String = ""
@export var android_rewarded_warung_unit_id: String = ""
@export var android_rewarded_cepatcash_unit_id: String = ""
@export var android_rewarded_unit_id: String = ""

@export_group("Android Interstitial Ad Unit IDs")
@export var android_interstitial_close_warung_unit_id: String = ""
@export var android_interstitial_duel_finish_unit_id: String = ""
@export var android_interstitial_unit_id: String = ""

@export_group("iOS Ad Unit IDs")
@export var ios_rewarded_unit_id: String = ""
@export var ios_interstitial_unit_id: String = ""

@export_group("Content Rating")
## Maximum ad content rating passed to Google Mobile Ads: "G", "PG", "T", "MA".
@export_enum("G", "PG", "T", "MA") var max_ad_content_rating: String = "PG"

@export_group("Interstitial Guardrails")
## Minimum seconds between two interstitial ads.
@export_range(30.0, 600.0, 5.0) var interstitial_cooldown_sec: float = 210.0
## Seconds after watching any rewarded ad during which interstitials are skipped.
@export_range(30.0, 600.0, 5.0) var interstitial_after_rewarded_grace_sec: float = 180.0
## Minimum cumulative play time before any interstitial can appear.
@export_range(0.0, 600.0, 10.0) var interstitial_min_play_time_sec: float = 180.0
## Minimum natural scene transitions before showing an interstitial.
@export_range(1, 10, 1) var interstitial_min_transitions: int = 2

@export_group("Rewarded Tuning")
## Fractional payout bonus applied to the next Warung sale after watching the
## Market rewarded ad (0.25 = +25%).
@export_range(0.05, 1.0, 0.05) var market_sale_bonus_rate: float = 0.25


func resolve_rewarded_unit_id(
	placement: StringName = &"",
	platform_name: String = OS.get_name(),
	is_debug: bool = OS.is_debug_build()
) -> String:
	var fallback := TEST_IOS_REWARDED_ID if platform_name == "iOS" else TEST_ANDROID_REWARDED_ID
	if is_debug or force_test_ads:
		return fallback
	if platform_name == "iOS":
		var ios_id := ios_rewarded_unit_id.strip_edges()
		return ios_id if not ios_id.is_empty() else fallback
	var per_placement := ""
	match placement:
		PLACEMENT_REWARDED_REMATCH:
			per_placement = android_rewarded_rematch_unit_id
		PLACEMENT_REWARDED_RESPIN:
			per_placement = android_rewarded_respin_unit_id
		PLACEMENT_REWARDED_WARUNG:
			per_placement = android_rewarded_warung_unit_id
		PLACEMENT_REWARDED_CEPATCASH:
			per_placement = android_rewarded_cepatcash_unit_id
	var chosen := per_placement.strip_edges()
	if chosen.is_empty():
		chosen = android_rewarded_unit_id.strip_edges()
	return chosen if not chosen.is_empty() else fallback


func resolve_interstitial_unit_id(
	placement: StringName = &"",
	platform_name: String = OS.get_name(),
	is_debug: bool = OS.is_debug_build()
) -> String:
	var fallback := TEST_IOS_INTERSTITIAL_ID if platform_name == "iOS" else TEST_ANDROID_INTERSTITIAL_ID
	if is_debug or force_test_ads:
		return fallback
	if platform_name == "iOS":
		var ios_id := ios_interstitial_unit_id.strip_edges()
		return ios_id if not ios_id.is_empty() else fallback
	var per_placement := ""
	match placement:
		PLACEMENT_INTERSTITIAL_CLOSE_WARUNG:
			per_placement = android_interstitial_close_warung_unit_id
		PLACEMENT_INTERSTITIAL_DUEL_FINISH:
			per_placement = android_interstitial_duel_finish_unit_id
	var chosen := per_placement.strip_edges()
	if chosen.is_empty():
		chosen = android_interstitial_unit_id.strip_edges()
	return chosen if not chosen.is_empty() else fallback


func is_using_test_ids(platform_name: String = OS.get_name(), is_debug: bool = OS.is_debug_build()) -> bool:
	var rewarded := resolve_rewarded_unit_id(PLACEMENT_REWARDED_REMATCH, platform_name, is_debug)
	var interstitial := resolve_interstitial_unit_id(PLACEMENT_INTERSTITIAL_CLOSE_WARUNG, platform_name, is_debug)
	return rewarded.begins_with(TEST_ACCOUNT_PREFIX) or interstitial.begins_with(TEST_ACCOUNT_PREFIX)
