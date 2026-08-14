class_name MeditationOverlay
extends CanvasLayer

signal option_selected(index: int)
signal route_selected(index: int)

@onready var buttons: Array[Button] = [%Option0, %Option1, %Option2]
var route_mode := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	for index in buttons.size():
		buttons[index].pressed.connect(_on_option_pressed.bind(index))

func show_options(options: Array[Dictionary], meditation_number: int) -> void:
	route_mode = false
	%Title.text = "悟道"
	%MeditationNumber.text = "第 %d 次悟道" % meditation_number
	%Notice.text = "选择后立即生效；已满级的卡牌不会再次出现。"
	_populate(options)

func show_route_options(options: Array[Dictionary]) -> void:
	route_mode = true
	%Title.text = "精卫 · 衔石羽"
	%MeditationNumber.text = "选择本局的核心路线"
	%Notice.text = "本阶段一局专精一条路线；开局选择不消耗道韵。"
	_populate(options)

func _populate(options: Array[Dictionary]) -> void:
	for index in buttons.size():
		var has_option := index < options.size()
		buttons[index].visible = has_option
		buttons[index].disabled = not has_option
		if not has_option:
			continue
		var option: Dictionary = options[index]
		buttons[index].text = "%s\n[%s]\n\n%s" % [
			option["name"],
			option["category"],
			option["description"],
		]
	visible = true
	buttons[0].grab_focus()

func hide_options() -> void:
	visible = false

func _on_option_pressed(index: int) -> void:
	if route_mode:
		route_selected.emit(index)
	else:
		option_selected.emit(index)
