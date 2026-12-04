# 《腱鞘炎情侣日记》 T2 · Apartment & Interaction

> 技术规格暨手写开发指南 | v0.1.0（提案） | 2026-12-03  
> 目标工程：`kono3bpencil4301/Wristful_Days`  
> 建议归档：`docs/tech/T2_Apartment_and_Interaction_Spec.md`  
> 前置：T1 Time & Character。本文不是已实现功能说明，也不是 Codex 实现提示词。

## 0. 如何使用本文

- **[确认]**：继承 GDD 和主创已明确确认的规则。
- **[建议]**：本规格提出的原型参数、接口和算法，可通过实验调整；不能当成已批准的最终规则。
- **[待验]**：必须通过运行或视觉实验确认。
- 本文提供接口契约、有限代码骨架、算法步骤和验收测试；核心函数由开发者亲自完成。代码骨架不是完整可运行实现，`assert(false, "TODO")` 表示未完成，不允许将占位返回值当作已通过测试。
- 每完成一个模块：先独立可视化实验，再运行相关无头测试，最后提交 Git。不要一次生成全部代码。

### 0.1 仓库现状与 T1 前置门槛

已查阅 `docs/ROADMAP.md`、`docs/DECISIONS.md` 及 `game/core/simulation/` 中现有行动相关脚本。仓库记录 T1 已完成核心实现和 .NET 版全年 headless 测试；Standard 版和图形人工验收仍未完成。本规格没有执行或修改仓库代码。

当前接口（真实存在）：

| 文件 | 现有接口或字段 | T2 使用方式 |
|---|---|---|
| `core/clock/game_clock.gd` | `TICK_MINUTES = 5`, `advance_tick()` | 不另建时钟 |
| `core/simulation/action_def.gd` | `resource_ids`, `participant_count`, `duration_minutes`, `effect_per_tick` | 保留旧字段，另加可选空间需求 |
| `core/simulation/action_instance.gd` | `PENDING/RUNNING/COMPLETED/CANCELED/FAILED`, `started_at`, `progressed_minutes` | 增加准备/移动阶段 |
| `core/simulation/action_scheduler.gd` | `try_start_ready_actions`, `step_running`, `cancel_actor_action`, `get_feasible_action_ids`, `both_sleeping` | 继续作为唯一行动仲裁者 |
| `core/simulation/action_executor.gd` | `try_start`, `step`, `cancel`, `fail` | 抵达后才执行职业/休息效果 |
| `core/simulation/resource_reservations.gd` | `can_reserve`, `try_reserve`, `release_owned_by` | 保留统一资源所有者表 |
| `core/simulation/simulation_engine.gd` | `submit_command`, `step_tick`, `get_snapshot`, `tick_committed` | 装修、移动从统一命令和 Tick 进入 |
| `core/simulation/simulation_controller.gd` | 2秒/Tick，暂停、倍速、双方睡眠快进 | 保留控制器；不让动画推进世界时间 |

T2.0～T2.8 可先独立实验；T2.9 集成前补齐 T1 人工验收、Standard 测试及回归基线。建议增加开启 Utility AI 的长时间模拟，原有全年不变量测试关闭了自主 AI，不能独自证明全年自动生活正常。

## 1. 范围与退出标准

### 1.1 [确认] 产品约束

纯2D手绘固定斜俯视；自由家具摆放；男女主共享空间和时间；玩家可手动指派或让角色自主生活；正常经营仍于跨入2019年结束。T1 固定5游戏分钟 Tick，默认现实2秒一个 Tick，双方实际睡眠才自动快进。

### 1.2 [建议] T2 原型交付

一套固定小户型（工作区、休息区、餐区、入口），两名占位角色，地板/墙体、6～8种家具定义、选中/预览/放置/移动/旋转/移除、网格寻路、家具交互、资源互斥、行动与空间联动、调试场景、自动化测试。

不做正式商业采购、价格、家具耐久、自由拆墙、房屋扩建、宠物、城市出行、完整光照、美术量产、MOD加载、网络联机或正式存档。T2 预留稳定ID和纯数据快照；正式存档迁移另行实现。不要为了家具测试提前开发T3账本。

## 2. 技术参数与坐标约定

| 参数 | 原型建议 |
|---|---|
| 投影 | 2:1 二轴测（常称 isometric 风格，非严格等轴测） |
| tile_size | 64×32 px |
| grid_size | 12×10 格；一格暂按0.5 m的美术比例参考，不参与物理计算 |
| 原点 | 地砖(0,0)的顶部顶点；地图局部坐标 |
| 逻辑坐标 | `Vector2i`，x向右下，y向左下 |
| 逻辑格中心 | `(x+0.5, y+0.5)` |
| 垂直方向 | 视觉上沿屏幕负Y抬升；高度不改变占地 |
| 朝向 | 0/90/180/270°；缺素材可限制朝向 |
| 移动 | 四邻域，单位边代价1，不穿越阻挡格 |
| 步行预算 | 4条网格边/Tick（可调），短距离最低1 Tick；零距离可立即开始使用 |
| 人物碰撞 | T2人物可交错通行；家具和交互槽位严格互斥；不做多代理动态避碰 |
| 画布 | 延续项目1920×1080基础画布，支持相机缩放和移动 |

