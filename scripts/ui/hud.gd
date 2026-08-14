class_name BattleHud
extends CanvasLayer

const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")
const GeneralCatalog = preload("res://data/general_upgrade_catalog.gd")

signal restart_requested

@onready var health_bar: ProgressBar = %HealthBar
@onready var health_label: Label = %HealthLabel
@onready var dao_yun_bar: ProgressBar = %DaoYunBar
@onready var dao_yun_label: Label = %DaoYunLabel
@onready var kill_label: Label = %KillLabel
@onready var defeat_panel: Control = %DefeatPanel

func _ready() -> void:
	%RestartButton.pressed.connect(func() -> void: restart_requested.emit())
	defeat_panel.visible = false
	%BossPanel.visible = false
	%BossAnnouncement.visible = false

func set_health(current: float, maximum: float) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "生命  %d / %d" % [roundi(current), roundi(maximum)]

func set_kills(kills: int) -> void:
	kill_label.text = "击杀  %d" % kills

func set_dao_yun(current: float, required: float, completed: int) -> void:
	dao_yun_bar.max_value = required
	dao_yun_bar.value = current
	dao_yun_label.text = "道蕴  %d / %d    悟道 %d" % [floori(current), roundi(required), completed]

func set_jingwei_build(build: Node) -> void:
	if build.primary_route == &"":
		%BuildLabel.text = "精卫路线：尚未选择"
		return
	var route: Dictionary = Catalog.route_data(build.primary_route)
	var pieces: Array[String] = []
	for card_value in Catalog.cards_for(build.primary_route):
		var card := card_value as Dictionary
		var level: int = build.level(card["id"] as StringName)
		if level > 0:
			pieces.append("%s %d" % [card["name"], level])
	var suffix := ""
	if build.is_awakened():
		suffix = " · 已觉醒"
	elif build.awakening_eligible():
		suffix = " · 觉醒就绪（按F9悟道）"
	var upgrades := "暂无强化" if pieces.is_empty() else " / ".join(pieces)
	var general_pieces: Array[String] = []
	for card in GeneralCatalog.cards():
		var level: int = build.general_level(card["id"] as StringName)
		if level > 0:
			general_pieces.append("%s %d" % [card["name"], level])
	var general_text := "" if general_pieces.is_empty() else "\n通用：%s" % " / ".join(general_pieces)
	%BuildLabel.text = "%s%s\n%s%s" % [route.get("name", "精卫路线"), suffix, upgrades, general_text]

func set_enemy_density(active: int, target: int, cap: int, rate: float, edges: Array[int]) -> void:
	%DensityLabel.text = "敌群 %d / 目标 %d / 安全 %d    %.1f只/秒\n边缘候补 ↑%d →%d ↓%d ←%d" % [
		active, target, cap, rate, edges[0], edges[1], edges[2], edges[3]
	]

func set_combat_stats(summary: Dictionary, protection: StringName) -> void:
	var elapsed := float(summary.get("elapsed", 0.0))
	var minutes := floori(elapsed / 60.0)
	var seconds := floori(fmod(elapsed, 60.0))
	var state_names := {
		&"normal": "正常",
		&"surge": "清屏补场",
		&"low_health": "低生命保护",
		&"high_pressure": "高占用降速",
		&"full_pause": "满场暂停",
		&"boss": "首领阶段",
	}
	var awakening := float(summary.get("awakening_time", -1.0))
	var awakening_text := "未觉醒" if awakening < 0.0 else _format_time(awakening)
	%CombatStatsLabel.text = "时间 %02d:%02d  DPS %.1f（近5秒 %.1f）  保护：%s\n承伤 %.0f / %d次  觉醒 %s  峰值敌人 %d  最低FPS %.0f" % [
		minutes,
		seconds,
		float(summary.get("average_dps", 0.0)),
		float(summary.get("current_dps", 0.0)),
		state_names.get(protection, "正常"),
		float(summary.get("player_damage_taken", 0.0)),
		int(summary.get("player_hit_count", 0)),
		awakening_text,
		int(summary.get("peak_ordinary_enemies", 0)),
		float(summary.get("minimum_fps", 0.0)),
	]

