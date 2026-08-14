# 神烬：移魂录－阶段八完整灰盒原型

当前版本完成交接文档规定的阶段一至阶段八，并包含动态密度重构：

- 无限循环灰盒地面、玩家移动、生命、死亡与重开。
- 游魂与腐化兽追击、接触伤害、预警扑击和距离回收。
- 基础衔石羽自动锁敌、追踪、暴击、命中与伤害。
- 独立敌人、投射物和道蕴拾取物对象池。
- 游魂和腐化兽道蕴掉落，回收敌人不掉落。
- 90 像素拾取范围、420 像素/秒吸附和离屏 10 秒后的远距离追赶。
- 道蕴经验条、升级需求、溢出保留和多次悟道排队。
- 悟道三选一界面，以及选择期间全战斗暂停。
- 开局四边各生成 6 只敌人；战斗中缺口优先补足、四向均衡刷新，开局安全上限 80。
- 敌人使用持久接近偏移，减少全部怪物挤成一团沿玩家轨迹追赶的问题。
- 开局必选且不消耗道蕴的三条精卫路线：衔石执念、分海羽潮、四劫灵羽。
- 每条路线 4 张专属卡、每张 4 级，共 48 个路线升级等级。
- 8 次路线升级且覆盖至少 3 张卡后解锁觉醒，并在后续 3 次悟道内保底出现。
- 三路线觉醒：沧海可平、万羽填渊、四劫归墟。
- HUD 显示当前路线、已选强化等级与觉醒状态。
- 六张实装通用卡：纳蕴、摄物、御风、疾势、破军、锻体，每张最高 4 级。
- 每次悟道最多 1 张通用卡；连续两次未出现后的保底，以及连续选择两次后的路线卡保护。
- 敌人生成按分钟由 1.4 提高至 4.8 只/秒，安全上限由 80 逐步提高至 208。
- 四劫灵羽的死亡传染、大劫状态复制和归墟火毒复制范围统一扩大 30%。
- 最近 5 秒击杀速度会提高补怪速度；后期清屏会进入至少 8 只/秒的短时补场。
- 边缘候补独立于场内象限计数，并使用分散出生通道、远距离接近点和 16 个近战接触槽位。
- 第 3 分钟起普通敌人逐分钟获得生命、伤害和移动速度成长。
- 2:30 与 5:00 的沉骨妖精英事件、震地范围技能和 75 点道蕴精魄。
- 沉骨妖存活期间普通敌人常态刷新速度提高 20%，用于保持精英战群怪压力。
- 10:00 停止普通刷新，3 秒准备后登场的两阶段首领“溺亡巨灵”。
- 覆海掌、沉潮冲、溺魂涌、48 只召唤上限、150 秒狂暴和完整胜负重开流程。
- 低生命、高占用和满场三类动态生成保护。
- 实时战斗计时、DPS、承伤、觉醒、对象峰值和 FPS 统计。
- 胜负结算统计与 `artifacts/combat_stats/latest_run.json` 数据导出。

## 运行

使用 Godot 4 稳定版打开此目录并按 `F5`；或在项目目录执行：

```powershell
godot --path "E:\VB\game" --editor
godot --path "E:\VB\game"
```

自动化测试：

```powershell
godot --headless --path "E:\VB\game" --script res://tests/stage_one_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_two_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_three_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_three_point_five_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_four_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_five_and_density_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_six_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_seven_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/stage_eight_smoke.gd
godot --headless --path "E:\VB\game" --script res://tests/awakened_density_stress.gd
```

灰盒测试快捷键：`F9` 立即补足当前悟道所需道蕴；`F10` 将当前路线注入到觉醒资格（8 次升级、至少 3 张卡）；`F11` 将敌群时间推进 1 分钟。

当前尚未完成阶段九多局数值调优、正式美术或音效。

当前开发交接与下一阶段专项方案：

- 最新交接：`游戏项目开发交接文档（当前）.md`
- 灰盒全元素美术方案与代码衔接：`docs/灰盒全元素美术方案与代码衔接.md`
- 灰盒全元素音效方案与代码衔接：`docs/灰盒全元素音效方案与代码衔接.md`
- 阶段九已调整为贯穿后续美术、音效、关卡与性能制作的持续平衡工作，不再作为当前独立封闭阶段。

- 阶段一记录：`docs/阶段一验证记录.md`
- 阶段二标准：`docs/阶段二验证与试玩标准.md`
- 阶段三标准：`docs/阶段三验证与试玩标准.md`
- 阶段 3.5 与阶段四标准：`docs/阶段3.5与阶段四验证试玩标准.md`
- 动态密度与阶段五标准：`docs/动态密度与通用升级验证试玩标准.md`
- 阶段六标准：`docs/阶段六验证与试玩标准.md`
- 阶段七标准：`docs/阶段七验证与试玩标准.md`
- 阶段八标准：`docs/阶段八验证与试玩标准.md`
- 阶段四路线选择预览：`artifacts/stage_four_route_selection.png`
- 阶段四羽潮预览：`artifacts/stage_four_tide_preview.png`
- 通用卡预览：`artifacts/stage_five_general_card.png`
- 动态密度 HUD 预览：`artifacts/stage_five_density_hud.png`