一格0.5m及12×10不是最终住宅面积承诺。初期墙体是固定轮廓/阻挡格，门洞为可通行格；不实现可编辑的墙边图模型。地图边界与墙视觉必须匹配。全屋仅用一层逻辑网格。

### 2.1 投影数学

令 `q` 是逻辑连续坐标，`o` 为局部屏幕原点，w=64、h=32：

```
sx = ox + (qx - qy) * w / 2
sy = oy + (qx + qy) * h / 2
qx = (sx - ox) / w + (sy - oy) / h
qy = (sy - oy) / h - (sx - ox) / w
```

地砖四角由 (x,y)、(x+1,y)、(x+1,y+1)、(x,y+1) 投影得到。人物脚底和家具占地中心使用连续坐标，不要误将顶点作为中心。鼠标拾取先从 viewport/screen 转为地图局部坐标（例如在地图 Node2D 中使用 `get_local_mouse_position()`），再逆投影和 floor；负坐标不能直接截断为整数。边界采用半开区间，浮点边界需统一容差。不要在投影中混入 Camera2D 的缩放。

## 3. 架构与目录

```
UI / ApartmentView / Camera2D / Sprite2D
                  | command / snapshot
SimulationController -> SimulationEngine (唯一 Tick 入口)
                  |                    |
            ActionScheduler      ApartmentState / PlacementService
                  |                    |
            ActionExecutor       Grid / Pathfinder / InteractionResolver
                  |                    |
            CharacterState       FurnitureDef / FurnitureInstance
```

依赖方向：纯逻辑层不引用场景节点，不从 `Sprite2D.position` 获取人物真实位置，不读取帧率，不让动画回调决定行动结算。表现层只渲染快照和提交命令。T1 的 `ResourceReservations` 是行动与槽位的共同互斥表；不要另写家具占用锁表与之竞争。格子几何占用表与资源所有者表是不同职责。

建议新增路径（相对仓库 `game/`，均为规划而非现有文件）：

```text
core/spatial/
  iso_projection.gd
  grid_model.gd
  apartment_state.gd
  furniture_def.gd
  furniture_instance.gd
  interaction_slot_def.gd
  placement_service.gd
  pathfinder.gd
  actor_spatial_state.gd
  movement_service.gd
  interaction_resolver.gd
  spatial_action_port.gd
scenes/apartment/
  apartment_debug.tscn
  apartment_view.gd
  furniture_view.gd
  actor_view.gd
  depth_sorter.gd
scenes/labs/t2/
  lab_projection.tscn
  lab_grid.tscn
  lab_apartment.tscn
  lab_furniture.tscn
  lab_placement.tscn
  lab_pathfinding.tscn
  lab_movement.tscn
  lab_interaction.tscn
  lab_depth.tscn
  lab_integration.tscn
data/definitions/furniture/
tests/
  t2_projection_test.gd
  t2_grid_placement_test.gd
  t2_pathfinding_test.gd
  t2_movement_test.gd
  t2_interaction_test.gd
  t2_integration_test.gd
```

现有 `core/simulation` 和 `core/state` 按兼容原则扩展，不复制一套 T1。UI 可独立使用实验命令驱动模型，最终入口接入 `SimulationEngine`。

## 4. T2.0 · IsoProjection（坐标适配器）

**知识点**：线性变换、逆矩阵、浮点误差、局部/全局坐标。**设计模式**：Adapter 风格的坐标转换边界；Value Object（参数对象，不必继承复杂基类）。

接口骨架：

```gdscript
class_name IsoProjection
extends RefCounted

var tile_size: Vector2 = Vector2(64, 32)
var origin: Vector2 = Vector2.ZERO

func grid_to_local(point: Vector2) -> Vector2:
    assert(false, "TODO: forward projection")
    return Vector2.ZERO

func local_to_grid(point: Vector2) -> Vector2:
    assert(false, "TODO: inverse projection")
    return Vector2.ZERO

func cell_center(cell: Vector2i) -> Vector2:
    assert(false, "TODO: center projection")
    return Vector2.ZERO

func pick_cell(local_point: Vector2) -> Vector2i:
    assert(false, "TODO: inverse + floor")
    return Vector2i.ZERO
```

练习：推导矩阵和逆矩阵；实现四边形顶点；用 `_draw()` 画4×4菱形格；显示鼠标逻辑坐标；增加 Camera2D 平移缩放实验。无需 TileMap 即可开始。

验收：原点为0时，顶点(1,0)→(32,16)，(0,1)→(-32,16)，(2,1)→(32,48)，格(0,0)中心→(0,16)；局部(-16,-8)逆变换为(-0.5,0)，floor 得(-1,0)。投影往返误差小于1e-4；相机移动后仍拾取正确。

实验：`lab_projection.tscn`。提交：`feat(t2): implement dimetric projection and picking`。

## 5. T2.1 · GridModel（网格数据结构）

