# 腱鞘炎情侣日记 · T1 手写开发指南

> Wristful Days / Time & Character  
> 版本：v0.1.2 · 2026-12-03  
> 适用仓库：<https://github.com/kono3bpencil4301/Wristful_Days>  
> 归档位置：`docs/tech/T1_Time_and_Character_Guide.md`
> 使用方式：主创手写代码；AI 用于原理讲解、接口讨论、审查与调试。本文不提供核心算法的完整答案。

## 0. 阅读指南与设计决策

先读仓库的 `AGENTS.md`、`docs/GDD.md`、`docs/ARCHITECTURE.md`、`docs/DECISIONS.md`、`docs/ROADMAP.md` 和 `docs/design/` 中的三个现有模块摘要。本文描述 T1 目标；当前实际实现与未完成验收见本文末尾状态记录，不应把原型建议当作已确认设计。

标记约定：**[确认]** 是主创明确指定的需求；**[建议]** 是可调整的原型实现；**[待定]** 不得冒充正式设定。若旧 GDD 与最新明确选择不一致，先在 `DECISIONS.md` 记录变更，再同步修改相关文档；不要重写无关章节。

| 项目 | 规则 | 状态 |
|---|---|---|
| 引擎、语言 | Godot 4.x、强类型 GDScript | 引擎确认，具体小版本待验证 |
| 开发方式 | 自己实现核心逻辑；指南仅给接口与骨架 | 确认 |
| 游戏日历 | 2018-01-01 00:00 至 2019-01-01 00:00（终止边界） | 确认 |
| 逻辑步长 | 5 游戏分钟 / Tick | 确认，替代旧 GDD 中 30 分钟建议 |
| 默认现实流速 | 现实 2 秒 = 游戏 5 分钟，1× | 确认，替代先前的 1 秒 = 1 分钟 |
| 运行模式 | 手动行动与自动日程并存；两人共享时间、并行行动 | 确认 |
| 倍速 | 暂停、1×、2×、4×、8×；额外测试快进可用 | 建议，具体档位可调整 |
| 睡眠快进 | 双方同时处于睡眠行动时高速推进，保留全部 Tick 结算 | 确认方向；倍率、唤醒规则为建议 |
| 人格 | 日常生活导向的基础属性 + 独立 Traits | 确认方向；具体属性与预算待定 |
| AI | Utility AI 负责自主决策，FSM 负责执行 | 确认 |
| 验收方式 | 每个模块有可视化实验场景和对应逻辑测试 | 确认 |
| 主角 | 固定姓名、外貌；暂用 `streamer` / `artist` ID | 确认，正式人设待定 |

### 0.1 时间换算与游玩时长

5 分钟是**模拟步长**，2 秒是 **1× 的现实 Tick 间隔**，两者必须分开存放。一次 Tick 中，两人各自完成 5 分钟的行动进度，但全局时钟只前进一次。

- 一天：1440 游戏分钟 = 288 Tick。
- 2018 年：525600 游戏分钟 = 105120 Tick。
- 1× 下游戏一小时 = 24 秒；一天 = 576 秒（9 分 36 秒）。

| 速度 | 现实秒 / Tick | 现实时间 / 游戏日 | 不停顿跑完整年 |
|---|---:|---:|---:|
| 1× | 2 | 9分36秒 | 58小时24分 |
| 2× | 1 | 4分48秒 | 29小时12分 |
| 4× | 0.5 | 2分24秒 | 14小时36分 |
| 8× | 0.25 | 1分12秒 | 7小时18分 |

以上是纯模拟运行时间，不包括暂停、剧情、装修和小游戏。此前 30～45 小时单周目是待验证目标：在当前 1× 流速下，仅模拟全年就超过目标。因此双方睡眠自动高速推进已纳入 T1，另外预留跳到下一事件与可复用日程（正式 UX 后续验证），不能靠不可跳过的等待填充时长。无头测试应直接调用 Tick，不等待现实 2 秒。

### 0.2 睡眠压缩后的理论时长

假设两人每天有 8 小时完全重叠的睡眠，其余 16 小时始终以 1× 运行：

| 睡眠处理 | 每天现实用时 | 全年纯模拟用时 |
|---|---:|---:|
| 睡眠仍按 1× | 9分36秒 | 58小时24分 |
| 睡眠自动 32×（原型建议） | 6分30秒 | 39小时32分30秒 |
| 睡眠近乎瞬时跳过（理论下限） | 6分24秒 | 38小时56分 |

实际重叠睡眠少于 8 小时时，压缩效果相应减小；剧情、小游戏、暂停等额外耗时仍需计入。若希望进一步缩短周目，可在清醒时段使用手动倍速。睡眠高速推进不是直接设置时钟，具体实现见 T1.7.3。

## 1. T1 的交付物和边界

**最终成果**：一台与画面解耦的双角色模拟引擎，能够在调试界面安排工作、休息、睡觉、吃饭和共同活动，自动执行日程、协调资源、双方睡眠时自动高速推进并在 2018 年结束时停止。全年可用固定种子重演。T1 不要求赚钱、真正的直播游戏、约稿订单、家具寻路、剧情插件、宠物、完整医疗或正式美术。

T1 的直播、绘画仅为占位行动；疲劳变化属于原型游戏数值，不是医学模型。难度的职业参数只预留数据接口，不实现 T3 职业或经济系统。正式存档、MOD 和 Steam 接口不在 T1 验收范围；只要求可测试的状态快照，并为将来的持久化留出边界。

### 1.1 依赖路线

```mermaid
flowchart TD
  A[T1.0 环境和测试脚手架] --> B[T1.1 GameClock]
  A --> C[T1.2 Character Model]
  C --> D[T1.3 PERSONA / Traits]
  B --> E[T1.4 Action FSM]
  C --> E
  E --> F[T1.5 Scheduler / Resource]
  D --> G[T1.6 Utility AI]
  F --> G
  G --> H[T1.7 Simulation Engine]
  H --> I[T1.8 Debug UI]
  I --> J[T1.9 集成和全年测试]
```

每个模块先单独写逻辑，再写对应的实验场景，测试通过才进入下一步。T1.7 才把真实时间、命令、调度、AI、事件统一起来；早期实验场景可以用按钮手动驱动纯逻辑对象，不要为每个实验重复写一套生产系统。

### 1.2 预计文件布局

沿用现有 `game/` 为 Godot 根目录的约定；下列是建议新增文件，不是仓库现状。按实际需求逐步创建，不必预先生成大量空脚本。

