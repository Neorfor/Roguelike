class_name UpgradeCatalog
extends RefCounted

# These cards validate the stage-three candidate/UI pipeline only. They deliberately
# have no combat effects; real faction cards arrive in stage four and general cards in stage five.
const STAGE_THREE_OPTIONS := [
	{
		"id": &"test_feather_form",
		"name": "衔石研习",
		"category": "流派卡槽预留",
		"description": "记录一次专属卡选择；阶段三不改变羽刃数值。",
	},
	{
		"id": &"test_mobility",
		"name": "御风研习",
		"category": "通用卡槽预留",
		"description": "记录一次通用卡选择；阶段三不改变移动速度。",
	},
	{
		"id": &"test_collection",
		"name": "摄物研习",
		"category": "通用卡槽预留",
		"description": "记录一次拾取卡选择；阶段三不改变拾取范围。",
	},
	{
		"id": &"test_damage",
		"name": "破军研习",
		"category": "通用卡槽预留",
		"description": "记录一次伤害卡选择；阶段三不改变伤害。",
	},
	{
		"id": &"test_awaken",
		"name": "神意观想",
		"category": "觉醒卡槽预留",
		"description": "验证觉醒类别展示；本阶段不会触发觉醒。",
	},
	{
		"id": &"test_defense",
		"name": "锻体研习",
		"category": "通用卡槽预留",
		"description": "记录一次生存卡选择；阶段三不改变生命上限。",
	},
]

static func build_stage_three_options(meditation_number: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var start := posmod((meditation_number - 1) * 2, STAGE_THREE_OPTIONS.size())
	for offset in 3:
		var source: Dictionary = STAGE_THREE_OPTIONS[(start + offset) % STAGE_THREE_OPTIONS.size()]
		result.append(source.duplicate(true))
	return result