**知识点**：二维数组、扁平化、哈希表、集合、边界检查。**设计**：单一事实来源（SSOT），封装修改入口。SSOT不是 GoF 模式。

定义三类空间信息：固定地图有效格/固定阻挡格、家具占用者、家具是否阻挡步行。T2不支持地毯与其他家具占地重叠，即使地毯可行走；以后再引入不同占用层。人物位置独立，不在A*静态阻挡表中。

建议数组 `index = y * width + x` 存有效性/固定阻挡，`Dictionary[Vector2i, StringName]` 存家具占用者，独立缓存阻挡属性从家具定义重建。布局版本 `revision` 仅在成功事务后增长一次。

接口：`is_inside(cell) -> bool`、`is_floor(cell) -> bool`、`is_walkable(cell) -> bool`、`get_owner(cell) -> StringName`、`get_neighbors(cell) -> Array[Vector2i]`、`get_revision() -> int`、`snapshot() -> Dictionary`。`get_neighbors` 固定顺序，如 +x,+y,-x,-y。返回副本而非可修改的内部容器。

练习：创建不规则户型掩膜；绘制可走/阻挡/占用三种状态；用文字或图案辅助颜色。测试越界、负坐标、固定墙、空格和非阻挡家具；对无效格返回false，不触发数组越界。实验：`lab_grid.tscn`。提交：`feat(t2): add logical apartment grid`。

## 6. T2.2 · ApartmentState（户型模型与场景）

**知识点**：数据建模、SceneTree 与纯逻辑对象。**模式**：Model–View 分离；Composite 仅用于可视场景层级，不要求逻辑模型有递归对象树。

定义：`apartment_id`、地图掩膜、入口格、家具实例集合、角色空间状态、`layout_revision`。工作区/卧室/餐区暂用标签，不设置独立房间经济系统。必须至少有一个可达入口；初始两人位于不同可行走格。

场景骨架：

```text
ApartmentDebug (Node2D)
  Camera2D
  FloorLayer (Node2D / TileMapLayer)
  BackWalls (Node2D)
  DepthRoot (Node2D, y_sort_enabled=true)
  FrontWallOverlay (Node2D, 可隐藏)
  DebugOverlay (Node2D)
  CanvasLayer
    Control / HUD
```

地板可先用 `_draw()`，最终再考虑 TileMapLayer；若采用 TileMapLayer，核对其 `map_to_local` 与自研投影原点和格中心是否一致，避免重复投影。模型是地图真值，TileMap仅是表现或导入工具。

练习：手绘一个简易平面图，转为格掩膜；画门洞、地板、后墙；显示入口和初始脚底。验收：入口有效、所有要求可达的房间格连通，角色坐标不来自渲染节点。实验：`lab_apartment.tscn`。提交：`feat(t2): add apartment model and placeholder view`。

## 7. T2.3 · Furniture（静态类型与运行实例）

**模式**：Type Object（类型由数据描述）、Flyweight（共享静态定义）。Resource 只读约定；不得把位置或占用写回共享定义。

```gdscript
class_name FurnitureDef
extends Resource

@export var type_id: StringName
@export var footprint: Array[Vector2i] = []
@export var blocks_walk: bool = true
@export var allowed_rotations: Array[int] = [0, 90, 180, 270]
# 后续添加 slots、各朝向贴图及视觉锚点，核心不读取贴图。
```

`FurnitureInstance`（RefCounted）字段：`instance_id: StringName`、`type_id`、`anchor_cell: Vector2i`、`rotation_deg: int`。家具类型ID不是实例ID；两个同款椅子必须拥有不同实例ID。删除后ID不复用。交互槽定义包含 `slot_id`、相对站位偏移、朝向、capability tags；同一实例内slot_id唯一。

旋转绕局部(0,0)锚点；90°映射 `(dx,dy) -> (-dy,dx)`，在逻辑坐标中定义。占地、槽位、朝向都用同一规则旋转，允许负偏移，不进行自动归一化；若将来改为左上角锚点须重新定义所有数据。不能靠镜像贴图推断逻辑占地。

练习：先做 2×1 桌、1×1 椅、2×2 床、不规则L形家具；四次90°旋转回到原集合。制作至少直播工作站、绘画工作站、共享电脑、床（双槽）、沙发（双槽）、餐桌/餐位等6～8种占位类型。前期工作站可视为桌椅电脑的组合资产，不必实现家具装配系统。

验收：共享定义不被实例改写；实例移动不会改变同款另一件；占地/槽位旋转一致；非法旋转被拒绝。实验：`lab_furniture.tscn`。提交：`feat(t2): add furniture definitions and instances`。

## 8. T2.4 · PlacementService（装修事务）

**模式**：Command（请求与执行分离）、Specification 风格校验（多个条件）、事务式提交。Undo/Redo 可选，不是 T2 验收必需品。

接口契约：`preview_place(type_id, anchor, rotation) -> Dictionary`、`preview_move(instance_id, anchor, rotation) -> Dictionary`、`apply(command) -> Dictionary`、`validate_layout(candidate) -> Dictionary`。返回包含 `ok`、`reason`、`cells`、`layout_revision`；preview永不修改真值。