```text
Wristful_Days/
├── docs/
│   └── development/T1_Time_and_Character_Guide.md
├── game/
│   ├── core/
│   │   ├── clock/game_clock.gd
│   │   ├── state/character_def.gd
│   │   ├── state/character_state.gd
│   │   ├── state/persona_build.gd
│   │   ├── state/simulation_snapshot.gd
│   │   ├── commands/sim_command.gd
│   │   ├── events/sim_event.gd
│   │   └── simulation/
│   │       ├── action_def.gd
│   │       ├── action_instance.gd
│   │       ├── action_executor.gd
│   │       ├── schedule_entry.gd
│   │       ├── action_scheduler.gd
│   │       ├── resource_reservations.gd
│   │       ├── utility_ai.gd
│   │       ├── simulation_engine.gd
│   │       └── simulation_controller.gd
│   ├── data/definitions/         # 属性、traits、行动的 .tres 或内置定义
│   ├── scenes/bootstrap/         # 保留现有启动场景
│   ├── scenes/labs/              # 逐阶段新增实验场景
│   ├── ui/management/            # T1.8 整合界面
│   └── tests/                   # smoke_test.gd、test_runner.gd 和测试模块
└── tools/test.ps1                # 扩展现有测试入口
```

`class_name` 类型用 PascalCase，文件、函数、变量用 snake_case，业务 ID 稳定。路径可随实际实现调整，但不要改变 `res://` 的项目根语义。建议先用 Resource 管理可信的内置配置；运行时状态用 RefCounted。不要直接修改共享 Resource 或从外部 MOD 加载任意可执行资源。

## 2. T1.0 · 环境、GDScript 与测试脚手架

**目标**：T0 具备可复现的启动和测试结果，并准备可反复使用的实验场景。

仓库此前的 `DEVELOPMENT.md` 记录了 Godot 4.7.2 .NET 版三项无头检查通过，Standard 版和图形操作仍待验证。本指南未独立执行 Godot，也不假定本机已经安装 Standard。GDScript 可以先在 .NET 版运行，但不能把这一结果冒充 Standard 验收。核实本地版本与 `project.godot` 的 feature 标记，不要无故升级或降级。

在仓库根目录 PowerShell（路径替换为本机实际路径）：

```powershell
$env:GODOT_BIN = 'C:\path\to\godot_console.exe'
& $env:GODOT_BIN --version
& $env:GODOT_BIN --headless --path game --editor --import
& $env:GODOT_BIN --headless --path game --quit-after 5
.\tools\test.ps1
& $env:GODOT_BIN --path game
```

手动检查主窗口、中文显示、退出按钮；保留启动场景节点结构，若修改现有 smoke test 的约定路径要同步测试。为之后各阶段设置一个实验入口，可以是启动页上的 Labs 按钮及简单列表，或直接从编辑器运行独立实验场景。先做一个能显示文字、按钮和日志的空白实验页。

### GDScript 与 C++ 对照速查

| 概念 | GDScript 对应 | 注意 |
|---|---|---|
| 类与实例 | `class_name Foo`、`Foo.new()` | Godot 全局类名不可重复 |
| 构造 | `_init()` | 初始化不可省略的业务字段 |
| 引用对象 | `RefCounted` | 不加入场景树；避免循环引用 |
| 配置资产 | `Resource`、`@export` | 多对象可能引用同一配置 |
| 场景对象 | `Node` / `Control` | `_ready()`、`_process(delta)` 属于表现或驱动层 |
| 回调 | `signal`、`Callable` | 信号是观察者通知，不是任意修改状态的许可 |
| 容器 | `Array[Type]`、`Dictionary` | 引用语义；快照要深度复制实际数据 |
| 枚举 | `enum` | 用作有限状态，而非任意字符串 |
| 浮点/整数 | `float`、`int` | 业务时间用整数；现实时间累积用浮点 |

### 测试脚手架练习

沿用仓库已有的 `SceneTree` 无头脚本风格。新建 `tests/t1_runner.gd`；自己实现 `expect_equal(actual, expected, message)` 与失败计数。不要单靠 `assert()`（发布构建可能不执行）。所有失败应产生非零退出码；结束时打印各模块通过/失败计数，避免把引擎报错后仍然退出 0 当成通过。

```gdscript
extends SceneTree

var _failures: int = 0

func _initialize() -> void:
    # TODO: 调用已实现的模块测试
    # TODO: 输出摘要并根据失败数退出
    pass
```

测试命令（脚本创建后才可运行）：

```powershell
& $env:GODOT_BIN --headless --path game --script res://tests/test_runner.gd
```

**设计模式：测试接缝（Test Seam）与依赖隔离。** 先建立可替换的输入和可观察的结果，后续测试无需加载整套场景。它不是 GoF 模式，而是一项可测试性技术。

**验收**：现有测试可复现；图形验收如实记录；空实验页可运行；故意让新测试失败，确认退出码非零，再恢复正常。提交建议：`chore: prepare T1 labs and test runner`。

## 3. T1.1 · GameClock：游戏时钟

### 3.1 原理

游戏日期只是累计分钟数的投影。存储一个整数 `_elapsed_minutes`，而不是五组可能互相矛盾的时间字段。2018 是平年；1 月 1 日是星期一。逻辑时钟每次只推进 5 分钟，跨年后钳制到 525600 并拒绝再次推进。`day_index` 从 0 开始；`weekday` 约定 0=周一、6=周日；到终点时 `day_index=365`，日期为 2019-01-01 周二。

在这个阶段，GameClock 不感知现实时间、不含 `_process()`，也不直接触发结算。UI 按钮调用一次步进来验证日期。日期查询建议用月份天数数组自己完成，以练习整数除法与取模；也可将 Godot 的日期转换作为测试对照而不是唯一实现。

### 3.2 类接口与骨架

`game/core/clock/game_clock.gd`

```gdscript
class_name GameClock
extends RefCounted

const TICK_MINUTES: int = 5
const MINUTES_PER_DAY: int = 1440
const END_MINUTE: int = 525600
const DAYS_IN_MONTH: Array[int] = [31,28,31,30,31,30,31,31,30,31,30,31]

var _elapsed_minutes: int = 0

func advance_tick() -> bool:
    # TODO: 成功推进一个 Tick 返回 true；到终点返回 false
    return false

func get_elapsed_minutes() -> int:
    return _elapsed_minutes

func get_day_index() -> int:
    # TODO
    return 0

func get_calendar() -> Dictionary:
    # TODO: year, month, day, hour, minute, weekday
    return {}

func is_finished() -> bool:
    # TODO
    return false
```

可额外提供 `get_hour()`、`get_minute()` 等只读查询。测试跳到某边界时使用循环推进或受校验的测试构造器，不要让正式 UI 随意赋值。跨年后的日期必须单独处理，不可从月份数组越界查找。

### 3.3 独立练习

1. 推导天数、时、分、星期的公式；验证整除警告和显式转换。
2. 用月份天数逐月扣减计算日期。处理终点 2019-01-01。
3. 实现步进和终止保护；不添加与系统时钟相关的调用。
4. 写测试覆盖首 Tick、午夜、月末、年末和结束后拒绝前进。
5. 制作 `lab_clock.tscn`：日期、星期、累计分钟数、年度进度、+1 Tick、+1小时（12 Tick）、+1天（288 Tick）、重置实验。按钮执行循环，不绕过模拟边界。

