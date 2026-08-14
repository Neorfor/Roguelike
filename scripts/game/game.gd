class_name GreyboxGame
extends Node2D

const FEATHER_SCENE := preload("res://scenes/combat/stone_feather.tscn")
const Tuning = preload("res://data/combat_tuning.gd")
const InputSetupType = preload("res://data/input_setup.gd")
const ScenePoolType = preload("res://scripts/core/scene_pool.gd")
const GroundManagerType = preload("res://scripts/world/ground_manager.gd")
const PlayerType = preload("res://scripts/actors/player.gd")
const EnemyBaseType = preload("res://scripts/actors/enemy_base.gd")
const EnemyManagerType = preload("res://scripts/combat/enemy_manager.gd")
const PickupManagerType = preload("res://scripts/pickups/pickup_manager.gd")
const DaoYunProgressionType = preload("res://scripts/progression/dao_yun_progression.gd")
const StoneFeatherType = preload("res://scripts/combat/stone_feather.gd")
const BattleHudType = preload("res://scripts/ui/hud.gd")
const MeditationOverlayType = preload("res://scripts/ui/meditation_overlay.gd")
const JingweiBuildType = preload("res://scripts/progression/jingwei_build.gd")
const FeatherSkillType = preload("res://scripts/combat/feather_skill.gd")
const CombatStatsType = preload("res://scripts/game/combat_stats.gd")
const JingweiCatalog = preload("res://data/jingwei_upgrade_catalog.gd")

@onready var ground: GroundManagerType = %Ground
@onready var player: PlayerType = %Player
@onready var enemy_manager: EnemyManagerType = %Enemies
@onready var pickup_manager: PickupManagerType = %Pickups
@onready var progression: DaoYunProgressionType = %DaoYunProgression
@onready var projectiles_root: Node2D = %Projectiles
@onready var hud: BattleHudType = %Hud
@onready var meditation_overlay: MeditationOverlayType = %MeditationOverlay
@onready var jingwei_build: JingweiBuildType = %JingweiBuild
@onready var feather_skill: FeatherSkillType = %FeatherSkill
@onready var combat_stats: CombatStatsType = %CombatStats

var kills := 0
var battle_running := true
var projectile_pool: ScenePoolType
var _density_hud_remaining := 0.0

func _ready() -> void:
	InputSetupType.configure()
	projectile_pool = ScenePoolType.new(FEATHER_SCENE, projectiles_root, 12)
	progression.configure(jingwei_build)
	feather_skill.configure(self, jingwei_build, projectile_pool)
	ground.configure(player)
	pickup_manager.configure(player)
	enemy_manager.configure(player)
	combat_stats.configure(self)
	enemy_manager.enemy_killed.connect(_on_enemy_killed)
	enemy_manager.boss_announced.connect(_on_boss_announced)
	enemy_manager.boss_spawned.connect(_on_boss_spawned)
	enemy_manager.boss_defeated.connect(_on_boss_defeated)
	pickup_manager.dao_yun_collected.connect(_on_dao_yun_collected)
	progression.progress_changed.connect(hud.set_dao_yun)
	progression.choice_requested.connect(meditation_overlay.show_options)
	progression.choice_closed.connect(meditation_overlay.hide_options)
	meditation_overlay.option_selected.connect(progression.select_option)
	meditation_overlay.route_selected.connect(jingwei_build.select_route)
	jingwei_build.route_requested.connect(meditation_overlay.show_route_options)
	jingwei_build.route_selected.connect(_on_route_selected)
	jingwei_build.build_changed.connect(_on_build_changed)
	player.health_changed.connect(hud.set_health)
	player.died.connect(_on_player_died)
	hud.restart_requested.connect(restart)
	hud.set_health(player.health, player.max_health)
	hud.set_kills(kills)
	hud.set_dao_yun(
		progression.current_dao_yun,
		progression.requirement_for(progression.thresholds_crossed),
		progression.completed_meditations
	)
	hud.set_jingwei_build(jingwei_build)
	_refresh_general_stats()
	jingwei_build.begin_route_selection.call_deferred()

func _physics_process(delta: float) -> void:
	_density_hud_remaining -= delta
	if _density_hud_remaining <= 0.0 and is_instance_valid(enemy_manager):
		_density_hud_remaining = 0.25
		hud.set_enemy_density(
			enemy_manager.active_enemies.size(),
			enemy_manager.current_target_enemy_count(),
			enemy_manager.current_enemy_cap(),
			enemy_manager.current_spawn_rate(),
			enemy_manager.edge_reserve_counts()
		)
		var boss := enemy_manager.active_boss()
		if is_instance_valid(boss):
			hud.set_boss_health(boss.health, boss.max_health, int(boss.phase), bool(boss.enraged))
		hud.set_combat_stats(combat_stats.live_summary(), enemy_manager.density_protection_state())