func show_boss_announcement(seconds: float) -> void:
	%BossAnnouncement.text = "溺亡巨灵\n%.0f 秒后降临" % seconds
	%BossAnnouncement.visible = true
	%BossPanel.visible = true
	%BossHealthBar.max_value = 12000.0
	%BossHealthBar.value = 12000.0
	%BossHealthLabel.text = "溺亡巨灵  12000 / 12000 · 第一阶段"

func show_boss(maximum_health: float) -> void:
	%BossAnnouncement.visible = false
	%BossPanel.visible = true
	%BossHealthBar.max_value = maximum_health
	%BossHealthBar.value = maximum_health
	%BossHealthLabel.text = "溺亡巨灵  %d / %d · 第一阶段" % [roundi(maximum_health), roundi(maximum_health)]

func set_boss_health(current: float, maximum: float, phase: int, enraged: bool) -> void:
	%BossPanel.visible = true
	%BossHealthBar.max_value = maximum
	%BossHealthBar.value = current
	var phase_text := "第二阶段" if phase >= 2 else "第一阶段"
	var enrage_text := " · 狂暴" if enraged else ""
	%BossHealthLabel.text = "溺亡巨灵  %d / %d · %s%s" % [roundi(current), roundi(maximum), phase_text, enrage_text]

func show_defeat(kills: int, summary: Dictionary = {}) -> void:
	%EndTitle.text = "远征失败"
	%EndTitle.modulate = Color("f16b75")
	%DefeatStats.text = "本轮击杀：%d" % kills
	%RunStats.text = _format_run_summary(summary)
	defeat_panel.visible = true
	%RestartButton.grab_focus()

func show_victory(kills: int, elapsed_time: float, summary: Dictionary = {}) -> void:
	%BossPanel.visible = false
	%BossAnnouncement.visible = false
	%EndTitle.text = "巨灵沉寂 · 远征胜利"
	%EndTitle.modulate = Color("ffd477")
	var minutes := floori(elapsed_time / 60.0)
	var seconds := floori(fmod(elapsed_time, 60.0))
	%DefeatStats.text = "本轮击杀：%d\n用时：%02d:%02d" % [kills, minutes, seconds]
	%RunStats.text = _format_run_summary(summary)
	defeat_panel.visible = true
	%RestartButton.grab_focus()

func _format_run_summary(summary: Dictionary) -> String:
	if summary.is_empty():
		return ""
	var target_damage := summary.get("damage_by_target", {}) as Dictionary
	var awakening := float(summary.get("awakening_time", -1.0))
	return "总伤害 %.0f　平均DPS %.1f　10秒峰值 %.1f\n普通怪 %.0f　精英 %.0f　首领 %.0f\n承伤 %.0f（%d次）　最低生命 %.0f\n悟道 %d次　觉醒 %s\n峰值：普通怪 %d / 投射物 %d / 拾取物 %d / 召唤物 %d\n性能：最低FPS %.0f　平均FPS %.0f" % [
		float(summary.get("total_damage", 0.0)),
		float(summary.get("average_dps", 0.0)),
		float(summary.get("peak_ten_second_dps", 0.0)),
		float(target_damage.get("ordinary", 0.0)),
		float(target_damage.get("elite", 0.0)),
		float(target_damage.get("boss", 0.0)),
		float(summary.get("player_damage_taken", 0.0)),
		int(summary.get("player_hit_count", 0)),
		float(summary.get("minimum_health", 0.0)),
		int(summary.get("meditations", 0)),
		"未觉醒" if awakening < 0.0 else _format_time(awakening),
		int(summary.get("peak_ordinary_enemies", 0)),
		int(summary.get("peak_projectiles", 0)),
		int(summary.get("peak_pickups", 0)),
		int(summary.get("peak_boss_summons", 0)),
		float(summary.get("minimum_fps", 0.0)),
		float(summary.get("average_fps", 0.0)),
	]

func _format_time(value: float) -> String:
	return "%02d:%02d" % [floori(value / 60.0), floori(fmod(value, 60.0))]