| 累计游戏分钟 | 预期 |
|---:|---|
| 0 | 2018-01-01 00:00 周一 |
| 5 | 2018-01-01 00:05 |
| 1435 | 2018-01-01 23:55 |
| 1440 | 2018-01-02 00:00 周二 |
| 44640 | 2018-02-01 00:00 |
| 84960 | 2018-03-01 00:00 |
| 524160 | 2018-12-31 00:00 |
| 525595 | 2018-12-31 23:55 |
| 525600 | 2019-01-01 00:00 周二，finished=true |

**设计模式：值对象（Value Object）思想。** 日历结果是由时钟推导出来的值，不是第二个可变时钟。单一事实来源（SSOT）可避免多个系统各自维护日期。此阶段不要为了 Singleton 而把时钟做成 Autoload；测试需要多个独立时钟。

**验收**：105120 次步进刚好结束；额外调用不改变时间；实验 UI 与测试一致。提交：`feat: implement deterministic 2018 game clock`。

## 4. T1.2 · Character Model：角色数据与状态

### 4.1 原理

两位角色使用同一套类、不同的定义和实例，而不是复制 `MaleCharacter` 与 `FemaleCharacter` 两套逻辑。身份是静态定义，精力等是运行时状态。职业技能与声誉暂留给 T3，慢性损伤留给 T7；T1 只处理基础需求和手腕疲劳。

| 字段 | 类型/建议范围 | 语义 |
|---|---|---|
| `actor_id` | StringName | `streamer` 或 `artist` |
| `energy` | float, 0..100 | 越高越有精力 |
| `hunger` | float, 0..100 | 越高越饥饿 |
| `mood` | float, 0..100 | 越高心情越好 |
| `wrist_fatigue` | float, 0..100 | 越高越疲劳 |

建议初始示例为 energy=80、hunger=20、mood=70、wrist_fatigue=0；只用于实验，后续由开局构筑和难度决定。所有变化集中通过状态接口校验并钳制，不能每个 UI 自己修改变量。可考虑将每 Tick 增量用定点整数表示；T1 采用 float 时测试用近似比较，重演测试在同一引擎版本内执行。

### 4.2 类骨架

`character_def.gd`：

```gdscript
class_name CharacterDef
extends Resource

@export var actor_id: StringName
@export var allowed_action_ids: Array[StringName] = []
# TODO: 后续通过数据关联默认构筑；不填正式姓名
```

`character_state.gd`：

```gdscript
class_name CharacterState
extends RefCounted

var actor_id: StringName
var _energy: float = 80.0
var _hunger: float = 20.0
var _mood: float = 70.0
var _wrist_fatigue: float = 0.0

func apply_delta(delta_values: Dictionary) -> void:
    # TODO: 白名单字段、数值合法性、clampf；拒绝未知字段或无效输入
    pass

func snapshot() -> Dictionary:
    # TODO: 返回独立数据，不暴露内部可变引用
    return {}
```

实际可用显式 `get_energy()` 等接口，也可以采用统一 enum/stat 字段；优先清楚，不必过早泛型化。若输入中某字段非法，建议整批拒绝而非修改一半；可将返回值改成 bool 或明确的结果对象。

### 4.3 练习、可视化与测试

- 创建两个实例，从同一份默认配置初始化；修改男主精力，确认女主不变。
- 对同一状态输入超出范围的增量、非法键、非有限数值，验证不破坏状态。
- `lab_character.tscn`：两张状态面板，提供“工作消耗”“休息恢复”“吃饭”测试按钮；这些仅为测试增量，T1.4 后换成真实行动调用。
- 尝试修改 UI 获取的快照，确认不会改写模型。若使用 Resource，验证两个角色不会意外共享运行时数值。

**设计模式：Type Object / Flyweight 思想 + 组合优于继承。** 静态类型定义可共享，实例状态不可共享；不必为了两个角色建立两棵继承树。数据封装是基本原则，不强求抽象基类。

**验收**：状态始终处于合法范围，双角色相互独立，静态配置不被行动污染。提交：`feat: add character definitions and runtime state`。

## 5. T1.3 · PERSONA：基础人格 + Traits

### 5.1 原型设计（建议，尚未定稿）

原 GDD 的七维名称偏职业能力。按最新方向改成更贴近日常生活的六维基础人格，并用独立特质提供个性。职业技能（如枪法、色彩）不计入人格点数。

| 基础属性 | ID | 对生活的影响 | 不应该做什么 |
|---|---|---|---|
| 自律 | discipline | 按计划生活、自主工作倾向 | 低自律不自动违抗命令 |
| 专注 | focus | 持续工作倾向、减少分心 | 不免除疲劳 |
| 社交 | sociability | 主动聊天、共同活动倾向 | 不等同粉丝数 |
| 创意 | creativity | 自主练习、个人创作倾向 | 不直接变成画技 |
| 韧性 | resilience | 挫折后的心态调节倾向 | 不免除慢性损伤 |
| 生活力 | practicality | 家务、规律照料自己的倾向 | 不直接给予金钱 |

建议每项 1..10、每人总预算 30 点，允许分配途中有剩余，最终确认时必须分完。它不是最终的六维定案；使用配置定义属性 ID、上下限和预算，便于未来改成七维或其他模型。

| Trait 示例 | 对应权重 | 注意 |
|---|---|---|
| 夜猫子 `night_owl` | 夜间自主工作偏好上升 | 不阻止日程睡觉 |
| 爱摸鱼 `daydreamer` | 空闲时休闲偏好上升 | 不篡改玩家命令 |
| 宅家派 `homebody` | 家庭休闲偏好上升 | 外出系统 T2/T8 再接入 |
| 黏人精 `cuddly` | 共同活动偏好上升 | 必须双方可用 |
| 计划控 `planner` | 自主行为更偏规律作息 | 仍接受手动调整 |

建议每角色最多选两个，首版可用固定互斥组检查，未来增加特质点数/代价机制。Traits 只提供有界的决策偏置和可选剧情标签；不直接修改时间、资产或他人的状态。避免一个 Trait 同时控制许多不相关系统。

### 5.2 类接口与练习

`persona_config.gd` 使用 `PersonaConfig` Resource 提供可替换的属性 ID、上下限、预算、Trait 白名单、最多选择数、互斥组、行动偏置权重及偏置上限。默认配置仅是本轮建议原型：六项 1..10、预算 30、最多两个 Trait；不配置具体互斥组或行动权重，避免把尚未确认的组合和数值写死。

`persona_build.gd` 保存单个角色的编辑中构筑。`try_set_attribute` 校验 ID、上下限和预算，`try_set_traits` 校验白名单、去重、数量和互斥组；失败时都不修改原构筑。属性值从配置的最小值开始。`is_valid_for_start` 要求属性点恰好用完且 Traits 合法；`get_attributes`、`get_trait_ids` 和 `snapshot` 返回副本，供 UI 安全读取。