func _unhandled_input(event: InputEvent) -> void:
	if not battle_running and event.is_pressed() and not event.is_echo():
		if event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_R]:
			restart()
	if (
		battle_running
		and event is InputEventKey
		and event.is_pressed()
		and not event.is_echo()
		and not progression.choice_active
		and not jingwei_build.route_choice_active
	):
		if _event_matches_key(event, KEY_F9) or _event_matches_key(event, KEY_9):
			var required := progression.requirement_for(progression.thresholds_crossed)
			progression.add_dao_yun(maxf(required - progression.current_dao_yun, 0.0))
		elif _event_matches_key(event, KEY_F10) or _event_matches_key(event, KEY_0):
			_grant_awakening_eligibility_for_test()
		elif _event_matches_key(event, KEY_F11):
			enemy_manager.elapsed_time = minf(enemy_manager.elapsed_time + 60.0, Tuning.BOSS_START_TIME)

func _event_matches_key(event: InputEventKey, expected: Key) -> bool:
	return event.keycode == expected or event.physical_keycode == expected

func get_nearest_enemy(origin: Vector2, maximum_range: float) -> EnemyBaseType:
	return enemy_manager.get_nearest_enemy(origin, maximum_range)

func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _fire_feather() -> void:
	feather_skill.fire_round()

func _on_route_selected(_route_id: StringName) -> void:
	meditation_overlay.hide_options()
	feather_skill.enabled = true

func _on_build_changed() -> void:
	hud.set_jingwei_build(jingwei_build)
	_refresh_general_stats()

func _refresh_general_stats() -> void:
	player.apply_general_stats(
		jingwei_build.movement_speed_multiplier(),
		jingwei_build.pickup_radius_multiplier(),
		jingwei_build.pickup_speed_multiplier(),
		jingwei_build.maximum_health_multiplier()
	)

func _grant_awakening_eligibility_for_test() -> void:
	var cards: Array = JingweiCatalog.cards_for(jingwei_build.primary_route)
	var target_levels := [4, 3, 1]
	for index in target_levels.size():
		var card := cards[index] as Dictionary
		var card_id := card["id"] as StringName
		jingwei_build.set_card_level_for_test(card_id, maxi(jingwei_build.level(card_id), target_levels[index]))
	# F10 的用途是测试觉醒，因此下一次 F9 必须稳定出现觉醒，不能再受随机概率影响。
	jingwei_build.awakening_wait = maxi(jingwei_build.awakening_wait, 2)
	jingwei_build.build_changed.emit()

func _on_enemy_killed(kind: StringName, death_position: Vector2, drops_rewards: bool = true) -> void:
	kills += 1
	hud.set_kills(kills)
	if not drops_rewards:
		return
	var dao_yun_value := Tuning.BONE_DEMON_ESSENCE_VALUE if kind == &"bone_demon" else Tuning.DAO_YUN_DUST_VALUE
	pickup_manager.spawn_dao_yun(death_position, dao_yun_value)
	if kind == &"corrupted_beast" and _should_drop_beast_bonus():
		var offset := Vector2.from_angle(randf_range(0.0, TAU)) * 14.0
		pickup_manager.spawn_dao_yun(death_position + offset, Tuning.DAO_YUN_DUST_VALUE)

func _on_dao_yun_collected(value: float) -> void:
	progression.add_dao_yun(value * jingwei_build.dao_yun_multiplier())

func _should_drop_beast_bonus() -> bool:
	return randf() < Tuning.CORRUPTED_BEAST_BONUS_DUST_CHANCE

func _on_feather_released(feather: StoneFeatherType) -> void:
	projectile_pool.release(feather)

func _on_player_died() -> void:
	battle_running = false
	var summary: Dictionary = combat_stats.finalize_run(false)
	enemy_manager.stop()
	pickup_manager.stop()
	for feather in projectiles_root.get_children():
		feather.set_physics_process(false)
	hud.show_defeat(kills, summary)

func _on_boss_announced() -> void:
	pickup_manager.consolidate_low_value_pickups_near_player()
	hud.show_boss_announcement(Tuning.BOSS_PREPARE_TIME)

func _on_boss_spawned(boss: EnemyBaseType) -> void:
	hud.show_boss(boss.max_health)

func _on_boss_defeated() -> void:
	battle_running = false
	var summary: Dictionary = combat_stats.finalize_run(true)
	enemy_manager.stop()
	pickup_manager.stop()
	for feather in projectiles_root.get_children():
		feather.set_physics_process(false)
	hud.show_victory(kills, enemy_manager.elapsed_time, summary)