推荐校验顺序：

1. ID/旋转合法，形状非空且无重复；计算所有占地与交互点。
2. 所有占地在有效地板内，不与墙、其他家具、保护入口重叠；移动时忽略该实例旧占地。
3. 家具新占地不得覆盖任何角色当前格；若家具/槽位被行动预留，不允许移动或删除该家具。
4. 交互点必须在可走格，必要交互点不得被其他家具阻塞；床双槽必须不同格。
5. 在临时布局上从入口 BFS 验证角色当前位置和必要交互槽可达；不允许封死基础生活设施。允许装饰性不可达区域，但不允许角色被困。初始必需能力（睡眠、进食、休息、两职业工作）至少有合法目标；删除最后一个必要目标应拒绝。
6. 成功后一次性更新实例表、占用表、布局版本；发出一个 `layout_changed` 事件。失败不改版本、不改实例、不消耗ID、不泄漏资源。

建议拒绝原因：`out_of_bounds`, `invalid_rotation`, `overlap`, `blocked_slot`, `actor_present`, `resource_busy`, `required_capability_missing`, `unreachable`, `stale_revision`。命令提交时必须重新校验，不信任较早的 preview。

装修UI允许暂停预览；本阶段提交仍遵循 T1 命令语义：暂停时排队，恢复或单步后生效。明确显示“待提交”，不在UI直接修改模型。如果以后需要暂停期间即时装修，须新增明确的非时间事务入口，不能偷偷调用 Tick。

练习：先实现纯校验，再放置，再移动/旋转，再删除，再连通性检测。鼠标跟随半透明预览，合法/非法用文字与边框样式显示。测试移动时旧格正确排除，失败布局快照不变，重复命令不重复提交。实验：`lab_placement.tscn`。提交：`feat(t2): add transactional furniture placement`。

## 9. T2.5 · Pathfinder（A* 寻路）

**知识点**：图搜索、BFS、Dijkstra、最小堆、启发函数。**模式**：Strategy（路径算法可替换）。

网格四邻域，边权1。`g(n)`为起点至节点代价，`h(n)=abs(dx)+abs(dy)`为 Manhattan 距离，`f=g+h`。该启发在本规则下可采纳且一致。不要以菱形屏幕像素距离当作逻辑代价。固定同分规则 `(f,h,y,x)`（或记录另一稳定规则）；邻居顺序固定，保证重演一致。

```gdscript
class_name GridPathfinder
extends RefCounted

# 返回 {ok: bool, cells: Array[Vector2i], cost: int, reason: StringName}
func find_path(grid: GridModel, start: Vector2i, goal: Vector2i) -> Dictionary:
    assert(false, "TODO: A* search")
    return {}
```

契约：路径包括起点和终点；起终相同返回长度1、cost=0；不可达返回明确失败与空路径。非法起点/终点不得隐式修正。先实现 BFS 作为正确性 oracle，再手写 A*：open set、came_from、g_score、候选更新、路径回溯。小网格可先用线性扫描 open list（易读）；之后可尝试二叉小根堆并跳过过期条目。Godot `AStarGrid2D` 可用作辅助对照，但不必替代手写练习。

验收：空5×5从(0,0)至(4,4) cost=8；3×3从(0,1)到(2,1)，(1,1)阻挡，cost=4；完全隔断时失败；起终一致；路径无非法格、相邻步曼哈顿距离1；固定种子随机地图对照BFS最短距离；相同输入重复路径一致。实验显示 open/closed、最终路径与代价。实验：`lab_pathfinding.tscn`。提交：`feat(t2): implement deterministic grid pathfinding`。

## 10. T2.6 · MovementService（逻辑移动与动画）

**知识点**：离散模拟、插值、状态分离。**模式**：State 风格阶段管理，Observer 用于视图刷新。

`ActorSpatialState`：`actor_id`、`cell`、`facing`、`path`、`path_index`、`path_layout_revision`、`target_cell`。`MovementService.step_tick(...)` 每次最多推进4条边，检查下一边仍合法；从路径起点开始，索引不能重复消耗起点。布局版本变化时重新验证剩余路径或重新寻路；失败应返回理由给调度器，不瞬移。

建议逻辑旅行时间为 `ceil(edge_count / 4) * 5` 分钟；0边无需移动。该量化会高估短距离室内移动，后续可用独立细分位置预算优化，但不增加新的世界时钟。每个 Tick 可以提交多条边的顺序轨迹供渲染插值。视觉插值仅在已提交轨迹上执行，暂停冻结，倍速/积压时可缩短动画或直接显示已提交位置，不能触发工作进度。

T2 不模拟人对人的途中避碰，允许角色短暂交错或重叠；只对专用交互槽和家具资源做互斥。后续宠物/复杂拥堵再扩展多代理避碰。

验收：0/1/4/5/9边分别需0/1/1/2/3个 Tick；路径失效能重算或明确失败；同样游戏 Tick 下不同帧率和倍速得到相同格；暂停逻辑位置不动。实验：`lab_movement.tscn`。提交：`feat(t2): add tick-driven actor movement`。