属性点可暂时未分完，但只有预算恰好用完才允许开局。`get_action_bias` 只读；Trait 权重由配置按行动 ID 提供，调用者可在 `context["trait_bias_multipliers"]` 中提供各 Trait 的 0..1 情境倍率。不配置权重时偏置为零。实际将 `CharacterState` 组合一个 `PersonaBuild` 或通过 actor ID 读取人格；正式开局后只读。UI 编辑对象与正式构筑分离，确认后复制，避免运行时属性被 UI 悄悄修改。

**设计模式：Specification（规格）与 Strategy（策略）。** 预算/互斥规则是可组合的验证规格，行动偏置是可替换的评分策略。早期用普通函数即可，只有规则数量明显增加时才抽出专门类。不要每个属性写一个子类，也不要为了使用模式而设计复杂继承树。

**实验**：`lab_persona.tscn` 使用 SpinBox、Label 和 Trait CheckBox，实时显示已分配点数、剩余点、合法性与几个行动偏好。两个角色可以切换，互不污染。所有结果都标为原型。

**测试**：超预算失败；越界失败；未知 ID 失败；重复/互斥 Trait 失败；合法满预算成功；未分完不能确认；快照独立；同样构筑和上下文产生同样且有界的偏置。提交：`feat: prototype persona attributes and traits`。

## 6. T1.4 · Action System：有限状态机

### 6.1 先分清定义和实例

`ActionDef` 描述“绘画是什么”；`ActionInstance` 描述“女主在今天 10:00 开始的这一次绘画”。一个定义可以创建无限多个实例。运行时实例使用唯一 ID，定义 ID 可以重复使用。

建议所有行动时长是 5 分钟的正整数倍；不合法配置拒绝加载，不隐式截断。先实现以下样例，全部数值是测试参数，可调整。

| 行动 ID | 执行者 | 时长（分） | 资源 | 每 Tick 额外效果示例 |
|---|---|---:|---|---|
| `sleep` | 任一 | 480 | 无（T1 暂不模拟床） | energy +1.5，wrist -1.0 |
| `rest` | 任一 | 30 | 无 | energy +0.8，wrist -1.0 |
| `eat` | 任一 | 20 | 无 | hunger -10 |
| `train` | 男主 | 30 | `streamer_pc` | energy -0.4，wrist +0.6 |
| `stream` | 男主 | 60 | `streamer_pc` | energy -0.5，wrist +0.7 |
| `draw` | 女主 | 60 | `artist_tablet` | energy -0.4，wrist +0.6 |
| `practice` | 女主 | 30 | `artist_tablet` | energy -0.3，wrist +0.5 |
| `together` | 双方 | 30 | 无 | mood +0.8/人 |
| `use_shared_pc` | 任一 | 30 | `shared_pc` | energy -0.3，wrist +0.3 |

基础需求衰减（建议）：每 Tick hunger +0.2；除睡眠外 energy -0.1。统一在模拟核心应用一次，再叠加行动效果；不要每个动作重复计算基础衰减。精力为 0 等边界先用于可行性过滤与休息提示，不进行疾病或强制 Game Over 逻辑。空闲时采用 IDLE 状态而不是制造一条无限增长的空闲任务队列。

### 6.2 FSM 状态与事件

```mermaid
stateDiagram-v2
    [*] --> Pending
    Pending --> Running: 开始条件满足 / 原子预留资源
    Pending --> Canceled: 取消
    Pending --> Failed: 不可执行且策略判定失败
    Running --> Completed: 进度达到时长
    Running --> Canceled: 取消或替换
    Running --> Failed: 明确失败条件
    Completed --> [*]
    Canceled --> [*]
    Failed --> [*]
```

资源暂时不可用时仍然 Pending（等待策略）或 Failed（明确拒绝策略），不能把同一实例既完成又取消。结束状态为终态，不允许重新运行；重复操作应返回拒绝且不再发事件。每 Tick 只对 Running 实例推进一次，联合行动共享同一个实例 ID。

```gdscript
class_name ActionDef
extends Resource

@export var action_id: StringName
@export var duration_minutes: int = 30
@export var participant_count: int = 1
@export var resource_ids: Array[StringName] = []
@export var allowed_actor_ids: Array[StringName] = []
@export var effect_per_tick: Dictionary = {}
```

```gdscript
class_name ActionInstance
extends RefCounted

enum Status { PENDING, RUNNING, COMPLETED, CANCELED, FAILED }

var instance_id: int
var definition_id: StringName
var participants: Array[StringName] = []
var status: Status = Status.PENDING
var started_at: int = -1
var progressed_minutes: int = 0
```

在 `action_executor.gd` 中自行实现 `try_start(instance, now)`、`step(instance)`、`cancel(instance)`、`fail(instance, reason)` 等接口。T1.4 的单人测试可以暂用无资源场景；T1.5 再把资源预留委托给 scheduler，避免重复实现。执行器根据定义和状态计算效果，由模拟核心或其委托的提交接口统一更新角色；不要直接控制时间。

**设计模式：State（状态）+ Command（命令）思想。** 状态机用枚举和显式迁移表就足够，State 模式的多态状态类只有在各状态行为很复杂时才需要。玩家请求执行行动是 Command，不应直接把 `status` 改成 RUNNING。这里 FSM 负责“怎样执行”，不负责“选哪个行动”。

**练习**：先写休息的完整状态转移，再添加其他定义；让同一行动实例接受重复完成和取消请求，观察是否安全；确定已经发生的疲劳不会因取消而回滚。`lab_action.tscn` 显示状态、已用时、剩余时间和 Start/Step/Cancel 按钮。测试 30 分钟行动正好 6 Tick 完成、取消后不继续、终态不可再次启动、非法时长拒绝。提交：`feat: implement action lifecycle state machine`。

## 7. T1.5 · Action Scheduler：双人调度与资源互斥

### 7.1 数据结构

- 即时指令：FIFO 或有明确替换标记的队列。
- 每日/每周计划：`ScheduleEntry`，包含稳定计划 ID、weekday 集合、start_minute_of_day（0..1435 且为5的倍数）、action_id、participants、priority、miss_policy。
- 每个 actor 最多一个 running_instance_id；联合行动将两个 actor 都映射到同一个实例。
- 资源占用表：`resource_id -> instance_id`；资源 ID 为抽象对象，T2 才映射实际家具。
- 已处理计划发生键：`schedule_id + day_index + start_minute`，确保同一次日程不会被重复启动；每日/每周下一次使用新键。

计划优先级（建议）：必要恢复请求（先提示，硬性安全规则须另行确认） > 玩家即时指令 > 锁定日程 > 普通日程 > 自主行为。T1 不让 AI 静默覆盖用户安排。运行中动作遇到新指令，若用户未明确选择替换，按队列或冲突策略处理。相同优先级用稳定的 actor/instance/entry ID 决定顺序，不依赖 Dictionary 遍历顺序。

