class_name GeneralUpgradeCatalog
extends RefCounted

const CARDS: Array[Dictionary] = [
	{"id": &"general_dao", "name": "纳蕴", "levels": ["道蕴获取量 +8%", "累计提高至 +16%", "累计提高至 +25%", "累计提高至 +35%；精英额外掉落预留"]},
	{"id": &"general_pickup", "name": "摄物", "levels": ["拾取半径 +25%", "拾取半径累计 +55%", "累计 +90%，吸附速度 +25%", "累计 +130%，范围内拾取物持续吸附"]},
	{"id": &"general_move", "name": "御风", "levels": ["移动速度 +5%", "累计提高至 +10%", "累计提高至 +16%", "累计提高至 +22%；减速抗性预留"]},
	{"id": &"general_haste", "name": "疾势", "levels": ["攻击速度 +5%", "累计提高至 +10%", "累计提高至 +15%", "累计提高至 +20%；每 8 次攻击强化下一轮前摇"]},
	{"id": &"general_damage", "name": "破军", "levels": ["总伤害 +6%", "累计提高至 +12%", "累计提高至 +18%", "累计提高至 +25%；对高生命目标额外 +10%"]},
	{"id": &"general_health", "name": "锻体", "levels": ["最大生命 +12%，并回复增加值", "累计提高至 +24%，并回复增加值", "累计提高至 +36%，并回复增加值", "累计提高至 +50%；低生命治疗强化预留"]},
]

static func cards() -> Array[Dictionary]:
	return CARDS.duplicate(true)

static func card_data(card_id: StringName) -> Dictionary:
	for card in CARDS:
		if card["id"] == card_id:
			return card
	return {}

