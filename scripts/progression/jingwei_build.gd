class_name JingweiBuild
extends Node

const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")
const GeneralCatalog = preload("res://data/general_upgrade_catalog.gd")

signal route_requested(options: Array[Dictionary])
signal route_selected(route_id: StringName)
signal build_changed

var active_routes: Array[StringName] = []
var primary_route: StringName = &""
var card_levels: Dictionary = {}
var general_levels: Dictionary = {}
var awakened: Dictionary = {}
var route_upgrade_count := 0
var awakening_wait := 0
var route_choice_active := false
var meditations_without_general_offer := 0
var consecutive_general_choices := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func begin_route_selection() -> void:
	if primary_route != &"":
		return
	route_choice_active = true
	get_tree().paused = true
	route_requested.emit(Catalog.route_options())

func select_route(index: int) -> void:
	var options := Catalog.route_options()
	if not route_choice_active or index < 0 or index >= options.size():
		return
	primary_route = options[index]["id"] as StringName
	active_routes.append(primary_route)
	route_choice_active = false
	get_tree().paused = false
	route_selected.emit(primary_route)
	build_changed.emit()

func level(card_id: StringName) -> int:
	return int(card_levels.get(card_id, 0))

func general_level(card_id: StringName) -> int:
	return int(general_levels.get(card_id, 0))

func is_awakened(route_id := primary_route) -> bool:
	return bool(awakened.get(route_id, false))

func distinct_card_count() -> int:
	var count := 0
	for card in Catalog.cards_for(primary_route):
		if level(card["id"] as StringName) > 0:
			count += 1
	return count

func awakening_eligible() -> bool:
	return (
		primary_route != &""
		and route_upgrade_count >= 8
		and distinct_card_count() >= 3
		and not is_awakened()
	)

func build_options(_meditation_number: int) -> Array[Dictionary]:
	var route_candidates: Array[Dictionary] = []
	for card_value in Catalog.cards_for(primary_route):
		var card := card_value as Dictionary
		var card_id := card["id"] as StringName
		var current_level := level(card_id)
		if current_level >= 4:
			continue
		var option := card.duplicate(true)
		option["kind"] = &"card"
		option["route"] = primary_route
		option["next_level"] = current_level + 1
		option["category"] = "路线强化 · %d/4" % (current_level + 1)
		option["description"] = (card["levels"] as Array)[current_level]
		route_candidates.append(option)
	route_candidates.shuffle()
	var result: Array[Dictionary] = []
	var awakening_option: Dictionary = {}
	if awakening_eligible():
		awakening_wait += 1
		var must_offer := awakening_wait >= 3 or route_candidates.size() < 2
		if must_offer or randf() < 0.34:
			awakening_option = Catalog.awakening_option(primary_route)
			result.append(awakening_option)
	var general_candidates := _general_candidates()
	var suppress_general := consecutive_general_choices >= 2
	var offer_general := false
	if not general_candidates.is_empty() and not suppress_general:
		offer_general = meditations_without_general_offer >= 2 or randf() < 0.75
	if offer_general:
		general_candidates.shuffle()
		result.append(general_candidates[0])
		meditations_without_general_offer = 0
	elif not general_candidates.is_empty():
		meditations_without_general_offer += 1
	for candidate in route_candidates:
		if result.size() >= 3:
			break
		result.append(candidate)
	result.shuffle()
	return result

func apply_option(option: Dictionary) -> void:
	var kind := option.get("kind", &"card") as StringName
	if kind == &"awakening":
		awakened[primary_route] = true
		awakening_wait = 0
		consecutive_general_choices = 0
	elif kind == &"general":
		var general_id := option["id"] as StringName
		general_levels[general_id] = mini(general_level(general_id) + 1, 4)
		consecutive_general_choices += 1
	else:
		var card_id := option["id"] as StringName
		card_levels[card_id] = mini(level(card_id) + 1, 4)
		route_upgrade_count += 1
		consecutive_general_choices = 0
	build_changed.emit()

func _general_candidates() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card in GeneralCatalog.cards():
		var card_id := card["id"] as StringName
		var current_level := general_level(card_id)
		if current_level >= 4:
			continue
		var option := card.duplicate(true)
		option["kind"] = &"general"
		option["next_level"] = current_level + 1
		option["category"] = "通用强化 · %d/4" % (current_level + 1)
		option["description"] = (card["levels"] as Array)[current_level]
		result.append(option)
	return result

func dao_yun_multiplier() -> float:
	return [1.0, 1.08, 1.16, 1.25, 1.35][general_level(&"general_dao")]

func pickup_radius_multiplier() -> float:
	return [1.0, 1.25, 1.55, 1.90, 2.30][general_level(&"general_pickup")]

func pickup_speed_multiplier() -> float:
	return 1.25 if general_level(&"general_pickup") >= 3 else 1.0

func movement_speed_multiplier() -> float:
	return [1.0, 1.05, 1.10, 1.16, 1.22][general_level(&"general_move")]

func attack_speed_multiplier() -> float:
	return [1.0, 1.05, 1.10, 1.15, 1.20][general_level(&"general_haste")]

func total_damage_multiplier(enemy_health_ratio := 0.0) -> float:
	var level_value := general_level(&"general_damage")
	var multiplier: float = [1.0, 1.06, 1.12, 1.18, 1.25][level_value]
	if level_value >= 4 and enemy_health_ratio > 0.80:
		multiplier *= 1.10
	return multiplier

func maximum_health_multiplier() -> float:
	return [1.0, 1.12, 1.24, 1.36, 1.50][general_level(&"general_health")]

func set_card_level_for_test(card_id: StringName, value: int) -> void:
	var previous := level(card_id)
	card_levels[card_id] = clampi(value, 0, 4)
	route_upgrade_count += int(card_levels[card_id]) - previous
	build_changed.emit()

func set_general_level_for_test(card_id: StringName, value: int) -> void:
	general_levels[card_id] = clampi(value, 0, 4)
	build_changed.emit()