### 7.2 原子预留

启动联合行动时，先验证**全部角色与全部资源**都可用，然后一次性写入占用表；有任一冲突则完全不提交。这里的原子性指单线程模拟中的“要么全部成功，要么全部失败”，并不是要引入多线程锁。取消或完成时只释放属于该 instance 的资源；重复释放不得释放另一个行动的资源。

```gdscript
class_name ResourceReservations
extends RefCounted

var _owners: Dictionary = {}

func can_reserve(ids: Array[StringName], instance_id: int) -> bool:
    # TODO: 只读检查，处理重复 ID
    return false

func try_reserve(ids: Array[StringName], instance_id: int) -> bool:
    # TODO: 全量检查后统一写入
    return false

func release_owned_by(instance_id: int) -> void:
    # TODO: 仅删除属于本实例的条目；不要迭代时直接破坏容器
    pass
```

```gdscript
class_name ActionScheduler
extends RefCounted

func enqueue_action(actor_ids: Array[StringName], action_id: StringName) -> bool:
    # TODO: 请求入队，不直接更改角色状态
    return false

func resolve_due(now_minute: int) -> void:
    # TODO: 收集到期计划；生成唯一 occurrence；排序；处理错过策略
    pass

func try_start_ready_actions(now_minute: int) -> void:
    # TODO: 统一仲裁，验证角色与资源，原子提交
    pass

func cancel_action(instance_id: int) -> bool:
    # TODO: 终态检查，释放双方与资源，通知事件
    return false
```

错过日程建议先提供 `SKIP` 与 `WAIT` 两个策略：SKIP 在到期冲突时记录并跳过；WAIT 进入有截止期限的等待队列，建议 T1 原型统一等待上限 60 游戏分钟。达到上限后记录 missed，不无限堆积。按 day_index 判断跨日，不在午夜强行清空仍在运行的任务。日程编辑只影响尚未生成的发生项；已在运行的行动须通过取消指令处理。

### 7.3 设计模式与算法

**Command**：把行动请求表示为可记录、可重放的数据；它是意图，不是已经发生的事件。**Mediator（中介者）**：scheduler 协调角色、队列与资源占用，避免两名角色互相调用或抢占。**Unit of Work / 事务式提交思想**：联合行动一次性提交。两人规模很小，用 Array 和 Dictionary 即可；优先理解 FIFO、优先级排序和互斥，暂不必写堆或任务线程池。

### 7.4 实验与测试

`lab_scheduler.tscn`：两列行动队列 + 共享资源列表，支持添加计划、手动步进、取消、触发联合活动。展示冲突原因、等待时间与持有者。

| 用例 | 预期 |
|---|---|
| 男主直播、女主绘画，各用独立设备 | 1 Tick 两人都推进5分钟，全局只推进5分钟 |
| 两人同一时刻申请 shared_pc | 稳定规则选一个，另一个等待或拒绝 |
| 男主占用 shared_pc 后取消 | 资源释放，另一请求可以启动 |
| 资源 A 可用、资源 B 被占用 | 组合申请失败时 A 不被残留占用 |
| 一人忙碌时发起共同休闲 | 两人都不进入该行动，不能半开始 |
| 联合活动完成或取消 | 两人绑定及预留资源全部释放一次 |
| 23:55 开始30分钟休息 | 次日00:25结束，不被跨日重置 |
| 每周一计划重复 | 1月1日、1月8日各生成一次，无重复 |
| 日程冲突超过等待期限 | 记录 missed，不无限积压 |

提交：`feat: schedule concurrent actions and reserve shared resources`。

## 8. T1.6 · Character Autonomy：Utility AI + FSM

### 8.1 决策与执行分离

Utility AI 回答“此刻应该做什么”，FSM 回答“选中的行为如何开始、推进和结束”。调度器拥有最终资源仲裁权，AI 不直接改动人物状态。决策只在角色空闲、行动结束或明确触发重新评估时运行，不必每帧选一次，更不能每 Tick 中断正在执行的行动。

先过滤不合法候选（角色资格、行动时长、资源、必要参与者等），再评分。推荐从 0..1 的归一化需求和有界人格偏置开始。高分不代表强行抢占资源，实际提交时仍须复查。

| 候选 | 基础评分示例（建议，均为原型） | 备注 |
|---|---|---|
| 吃饭 | `0.9 * hunger / 100` | 饥饿越高越想吃 |
| 睡觉 | `0.65 * (1 - energy/100) + 0.25 * night_factor` | night_factor 在夜间为1，否则为0，可配置 |
| 休息 | `0.55 * wrist_fatigue/100 + 0.3 * (1-energy/100)` | 手腕与精力需求 |
| 工作 | `0.4 * energy/100 + 0.2 * (1-wrist_fatigue/100)` | 仅在职业行动合法时 |
| 共同休闲 | `0.35 * (1-mood/100) + 0.15` | 对方也必须空闲且同意自主联合活动 |

`score = clamp(base_score + persona_bias, 0, 1)`。偏置建议限制在 ±0.15，避免性格压倒基础需求；严重疲劳的工作限制在可行性过滤阶段处理，阈值仅为游戏参数。候选评分相同时使用稳定 action ID 排序。T1 初期不需要随机，随后可加有界扰动，必须来自独立的受控随机流。

### 8.2 类骨架与练习

```gdscript
class_name UtilityAI
extends RefCounted

func score_action(action_id: StringName, context: Dictionary) -> float:
    # TODO: 归一化需求、基础效用、人格和特质偏置
    return 0.0

func choose_action(context: Dictionary,
        feasible_action_ids: Array[StringName]) -> StringName:
    # TODO: 排序或线性扫描；稳定平局规则；无候选返回空 ID
    return &""
```

将输入设计成只读角色快照、时间、人格、可用资源和合法行动 ID。不要把 UI、全局 Autoload 或可变角色状态塞进 AI。候选集由调度器提供；若两个自主请求同时争夺同一资源，由调度器统一排序，失败者下次重新评估。联合自主行为只生成一份请求，避免双方各自提交一份。

练习：先实现饥饿、疲劳、工作三项；给 0、50、100 分别计算结果；再添加夜间睡眠与 Traits。最后写两角色同一状态但不同人格的对照测试，确定差异来自偏置而非随机噪声。为防止饥饿或疲劳被长期忽略，可引入可配置的必要需求阈值和最短行动时长，先提示再按明确规则处理，不擅自取消玩家行动。

**设计模式：Strategy（策略）+ State（状态）。** UtilityAI 是选择策略；ActionExecutor 是执行状态机。若后续需要规则 AI、脚本 AI 或 NPC AI，可替换选择策略而保留同一调度和执行器。不要为了抽象而一开始创建十几种策略类；先写稳定的函数接口。

### 8.3 可视化验收