## 11. T2.7 · InteractionResolver（交互点与资源）

**模式**：Mediator（协调参与者、资源、空间），Dependency Injection（纯逻辑依赖可替换），避免万能家具管理器。

T1 的 `resource_ids` 是固定抽象资源，如 `streamer_pc`, `artist_tablet`, `shared_pc`。T2 必须保留它们兼容测试，同时把空间槽位绑定到家具实例，而不是把所有同款家具锁成一个ID。增加可选的 `required_capability`（例如 `stream_workstation`, `draw_workstation`, `shared_workstation`, `sleep_slot`, `eat_slot`, `rest_slot`, `together_slot`）。T2 原型工作站可一对一绑定旧资源ID；未来多台设备若要允许并行使用，需迁移为实例级资源，不直接删除旧字段。

`InteractionResolver.plan(actor_ids, action_def, apartment_snapshot) -> Dictionary` 返回目标、每人路径、槽位ID和需预留资源的并集（去重）。计划不写状态。实例资源 ID 如 `furniture:bed_01:slot:left`，设备锁如 `furniture:pc_01:device`；同一床的左右槽可分别占用，床本体无需独占锁，装修检查该家具任一槽/设备被预留即拒绝。联合行动必须为两人分配不同的站位，优先同一件适配双人家具，路径总代价最小，同分按稳定ID/槽位排序。原型候选数量很小，可枚举分配而非引入复杂匹配算法。

资源与角色的认领属于同一次事务：双方路径均可达、角色空闲、所有资源均可获得，才预留并进入准备阶段。失败不得先锁一半。使用现有 `ResourceReservations.try_reserve` 一次预留资源并集；结束/取消/失败/跨年由同一释放入口清理。

验收：两张同款床各有独立资源；同一槽不能被两人使用；双槽床可以两人同时睡；联合休闲必须有两个目标；任一目标不可达时不部分预留。实验显示路径与资源所有者。实验：`lab_interaction.tscn`。提交：`feat(t2): resolve furniture interaction targets`。

## 12. T2.8 · DepthSorter（遮挡和视觉规范）

**知识点**：画家算法、锚点、排序稳定性。**模式**：Strategy 风格排序规则。不要误认为普通 Y-Sort 可以自动解决所有大件家具遮挡。

- 地板固定底层；后墙独立；人物、家具立体部分放在同一 `DepthRoot` 下启用 `y_sort_enabled`。保持需要互相排序的视觉节点在兼容的 z_index 层级。
- 角色排序锚点是脚底；家具排序锚点依据前缘/遮挡分片，不按图片中心。贴图 Sprite2D 相对锚点偏移绘制，逻辑格坐标不因贴图尺寸改变。
- 单格家具先按投影 Y 排序；同值如需严格一致，使用稳定ID辅助排序（必要时自研排序层，不叠加互相冲突的 Y-Sort 与 z_index 规则）。多格桌/沙发用前后两片或沿格拆分遮挡，允许角色位于桌面前/后。循环遮挡场景在T2通过资产分片或限制布局解决，不开发通用几何遮挡求解器。
- 视觉规格暂定：tile64×32，透明PNG、四朝向占位图；每个家具数据记录脚底锚点、视觉偏移、占地和交互点。角色比例、正式分辨率、光影后续定稿。

验收：人物绕过桌子时前后遮挡正确；两角色同Y稳定；旋转家具后占地和视觉一致；多格家具不因单一图片中心导致明显穿帮。实验：`lab_depth.tscn`。提交：`feat(t2): add depth ordering and occlusion prototype`。

## 13. T2.9 · Simulation Integration（与 T1 集成）

**模式**：Adapter / Port（空间服务适配边界）、Facade（SimulationEngine）、Mediator（ActionScheduler）、State（行动状态）、Observer（提交后通知）。

### 13.1 行动生命周期

现有 `ActionExecutor.try_start` 会立即进入 RUNNING，现有 `step` 每 Tick 应用职业状态效果。不能只给人物播放一段走路动画，否则会发生隔空直播、躺在走廊睡觉等逻辑错误。

建议在 `ActionInstance.Status` 枚举末尾新增 `PREPARING`，保留既有枚举数值。新增 `accepted_at`（认领资源时间）、每人目标与路径、实际预留资源ID、`preparation_minutes`；保留 `started_at` 仅指正式执行开始。

```mermaid
stateDiagram-v2
    [*] --> PENDING
    PENDING --> PREPARING: 空间计划与资源预留成功
    PENDING --> RUNNING: 无空间条件或已在全部目标格
    PREPARING --> RUNNING: 全体抵达
    PREPARING --> CANCELED: 取消或跨年
    PREPARING --> FAILED: 目标失效且重规划失败
    RUNNING --> COMPLETED: 工作时长达到定义值
    RUNNING --> CANCELED: 取消或跨年
    RUNNING --> FAILED: 不可继续
```

