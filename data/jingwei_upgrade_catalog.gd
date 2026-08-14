class_name JingweiUpgradeCatalog
extends RefCounted

const ROUTE_STONE := &"stone"
const ROUTE_TIDE := &"tide"
const ROUTE_CALAMITY := &"calamity"

const ROUTES: Array[Dictionary] = [
	{
		"id": ROUTE_STONE,
		"name": "衔石执念",
		"category": "精卫路线 · 贯穿追猎",
		"description": "锁定同一目标叠加填海印，并以狭长贯穿清理后排；擅长站位与整线暴击。",
		"awakening_name": "衔石贯日",
	},
	{
		"id": ROUTE_TIDE,
		"name": "分海羽潮",
		"category": "精卫路线 · 多重羽潮",
		"description": "每轮发射多枚羽刃并逐步获得弹射，擅长清理成群敌人。",
		"awakening_name": "万羽填渊",
	},
	{
		"id": ROUTE_CALAMITY,
		"name": "四劫灵羽",
		"category": "精卫路线 · 元素轮转",
		"description": "羽刃按雷、霜、火、毒循环，利用状态扩散与交感造成连锁伤害。",
		"awakening_name": "四劫归墟",
	},
]

const CARDS: Dictionary = {
	ROUTE_STONE: [
		{"id": &"stone_edge", "name": "石锐穿骨", "levels": ["羽刃伤害 +15%", "羽刃伤害再 +15%", "对精英与首领伤害 +15%", "直接命中伤害再 +20%"]},
		{"id": &"stone_will", "name": "志在沧海", "levels": ["锁定范围 +15%", "飞行时间 +0.25 秒，转向 +20%", "锁定范围再 +15%", "目标离开范围后的维持时间由 1 秒提升至 2 秒"]},
		{"id": &"stone_giant", "name": "衔山巨羽", "levels": ["羽刃尺寸 +25%，伤害 +10%；贯穿伤害提升至 70%/55%", "尺寸再 +25%；贯穿宽度 58，最多额外命中 3 个目标", "每次命中产生 42 范围、30% 伤害的石屑冲击", "尺寸再 +25%；贯穿距离 420，最多额外命中 5 个目标，贯穿统一 70%，石屑提升至 60 范围、45% 伤害"]},
		{"id": &"stone_persistence", "name": "锲而不舍", "levels": ["填海印上限提升至 6 层", "上限 7 层；每第 4 次命中追加 60% 重击", "上限 8 层；重击 80% 并额外叠 1 层", "上限 9 层；重击 110%，印记持续时间 +1 秒"]},
	],
	ROUTE_TIDE: [
		{"id": &"tide_edge", "name": "羽锋并进", "levels": ["多重羽刃系数提升至 70%", "系数提升至 75%", "系数提升至 80%", "系数提升至 85%，首次命中满血敌人额外 +20%"]},
		{"id": &"tide_count", "name": "千羽分潮", "levels": ["每轮羽刃数量提升至 3", "数量提升至 4", "数量提升至 5", "每第 3 轮额外发射 2 枚羽刃"]},
		{"id": &"tide_bounce", "name": "回澜飞羽", "levels": ["命中后弹射 1 次，范围 160，伤害 55%", "弹射范围 200，伤害 65%", "最多弹射 2 次，第二次为前次 70%", "第二次为前次 85%；无新目标时可折返初始目标一次"]},
		{"id": &"tide_speed", "name": "疾风振羽", "levels": ["攻击间隔 -8%，飞行速度 +10%", "攻击间隔再 -8%，速度再 +10%", "击杀使下一轮攻击间隔额外 -20%", "攻击间隔再 -10%；触发加速的下一轮羽刃速度 +25%"]},
	],
	ROUTE_CALAMITY: [
		{"id": &"calamity_refine", "name": "灵羽淬法", "levels": ["雷链、霜减速、火毒伤害增强", "状态持续时间 +20%，雷链范围 145", "各元素效果再次增强", "持续时间再 +20%，雷链范围 180"]},
		{"id": &"calamity_spread", "name": "劫羽扩散", "levels": ["敌人死亡时向 169 范围扩散最长状态", "扩散范围 215，持续伤害保留 80%", "可同时扩散 2 种状态，范围 247", "首次传播的状态可再次传播一次"]},
		{"id": &"calamity_reaction", "name": "四相交感", "levels": ["两种元素触发小交感，冷却 1.5 秒", "交感伤害提高，冷却 1.25 秒", "三种元素触发大交感并复制状态", "大交感强化、范围提升，并校正下一枚羽刃元素"]},
		{"id": &"calamity_cycle", "name": "轮转无息", "levels": ["攻击间隔 -7%", "间隔再 -7%，每轮后雷羽多跳 1 次", "间隔再 -7%，毒羽额外叠 1 层", "间隔再 -8%，轮转完成后雷羽扩散上一元素"]},
	],
}

static func route_options() -> Array[Dictionary]:
	return ROUTES.duplicate(true)

static func route_data(route_id: StringName) -> Dictionary:
	for route in ROUTES:
		if route["id"] == route_id:
			return route
	return {}

static func cards_for(route_id: StringName) -> Array:
	return CARDS.get(route_id, [])

static func awakening_option(route_id: StringName) -> Dictionary:
	var route := route_data(route_id)
	var descriptions := {
		ROUTE_STONE: "暴击率 +15%，暴击伤害提升至 200%；每层填海印再加 3% 暴击率，满层下一羽整线必暴并消耗 3 层。",
		ROUTE_TIDE: "每 4 轮召来 2.4 秒羽潮：每 0.2 秒发射 3 枚、各造成 45% 当前单羽伤害。",
		ROUTE_CALAMITY: "每完成 2 次四劫轮转，第 8 羽直接化为归墟羽，同时施加四劫并触发爆发、雷链与结算。",
	}
	return {
		"id": StringName("awaken_%s" % route_id),
		"name": route.get("awakening_name", "路线觉醒"),
		"category": "精卫觉醒",
		"description": descriptions.get(route_id, "觉醒当前精卫路线。"),
		"kind": &"awakening",
		"route": route_id,
	}