`lab_autonomy.tscn`：角色状态滑块、人格预设、当前游戏时刻、候选评分表、不可执行原因、最终选择、执行 FSM 状态。按钮“评估一次”只计算意图，“提交行动”才交给调度器。测试 AI 不会覆盖手动安排；无合法候选时安全返回空 ID；等分结果稳定；固定输入和固定种子重复得到同一选择；执行中的行动不会因为每 Tick 的小幅评分变化而抖动。

提交：`feat: add utility-based character autonomy`。

## 9. T1.7 · Simulation Engine：统一模拟与现实时间驱动

### 9.1 模拟事务与命令事件

这一阶段整合前面写好的模块，不重写时钟和行动。`SimulationEngine` 是唯一的模拟推进入口；`SimulationController` 是场景树中的时间驱动器。Engine 使用 RefCounted，不读取 `Time.get_ticks_msec()`、`_process()` 或系统日期。Controller 才接收 Godot 的 `delta`。

定义命令为“请求做某事”，事件为“某事已经发生”。命令建议包含 `command_id`、提交顺序、actor_ids、action_id、参数；事件包含 `event_id`、游戏分钟、类型、关联实例 ID 和只读 payload。拒绝命令也产生可解释结果，但不得让拒绝本身修改业务资源。命令在 Tick 边界按稳定顺序处理；UI 可在暂停时编辑草稿、提交待处理命令，但核心运行状态和时间只在显式步进时变化。暂停时的取消或唤醒请求先进入队列，允许玩家点一次步进或恢复后生效。

统一一次 Tick 的时间语义：区间 `[t, t+5)`。

1. 如果 clock 已结束，拒绝推进，不修改状态。
2. 读取当前游戏分钟 t，处理该边界的待执行命令、已到期日程、取消请求。
3. 按优先级仲裁启动行动；空闲角色运行自主决策，并由 scheduler 仲裁。
4. 对每个角色计算一次基础需求变化；每个 RUNNING 实例只推进一次（联合行动对两名角色分别应用效果）。先校验增量，再提交角色状态与进度。
5. 结束到期行动、释放资源，记录完成或取消事件；事件有效时刻为边界 t+5。
6. GameClock 前进一次，处理跨日、跨月、跨年。跨年时终结仍在运行的行动（建议标为 canceled，原因 `year_finished`，保留已发生效果），清理未执行队列和预留，冻结最终状态并发出一次年度结束事件。不要启动 2019 年的日程。
7. 提交本 Tick 的事件及快照；UI 在提交后观察，不能在信号回调里递归推进模拟。

例：08:00 开始的 30 分钟行动，在 08:00、08:05、08:10、08:15、08:20、08:25 六个区间执行，08:30 完成。第二个行动最早在下一次从 08:30 开始的 Tick 启动。这样不出现重复计时或间隔偏差。

`simulation_engine.gd`：

```gdscript
class_name SimulationEngine
extends RefCounted

signal tick_committed(snapshot: Dictionary, events: Array)

var _clock: GameClock
# TODO: 持有角色、调度器、执行器、命令队列和受控随机状态

func submit_command(command: RefCounted) -> bool:
    # TODO: 校验请求结构；入队；不要立即推进模拟
    return false

func step_tick() -> bool:
    # TODO: 按上述顺序完成一次原子化业务推进
    return false

func get_snapshot() -> Dictionary:
    # TODO: 生成独立快照，不暴露内部对象
    return {}

func is_finished() -> bool:
    # TODO: 委托给 clock
    return false

func both_sleeping() -> bool:
    # TODO: 查询两个 actor 是否实际绑定 RUNNING 的 sleep 行动
    return false
```

事件顺序和实例 ID 由模拟会话内部生成，不使用真实时间或引擎对象 ID。早期可使用 Array 作为事件缓冲，UI 日志保留最近 N 条；全年测试只保留计数、摘要和关键事件，避免每 Tick 都积累庞大日志。快照包括时钟、两人状态、当前行动、计划和资源占用；重演另需命令历史与随机流状态，T1 不承诺正式存档兼容。

### 9.2 固定 Tick、暂停与倍速

默认 `seconds_per_tick=2.0`；1× 时每累积 2 现实秒调用一次 `engine.step_tick()`，2× 每 1 秒，4× 每 0.5 秒。模拟层始终只走 5 分钟。不要通过 `Engine.time_scale` 改变业务时钟，也不要把某一帧的 delta 直接乘进疲劳公式。

推荐 accumulator 以现实秒累积，按当前有效倍速换算为 Tick 进度；保存不足一个 Tick 的余量。速度变化从当前进度连续过渡，暂停不积累新时间，恢复不追补暂停时间。每帧设置步数预算（建议 64，待性能测试），剩余欠账留到后续帧；不要因超预算而丢掉 Tick。如果窗口失焦或机器长时间卡顿，可以明确暂停/提示追赶，避免一次吞下整个后台时段。测试中用人工 delta 序列，而不是等待现实时间。

```gdscript
class_name SimulationController
extends Node

@export var seconds_per_tick: float = 2.0
@export var max_ticks_per_frame: int = 64
@export var sleep_speed_multiplier: int = 32
var _base_speed: int = 1
var _paused: bool = false
var _tick_credit: float = 0.0
var _engine: SimulationEngine

func _process(delta: float) -> void:
    # TODO: 如未暂停则按有效速率推进；保留余量，执行预算限制
    pass

func set_paused(value: bool) -> void:
    # TODO
    pass

func set_speed(multiplier: int) -> bool:
    # TODO: 校验允许档位；不改变世界状态
    return false

func step_once() -> bool:
    # TODO: 仅暂停模式下手动步进；不消费现实时间余量
    return false
```

实现时注意：睡眠资格可能在某个 Tick 后改变。因此不能用“帧开始时的睡眠倍率”一次性预先授予整帧大量 Tick，然后醒来仍高速消耗。推荐保留 Tick 内进度，逐次消耗真实 delta 或剩余真实秒；每完成一个 Tick 重新评估速度，剩余现实秒以新速度换算，直到不足一个 Tick 或达到预算。速度切换处保留不足一个 Tick 的进度；预算耗尽时保留尚未处理的真实时间。普通模式先实现固定速率 accumulator，再扩展此循环。可以通过纯函数/驱动适配器测试 delta 序列。

### 9.3 双人睡眠高速推进（新增需求）

这是**表现层加速策略**，不是另一套模拟规则。单人睡眠不能加速世界：男主夜间直播时女主睡觉，玩家仍可能需要管理男主；只有两名角色都真实处于 RUNNING sleep 行动时，才能启用自动睡眠倍率。建议设置独立开关和可配置 32× 倍率；保留用户主动选择的基础倍率，醒来后自动恢复，不累乘两个倍率。暂停、阻塞剧情（T6 接入）、待处理重要事件优先于睡眠加速。

| 运行条件 | 有效速度（建议） |
|---|---|
| 手动暂停 / 阻塞事件 | 0 |
| 双方睡眠且自动快进开启 | `max(base_speed, sleep_speed_multiplier)` |
| 单人睡眠 / 双方清醒 / 自动快进关闭 | `base_speed` |
| 年度结束 | 0，禁止继续推进 |