PREPARING 期间人物算作忙碌，禁止同一角色再次认领行动；资源已预留；只有一般需求变化和逻辑移动，不增加 `progressed_minutes`，不应用 `effect_per_tick`。移动在 Tick 尾抵达后，下一 Tick 开始时切换至 RUNNING；若起点已在目标格，则可以在接受请求的 Tick 直接 RUNNING。双人行动以最晚抵达者为准；先到者等待，不单独结算联合行为。`action_started` 仅在 RUNNING 转换时发出一次，新增 `action_preparing`、`actor_arrived` 事件。

具体例：09:00 男主接到直播指令，路径5边、预算4边/Tick，09:00–09:10 为移动；09:10–10:10 执行60分钟直播；10:10释放资源。不是09:00开始工作，也不是把移动10分钟加进直播时长。睡眠同理，床位已预留不等于正在睡眠。

### 13.2 与现有接口的改动对照

| 现有文件 | 计划调整 |
|---|---|
| `action_def.gd` | 增加可选空间能力字段；保留原 `resource_ids` 与时长验证；snapshot 包含新字段 |
| `action_instance.gd` | 增加 PREPARING、目标/轨迹/实际资源、准备时间；snapshot 与终止判定覆盖新字段 |
| `action_executor.gd` | 支持 PENDING 或已确认抵达的 PREPARING 转 RUNNING；step 只接受 RUNNING；取消与失败覆盖准备期 |
| `action_scheduler.gd` | 注入可选空间端口；计划、预留、认领、移动及开始执行统一仲裁；忙碌查询覆盖准备期；睡眠查询仅 RUNNING |
| `simulation_engine.gd` | 增加装修命令验证和处理、空间快照、事件；保持时间顺序和防重入 |
| `simulation_controller.gd` | 保留原 2秒/Tick 和睡眠策略；验证双方 PREPARING 不算睡眠 |
| `action_catalog.gd` | 给 T2 场景行动定义填入空间能力；旧无空间测试保留 |

注意现有引擎会复制 ActionDef 等运行依赖：任何新增字段必须进入相应 copy/snapshot 路径，不能在注入时悄然丢失。T2 使用可选 `SpatialActionPort` 接口约定（GDScript基类或明确的鸭子类型契约，不要求外部框架）。无空间模式保留 T1 行为，用于现有测试；真实公寓场景必须注入真实端口，不能以无空间模式作为 T2 通过依据。

端口至少负责 `plan(...)`、`begin_preparation(...)`、`step_preparation(...)`、`clear_preparation(...)` 和 `snapshot()`；计划阶段只读，提交阶段必须重新验证布局版本。调度器持有唯一行动实例ID及 `ResourceReservations`，端口不自行创建另一套行动ID或扣减工作时长。`get_feasible_action_ids` 应排除不可达/缺少资源或交互槽的空间行为；Utility AI 仍然只生成请求，不能自行移动或绕过仲裁。

### 13.3 固定 Tick 顺序

保留当前引擎已有的“处理命令→到期日程→自主请求→尝试开始→需求更新→行动执行→时钟推进→事件提交”结构，扩展如下：

1. 处理命令（含装修、行动取消与请求），成功装修增加布局版本。
2. 校验仍在准备期的路径与目标，确认上一 Tick 已抵达者可正式开始。
3. 生成到期日程、自主请求；按现有优先级与稳定顺序仲裁。
4. 为可接受请求规划路径、一次性预留实际资源和人物；必要时直接 RUNNING。
5. 应用一般需求变化一次；推进准备期角色移动和 RUNNING 行动，每个实例每 Tick 只处理一次。禁止同一实例本 Tick 既消耗移动时间又获得一整 Tick 工作效果。
6. 处理完成/取消/失败释放；移动抵达只记录结果，正式开始在下一边界。
7. 推进唯一 GameClock；若跨年，取消准备中和执行中的所有活动、清除队列及资源，停止正常经营。保持 T1 终点只有一次 `year_finished` 且不产生正常2019年日/月事件的约定。
8. 发出提交后的快照和事件；UI不在事件回调中递归推进模拟。

日程 WAIT 的截止时刻沿用现有请求等待规则；T2 原型把成功预留并进入准备期视为接受日程，旅行时间不计入等待期限，另记实际开始时刻供后续迟到规则使用。SKIP 在认领失败时跳过，不自动绕过空间验证。人物移动造成的延误应在UI显示。

### 13.4 取消与装修冲突

- 移动中取消：保留已走到的逻辑格，清除路径，释放全部槽位/设备，后续请求从该格出发。
- 双人行动任一方取消：整个联合实例取消，双方清理，不留半个进行中的行动。
- 移动中的目标家具不能移动/删除，因为已预留；无关家具改变路径时需重算。若新路径不可达，结束为 FAILED 并释放。
- 装修命令与行动命令同 Tick 按已定义顺序处理；提交时必须重新验证。不允许通过 UI 直接修改家具位置绕过校验。
- `both_sleeping()` 仅双方实际 RUNNING 的 sleep 行动返回 true；若有人在路上、醒来、取消或年终则退出自动快进。不得另建夜间时钟。

### 13.5 事件数据

