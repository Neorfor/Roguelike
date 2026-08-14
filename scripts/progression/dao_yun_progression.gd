class_name DaoYunProgression
extends Node

const Tuning = preload("res://data/combat_tuning.gd")

signal progress_changed(current: float, required: float, completed: int)
signal choice_requested(options: Array[Dictionary], meditation_number: int)
signal choice_closed
signal option_chosen(option: Dictionary, meditation_number: int)

var current_dao_yun := 0.0
var total_dao_yun := 0.0
var completed_meditations := 0
var thresholds_crossed := 0
var pending_choices := 0
var choice_active := false
var current_options: Array[Dictionary] = []
var choice_history: Array[StringName] = []
var option_provider: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_emit_progress()

func add_dao_yun(amount: float) -> void:
	if amount <= 0.0:
		return
	current_dao_yun += amount
	total_dao_yun += amount
	var requirement := requirement_for(thresholds_crossed)
	while current_dao_yun >= requirement:
		current_dao_yun -= requirement
		thresholds_crossed += 1
		pending_choices += 1
		requirement = requirement_for(thresholds_crossed)
	_emit_progress()
	if pending_choices > 0 and not choice_active:
		_open_next_choice()

func configure(provider: Node) -> void:
	option_provider = provider

func select_option(index: int) -> void:
	if not choice_active or index < 0 or index >= current_options.size():
		return
	var selected: Dictionary = current_options[index]
	choice_history.append(selected["id"] as StringName)
	if is_instance_valid(option_provider):
		option_provider.call("apply_option", selected)
	completed_meditations += 1
	option_chosen.emit(selected.duplicate(true), completed_meditations)
	pending_choices = maxi(pending_choices - 1, 0)
	choice_active = false
	current_options.clear()
	choice_closed.emit()
	_emit_progress()
	if pending_choices > 0:
		_open_next_choice()
	else:
		get_tree().paused = false

func requirement_for(completed_thresholds: int) -> float:
	if completed_thresholds < Tuning.DAO_YUN_REQUIREMENTS.size():
		return Tuning.DAO_YUN_REQUIREMENTS[completed_thresholds]
	return 270.0 + float(completed_thresholds - Tuning.DAO_YUN_REQUIREMENTS.size()) * 15.0

func _open_next_choice() -> void:
	if not is_instance_valid(option_provider):
		return
	choice_active = true
	current_options = option_provider.call("build_options", completed_meditations + 1)
	if current_options.is_empty():
		choice_active = false
		pending_choices = 0
		get_tree().paused = false
		_emit_progress()
		return
	get_tree().paused = true
	choice_requested.emit(current_options, completed_meditations + 1)

func _emit_progress() -> void:
	progress_changed.emit(current_dao_yun, requirement_for(thresholds_crossed), completed_meditations)