实现练习：

1. 仅通过已提交快照查询睡眠状态；排队中的 sleep 不算已睡着。
2. 每个 Tick 前处理允许的停止条件；遇到唤醒、取消、重要事件或跨年边界时重新计算速度。若命令在快速推进期间提交，优先处理并重新评估，不允许快进吞掉玩家操作。原型可在提交唤醒/重要命令时立即退出自动快进，按正常基础速度处理下一 Tick。
3. 睡眠期间仍逐 Tick 结算饥饿、精力恢复、手腕恢复、跨日、计划到期等。不要把 8 小时恢复一次性套用而遗漏中途事件。
4. 一方先醒即结束自动加速；两人不同步睡觉时只压缩重叠段。醒来恢复进入睡眠前或用户在睡眠期间设置的基础档位。睡眠可取消，不是锁死的过场动画。
5. T1 先做 32× 自动加速；如希望“瞬间跳过”，后续增加有每帧预算、可中断的 `fast_forward_until`，仍循环调用同一个 `step_tick()`，直到睡眠重叠结束、阻塞事件或年终。不要跳到固定的早上 8 点，也不要用 await 长循环锁住界面。

**设计模式：Facade（外观）+ Observer（观察者）+ Strategy（速度策略）。** Engine 对外提供少量稳定接口，屏蔽内部调度细节；事件信号是提交后的通知；普通、睡眠、快速测试只改变驱动策略，不改变领域逻辑。固定步进是游戏循环模式，不是 GoF 模式。避免把所有逻辑都塞进 Controller 或 Autoload；每个测试可以创建独立 Engine。

### 9.4 实验与测试

`lab_simulation.tscn`：时间、基础倍率、有效倍率、Tick 计数、睡眠开关、双方当前行动、自动快进指示、事件日志。提供双人睡觉、单人睡觉、唤醒、暂停、手动 Tick 等按钮；观察跨日不丢事件。

| 用例 | 预期 |
|---|---|
| 1× 输入 1.9s，再输入 0.1s | 前者无 Tick，后者 1 Tick（测试浮点容差） |
| 1× 4s / 2× 2s | 相同 2 Tick 和业务状态 |
| 暂停10秒再恢复 | 暂停不产生 Tick，不补跑暂停时段 |
| 单人睡觉，另一人工作 | 保持基础速度 |
| 双方同时睡8小时 | 96 Tick；32× 纯睡眠约6秒 |
| 男主先醒，女主仍睡 | 下一 Tick 恢复基础速度 |
| 23:00睡至07:00 | 跨日事件一次，需求恢复与正常速度一致 |
| 睡眠中提交唤醒 / 关闭快进 | 退出自动加速，按规则处理命令 |
| 睡眠跨入2019年 | 停在年度终点，结束事件一次，资源已释放 |
| 同样命令序列，1×/32×/手动步进 | 相同逻辑 Tick 数时核心状态和事件一致 |

提交：`feat: integrate deterministic simulation and sleep fast-forward`。

## 10. T1.8 · Debug Interface：整合可视化

### 10.1 场景与职责

建议新建 `game/ui/management/simulation_debug.tscn` 与 `simulation_debug.gd`，使用原生 Control 节点。它是开发工具，不是最终商业美术。保留 T1.0～T1.7 的实验入口，整合面板只复用已完成的核心。示例场景树：

```text
SimulationDebug (Control)
├── SimulationController (Node)
└── MarginContainer
    └── VBoxContainer
        ├── ClockBar (HBoxContainer)
        ├── SleepFastForwardIndicator (Label)
        ├── Characters (HBoxContainer)
        │   ├── StreamerPanel (VBoxContainer)
        │   └── ArtistPanel (VBoxContainer)
        ├── ScheduleEditor (PanelContainer)
        ├── ResourcesPanel (PanelContainer)
        └── EventLog (RichTextLabel)
```

界面显示日期、星期、速度、暂停、年度进度、双角色精力/饥饿/情绪/手腕疲劳、人格、行动剩余时间、队列、冲突原因、AI 开关及最新事件。日程编辑先提供起始分钟、工作日选择、行动、执行者、添加和删除；无需制作复杂拖拽日历。增加单人/双人睡眠按钮、自动加速开关及有效倍率标签。

### 10.2 手写接口

```gdscript
extends Control

func _ready() -> void:
    # TODO: 注入 controller / engine；连接信号，渲染初始快照
    pass

func render_snapshot(snapshot: Dictionary) -> void:
    # TODO: 只读快照；刷新标签、进度条、行动队列
    pass

func _on_action_requested(actor_id: StringName,
        action_id: StringName) -> void:
    # TODO: 构建命令，通过统一入口提交
    pass
```

**设计模式：Observer + MVC/MVP 思想。** 模型负责业务，Controller/Presenter 负责连接和命令，View 负责呈现。Godot 不需要机械复制传统 MVC 框架。避免进度条值变化反向触发业务修改；刷新控件时使用静默设值或阻断信号。日志记录每个事件一次，不在 `_process()` 中重复附加同一事件。快进时每帧最多刷新一次最终快照，可保留事件计数以免丢失关键通知。

**练习与验收**：从启动场景进入整合面板；安排双方一日计划；临时替换男主行动、观察共享设备冲突；开启 AI；23点安排双人睡眠，确认夜晚加速并在先醒者起床时恢复；暂停和单步均可观察；改变窗口尺寸后按钮可用。状态须同时用数值、文字/图标提示，不能仅以红绿色区分。无需正式角色立绘。提交：`feat: add interactive simulation debug interface`。

## 11. T1.9 · 集成、重演与全年测试

### 11.1 测试结构

`game/tests/test_runner.gd` 调用 smoke、character、persona、action、scheduler、autonomy、controller、engine 以及全年测试模块。`tools/test.ps1` 先导入并短时启动主场景，再运行该 runner；任一测试失败应返回非零退出码。运行日志检查 Godot 脚本错误，不只看退出码。不要为“通过”而删除失败断言。

```gdscript
extends SceneTree

func _initialize() -> void:
    # TODO: run_clock_tests()
    # TODO: run_character_and_persona_tests()
    # TODO: run_action_and_scheduler_tests()
    # TODO: run_autonomy_and_engine_tests()
    # TODO: run_full_year_test()
    # TODO: print summary; quit(0 or 1)
    pass
```

### 11.2 全年无头实验

创建固定人格、初始状态、行动配置与日程，启用自主行为，用固定种子运行两个角色 105120 次 Tick；不调用现实时间驱动，不 sleep。每次成功步进后检查不变量。结束后再次调用 step_tick 验证拒绝。记录日/月/年事件数量、完成/取消行动计数、状态边界及资源占用摘要；不要每 Tick 输出完整快照。