复用现有统一事件历史和 ID 分配。新增候选 `layout_changed`, `placement_rejected`, `action_preparing`, `actor_arrived`, `path_replanned`, `path_failed`。事件包含模拟时间、关联实例ID、actor IDs、结果与原因；不要将整个 Sprite 或 Node 存入事件。对逐格移动用快照轨迹而非每格生成永久事件，控制日志增长。准备期实际开始、完成和取消时间需明确，未来账本只消费正式完成事件。

实验：`lab_integration.tscn`。显示 T1 时间面板、双人路径、准备/执行状态、进度、资源锁及日志。提交：`feat(t2): integrate spatial actions with T1 simulation`。

## 14. T2.10 · Apartment Debug（可视化验收）

建议布局：左侧家具工具/选中实例，中央斜俯视公寓，右侧双角色状态和行动队列，顶部日期/暂停/倍速，底部事件日志。开发面板可显示格坐标、布局版本、交互点、路径、遮挡锚点、资源所有者；默认使用简单几何和文字区分，不依赖颜色识别。

操作：左键选中或确认摆放，R旋转，Esc取消预览，删除/移除按钮，右键或明确指令按钮用于取消行动。具体键位可在用户测试后调整；编辑模式不与角色指派混淆。自由移动命令若增加，作为只移动的调度任务走同一认领流程，不允许直接修改角色逻辑格。实验室可有明确的重置按钮重建整份模型，正式场景不允许用调试重置作弊。

保留 T0 bootstrap 的退出按钮与现有 `simulation_debug.tscn`，新增入口 `apartment_debug.tscn`，不要破坏 T1 调试能力。

### 14.1 人工验收清单

- [ ] 选中家具、放置、旋转、移动、移除；预览和提交结果一致，非法布局给出原因。
- [ ] 暂停时预览不改变真值；恢复/单步提交一次。
- [ ] 角色可被指派直播和绘画，同时走向不同工作站，抵达后开始。
- [ ] 同一共享电脑不能同时使用；释放后另一人可继续。
- [ ] 两人共同休闲，先到者等待，双方抵达后同步开始。
- [ ] 尝试搬动正在使用或已预约的家具，操作被拒绝。
- [ ] 移动中取消不瞬移，路径清除，资源释放。
- [ ] 修改无关布局导致路径重规划；不可能时明确失败。
- [ ] 单人睡眠不快进；两人抵达床位且开始睡眠才快进；一人醒来恢复常速。
- [ ] 暂停、不同倍速、相机移动缩放、不同窗口尺寸下显示正常；中文字体与文字可读。
- [ ] 人物经过家具前后遮挡正常；多格家具展示分片效果。
- [ ] 不制作正式人物立绘也能完成上述全部操作。

提交：`feat(t2): add apartment interaction debug scene`。

## 15. 自动化测试矩阵

| ID | 测试模块 | 必须检查 |
|---|---|---|
| P01 | 投影 | 正/逆映射、格中心、负坐标、边界、非零原点 |
| G01 | 网格 | 有效格、墙、占用、越界、稳定邻居顺序 |
| F01 | 家具 | 2×1、L形、四次旋转、槽位同步、定义不变 |
| F02 | 装修 | 越界/重叠/保护入口/角色在格/占用家具拒绝 |
| F03 | 装修事务 | 失败快照不变、版本只成功增1、旧预览重新校验 |
| F04 | 连通性 | 入口、人物、必要槽位不可被封死；最后必要目标不可删除 |
| A01 | A* | 最短代价对照 BFS、不可达、起终相同、固定同分顺序 |
| M01 | 移动 | 0/1/4/5/9边时长、无跳格、重规划、暂停 |
| I01 | 交互 | 同款实例独立锁、槽位互斥、预留原子性 |
| I02 | 联合行动 | 目标不同、等待最慢者、无半结算 |
| S01 | 时序 | 5边移动10分钟再直播60分钟，10:10结束，不提前扣状态 |
| S02 | 取消 | PREPARING/RUNNING 释放所有锁；双方共同取消 |
| S03 | 睡眠 | PREPARING 不算睡眠，双方RUNNING才快进，醒来停止 |
| S04 | 年末 | 2018-12-31 23:55准备中或执行中跨年，一次结束、零残留 |
| S05 | 重演 | 相同初始布局、命令顺序、Tick数及种子得到相同逻辑快照 |
| S06 | T1回归 | 原测试在无空间模式下保持原行为；新增字段复制完整 |
| S07 | 长时集成 | 带空间和自主AI的7天/30天模拟；最终跑全年，检查可达性、死锁、资源清理 |

S07不要求T2证明真实经济可生存，但需记录工作/吃饭/睡眠次数、饥饿和精力范围、行动失败原因、最长阻塞时间，不能仅检查数值被 clamp 在0～100。设定可解释的原型进食/睡眠活性断言，出现异常应修复或记录为阻塞项，不能默默删断言。确定性测试排除显示动画、墙钟和帧率数据；固定排序；如用随机，记录种子/状态。建议测试超时防护，避免测试失败后一直不退出。