```gdscript
# 伪代码：请自己实现测试夹具与检查函数
# engine = make_test_engine(seed)
# repeat until engine.is_finished() or iteration_limit:
#     require(engine.step_tick())
#     check_invariants(engine.get_snapshot())
# require(ticks == 105120)
# require(year_finished_count == 1)
# require(no_active_actions_and_reservations())
# require(not engine.step_tick())
```

不变量：每人最多一个运行行动；联合行动参与者集合一致；资源 owner 对应存在的运行实例；所有状态有限且在0..100；时间单调且只按5分钟推进；事件 ID 唯一；终止后不变化。月界事件约定包含进入2019年1月的终点转换；建议该终点只发 `year_finished`，不再发正常日/月运营事件。按此约定，正常 `day_changed` 为364次，`month_changed` 为11次，`year_finished` 为1次。测试中必须统一这一约定，不能同时采用另一种计数方式。

确定性重演：记录初始配置、种子及按游戏分钟排序的命令序列（包括同一时刻命令顺序）。运行两个独立 Engine，比较状态摘要与有序事件记录；随机流按用途独立（如 autonomy），不要使用全局 `randf()`。若状态含浮点，使用一致的序列化或明确容差；不要把 UI 更新次数、对象地址、真实时间纳入比较。跨引擎版本逐位一致不是 T1 承诺。

睡眠专项回归：同一 8 小时重叠睡眠在普通步进、实时 32× 和测试瞬时循环中应获得相同核心状态；对比途中跨日、闹钟/日程、唤醒及年末。测试终点和高速推进的边界后，再手动体验一个完整工作日，记录实际耗时、微操次数和空闲等待；全年真实游玩时长不能仅用理论模型宣称达成。

**设计模式：测试夹具（Fixture）、依赖注入（DI）、命令重演。** 通过构造函数或 setup 注入测试时钟、配置和种子，不需要 DI 容器。Command 模式使输入重演成为可能，但 T1 不要求真正的事件溯源或完整撤销系统。

提交：`test: validate T1 deterministic full-year simulation`。

## 12. 设计模式复习索引

| 模式或原则 | 本项目的实际用途 | 不应滥用的地方 |
|---|---|---|
| Value Object / SSOT | 一个整数时钟，派生日历快照 | 不维护多份可变日期 |
| Type Object / Flyweight | 共享静态行动、角色定义 | 不共享运行时状态 |
| Specification | 人格预算、资源和行动合法性校验 | 不为每条 if 创建类 |
| State / FSM | 行动生命周期及合法状态转移 | 简单枚举已足够时不做状态类工厂 |
| Strategy | 自主评分、时间驱动速度策略 | 不为每种人格继承 AI |
| Command | 玩家意图、队列与重演 | 不让 UI 直接改状态 |
| Mediator | 调度器统一双人活动与资源仲裁 | 不变成装满所有业务的万能类 |
| Facade | Engine 统一对外推进、快照接口 | 不把内部各系统逻辑复制进去 |
| Observer | 提交后发送事件、刷新 UI | 不在信号里再次推进或修改核心 |
| DI / Test Seam | 注入配置、随机流和测试对象 | 不引入大型容器框架 |

其中部分是架构原则或游戏编程模式，并非全部属于 GoF 23 种设计模式。学习目标是理解它们解决的耦合、复用、一致性问题，而不是强行在项目里凑齐模式数量。

## 13. T1 最终验收清单

- [ ] T0 的引擎、图形界面及测试验收已记录；未执行项目明确标注。
- [ ] 逻辑时间 5 分钟一 Tick，1× 默认现实 2 秒一 Tick，时钟与帧率解耦。
- [ ] 2018 年全部月份、跨日及年终正确；跨年后不再推进。
- [ ] 固定双角色身份 ID，静态定义和运行时状态独立。
- [ ] 基础人格 + Traits 可配置、可校验；正式数值尚未擅自锁定。
- [ ] 行动 FSM、即时命令、每日/每周日程、取消和替换可用。
- [ ] 共享资源互斥、联合行动原子化、跨日行动正确。
- [ ] Utility AI 与 FSM 分工明确，AI 不无故覆盖玩家命令。
- [ ] 双方睡眠自动高速推进；单人睡眠保持原速度；唤醒/中断/跨年安全。
- [ ] 每个阶段有独立实验场景；整合面板支持时间与双人调度。
- [ ] 同种子、同命令在同版本下可重演，倍速不改变逻辑结果。
- [ ] 无头全年105120 Tick通过，不变量检查通过，结束只发生一次。
- [ ] 测试脚本失败返回非零；README、ROADMAP、DECISIONS 和架构文档同步。
- [ ] 未实现 T2 家具、T3 经济与职业、T7 完整医疗等越界内容。

只有满足实际退出条件才在 ROADMAP 标记 T1 完成；Standard 尚未验证时保留 T0 未完成标记，不能声称已完成引擎发行验收。正式存档、平台插件、真实美术均可后置。推荐每次提交一个可运行的子阶段，不必等待整个 T1 才提交。

## 14. 开始开发时的第一份提交

本文保留在现有 `docs/tech/` 位置。T1 实现期间已将5分钟 Tick、2秒/Tick、睡眠快进方向、Utility AI + FSM 分工及手写开发要求记录在 `DECISIONS.md`；GDD 的旧时间建议已同步。六维30点、32×倍率及评分参数仍明确标为原型建议。当前任务授权仅覆盖 T1，不含 T2 及后续阶段。

### 参考资料（按需查阅）

- 仓库：[GDD](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/GDD.md)、[架构](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/ARCHITECTURE.md)、[路线图](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/ROADMAP.md)、[时间与日程](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/design/time_and_schedule.md)、[角色](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/design/character.md)。
- Godot 官方文档：[GDScript](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html)、[Signals](https://docs.godotengine.org/en/stable/getting_started/step_by_step/signals.html)、[RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)、[Resource](https://docs.godotengine.org/en/stable/classes/class_resource.html)。按本机版本选择对应文档；本文未执行 Godot 代码验证。
- Robert Nystrom, [Game Programming Patterns](https://gameprogrammingpatterns.com/contents.html)：Game Loop、Command、State、Observer、Type Object 等章节。用于理解设计动机，不要求照搬 C++ 实现。

---

**T1 的任务：让磁核市的时间流动，让两个虚拟人物能够独立而协调地生活。**

### 实施状态

- 已实现：GameClock、角色状态与 PERSONA 原型、Action FSM、资源预约、即时命令、每日/每周日程、Utility AI、SimulationEngine、固定 Tick Controller、睡眠快进与整合调试面板。
- 已验证：Godot 4.7.2 .NET console 版的 headless 导入、主场景启动、测试 runner 和全年105,120 Tick不变量；统计为364次 day_changed、11次 month_changed、1次 year_finished。
- 未完成验收：Godot Standard 版验证、图形窗口/中文字体/响应式布局的人工检查。存档、真实职业经济、剧情、家具等不属于 T1。