现有 `game/tests/test_runner.gd` 以 Node 的 `test_finished(passed: bool)` 信号串行运行模块。新增测试沿用该协议，成功发true，失败发false；登记在 `TEST_SCRIPTS`。不要另建一个只测试T2、却遗漏T1的主入口。

Windows PowerShell（仓库根目录，路径换成本机实际控制台版）：

```powershell
$env:GODOT_BIN = 'C:\path\to\godot_console.exe'
.\tools\test.ps1
& $env:GODOT_BIN --path game res://scenes/apartment/apartment_debug.tscn
```

测试脚本已负责导入、启动与 runner；运行命令和实际退出码写入 `docs/DEVELOPMENT.md`。若只能使用 .NET 版，仍记录 Standard 未验；不能把无头通过当作图形验收。图形场景可在编辑器按 F6 检查。

## 16. 分阶段推进与设计模式复习

| 阶段 | 先写什么 | 独立实验 | 关键设计思想 |
|---|---|---|---|
| T2.0 | 投影与拾取 | lab_projection | Adapter、值对象 |
| T2.1 | 逻辑网格 | lab_grid | 封装、SSOT |
| T2.2 | 户型与基础视图 | lab_apartment | Model–View、Composite（场景） |
| T2.3 | 家具定义与实例 | lab_furniture | Type Object、Flyweight |
| T2.4 | 装修事务 | lab_placement | Command、Specification |
| T2.5 | 路径搜索 | lab_pathfinding | Strategy、图搜索 |
| T2.6 | 位置更新 | lab_movement | State、Observer |
| T2.7 | 交互目标与锁 | lab_interaction | Mediator、依赖注入 |
| T2.8 | 遮挡规则 | lab_depth | Strategy、画家算法 |
| T2.9 | T1联动 | lab_integration | Facade、Port、State |
| T2.10 | 最终调试UI与测试 | apartment_debug | Model–View、Observer |

设计模式不是必须创建大量接口或抽象类。若当前只有一种行为，用函数和数据实现同样的职责分离即可。Command 在此首先意味着“请求与执行分离”，不自动等于 Undo/Redo；Strategy 在此意味着“可替换算法”，不必为了它创建十个类；Type Object/SSOT/依赖注入也不是全部属于 GoF 23 种模式。

### T2.0 的第一道独立练习

1. 建立 `core/spatial/iso_projection.gd`，实现上文四个接口，不复制外部等轴地图教程的完整代码。
2. 创建 `scenes/labs/t2/lab_projection.tscn`，根节点 Node2D，脚本 `_draw()` 根据四个投影顶点绘制每格轮廓。
3. 鼠标移动时更新悬停格并 `queue_redraw()`，显示正/逆变换值；加非零原点和相机测试。
4. 编写 `t2_projection_test.gd`，测试指定数值与往返误差，加入现有 test_runner。
5. 检查通过后提交，不要同时开始家具和寻路。

## 17. T2 最终退出标准与文档更新

- [ ] T1 Standard 和人工验收已记录，旧测试没有回归。
- [ ] 2D公寓逻辑网格与投影可运行，至少6种原型家具、完整自由网格摆放流程。
- [ ] 两名角色可在室内寻路、使用家具、正确释放资源；实际交互点存在且可达。
- [ ] T1 调度、睡眠快进、跨年与确定性规则仍成立。
- [ ] 各模块实验场景和最终公寓调试场景可运行；自动测试、运行命令和未验证项均归档。
- [ ] `docs/ROADMAP.md`、`docs/ARCHITECTURE.md`、`docs/DECISIONS.md`、`docs/DEVELOPMENT.md` 更新；仅已验证的事项标记完成。
- [ ] 没有引入正式职业收益或家居购买货币系统；T3仍是下一里程碑。

待主创确认或原型验证：最终格尺寸和投影美术规范、正式户型、家具图层及朝向素材、步行预算、允许人物交错的观感、暂停装修是否需即时提交、以及日程迟到如何惩罚。本文建议 T2 不做多人联机实现，保持逻辑命令和状态分离，为后续扩展留空间。

## 18. 仓库依据与推荐阅读

- [现有路线图](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/ROADMAP.md)
- [设计决策](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/docs/DECISIONS.md)
- [T1 行动调度器](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/game/core/simulation/action_scheduler.gd)
- [T1 模拟引擎](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/game/core/simulation/simulation_engine.gd)
- [T1 行动执行器](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/game/core/simulation/action_executor.gd)
- [T1 资源预留](https://github.com/kono3bpencil4301/Wristful_Days/blob/main/game/core/simulation/resource_reservations.gd)
- [Godot 文档](https://docs.godotengine.org/zh-cn/stable/)：按实际安装版本查阅 Node2D、CanvasItem、Camera2D、TileMapLayer、AStarGrid2D、Resource、RefCounted。
- [Game Programming Patterns](https://gameprogrammingpatterns.com/contents.html)：Command、Flyweight、State、Observer、Type Object、Game Loop。

本文只完成规格设计，不修改远程仓库、不执行Godot、不宣称T2已通过测试。所有新接口和实验场景均为待开发事项。
