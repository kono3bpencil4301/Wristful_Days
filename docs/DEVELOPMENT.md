# 开发与验证

项目目录为 `game/`，在仓库根目录运行：

```powershell
$env:GODOT_BIN = 'C:\path\to\godot_console.exe'
& $env:GODOT_BIN --path game --editor
& $env:GODOT_BIN --path game
.\tools\test.ps1
```

脚本依次执行 headless 导入、主场景短时启动和 `res://tests/test_runner.gd`（含冒烟、角色、PERSONA、行动、调度、AI、驱动与全年测试），任一命令失败即返回非零退出码。请将 `GODOT_BIN` 指向 console 可执行文件。也可单独运行：

```powershell
& $env:GODOT_BIN --headless --path game --editor --import
& $env:GODOT_BIN --headless --path game --quit-after 5
& $env:GODOT_BIN --headless --path game --script res://tests/test_runner.gd
```

T1 原型最初使用 Godot 4.7.2 stable .NET console 版检查，之后已用 4.7.2 stable Standard console 版通过无头回归。结果以本轮报告为准；图形显示、窗口缩放、中文字体及按钮交互需另行人工检查。

Git 跟踪场景、脚本、资源及 Godot UID 文件，忽略 `.godot/`、输出与本地秘密。`git lfs version` 显示本机 LFS 3.7.1；`.gitattributes` 对 PSD、PSB、WAV、FLAC 配置 LFS。使用前在自己的 Git 环境运行 `git lfs install` 并检查 `git lfs track`；协作者需要 LFS 才能取得完整文件。本轮不提交大文件。编辑源文件放 `source_assets/`，运行时资源放 `game/assets/`；引入第三方资产前记录来源和授权。

CI 工作流使用官方 Godot 4.7.2 Standard 发行包并核验 SHA-256，远程运行状态需查看 GitHub Actions；本地检查不能证明远程成功。不要提交密钥、个人绝对路径或生成缓存。

## 2026-12-03 本机验证记录

使用本机 Godot `4.7.2.stable.mono.official.ed1daf0bf` console 程序执行导入、启动、测试 runner 和调试场景无头启动。测试包含105,120 Tick全年不变量、364次日事件、11次月事件、1次年终事件；Standard 版未验证。图形窗口显示、中文字体及实际交互未人工检查。

## T2 开发与验证（2026-12-03）

本机 Godot 4.7.2 stable Standard console：在仓库根目录设置 `GODOT_BIN` 指向本机可执行文件后运行 `tools/test.ps1`。统一 runner 包含 T1 和 T2 投影、网格/摆放、A*、移动、交互、模拟集成测试。Standard 运行 runner 退出码 0；T1 全年 105120 Tick 通过，A* 与 BFS 比较 100 个固定地图通过。递归 Tick 测试有预期警告。

编辑器打开 `game/project.godot`，在文件系统中选择 `scenes/labs/t2/` 对应实验场景按 F6；`scenes/apartment/apartment_debug.tscn` 为公寓调试入口。投影实验显示映射；网格/寻路实验左键选择、右键切换障碍；家具/摆放实验左键放置、R旋转、Delete移除；移动实验点击目标、空格推进；集成场景提供暂停、单步、睡眠和取消。角色和家具是原创几何占位，非正式设计。

Standard headless 短时运行公寓场景、10 个 lab、角色及家具模板共 13 场景，均退出 0；仅证明加载及初始运行。交互实验可查看真实槽位、路径与锁；公寓调试入口支持部分行动和装修命令。鼠标悬浮预览已接入并通过逻辑测试；通用多格遮挡仍待人工验证；7天、30天和全年合成设施测试通过。八种占位家具定义不代表正式美术。所有视觉布局、按钮交互、遮挡与缩放均待人工验收。旧记录中 Standard 尚未找到的描述是当时状态。

七天自主测试使用合成完备设施，2016 Tick：主播直播64次、进食10次、睡眠7次；画师绘画74次、进食10次、睡眠7次。两人精力最低分别50.4和53.7，饥饿最高65.6和65.2，失败0次，已入队请求最长阻塞0 Tick。未入队的闲置不计入阻塞；此结果不证明正式场景及经济平衡。

### 分阶段验证状态

| 子阶段 | 自动检查 | 待人工确认或限制 |
|---|---|---|
| 投影 | 正逆转换、格中心与边界测试通过 | 编辑器拾取与缩放观感 |
| 网格、户型 | 可行走、占用及连通性检查通过 | 户型和镜头观感 |
| 家具与装修 | 旋转、占用、预览、事务、撤销及锁定检查通过 | 悬浮预览的实际操作与显示 |
| 寻路 | 100 个固定地图与 BFS 比较通过 | 路径显示观感 |
| 移动 | 多种长度和重规划测试通过 | 运动观感、暂停及倍速 |
| 交互 | 槽位、设备互斥、联合规划、不可达和无部分预约测试通过 | 实验的图形交互验收 |
| 遮挡 | 场景可加载 | 同 Y 稳定性与多格家具前后遮挡需人工确认 |
| T1 集成 | 睡眠、移动期间无收益、取消、路径失败和跨年清理测试通过 | 更多实际场景与长时测试 |
| 公寓调试 | 自动触发部分行动和装修按钮通过 | 鼠标、布局、文字、缩放和所有操作人工检查 |

上述通过均为无头自动测试，不能代替场景视觉验收。

30天合成设施测试（8640 Tick）通过：主播完成工作269次、进食43次、睡眠30次；画师分别316、43、30次；无行动失败，最长排队0 Tick，最长连续无行动分别16与1 Tick。合成设施与正式公寓布局不同。

新增场景资源检查：16 个 `.tscn` 可加载和实例化，9 个 `.tres` 可加载，未发现缺失依赖；此检查未将全部场景加入场景树。公寓、10 个实验和角色/家具模板曾分别短时无头启动。角色插值及交互实验的自动测试已加入统一入口。

全年空间自主模拟：Godot 4.7.2 stable .NET console，`--headless --path game --script res://tests/t2_autonomy_runner.gd -- --days=365`，105120 Tick、429.459 秒、退出码 0。主播直播3253次、进食525次、睡眠365次；画师绘画3841次、进食525次、睡眠365次；行动失败0，最长排队0 Tick，最长无行动分别17和1 Tick。精力范围分别49.1–100、53.6–100；饥饿范围0.4–68、1.2–66。该次为固定人格及合成完备家具，不能证明实际公寓或难度平衡。自行运行可将365改为30；常规测试只运行7天。

## T2.11 稳定化

`tools/test.ps1` 现额外检查所有 `.tscn` 和 `.tres` 的依赖、加载及场景实例化。真实公寓测试默认运行一天；30 天及全年通过 `res://tests/t2_real_apartment_runner.gd -- --days=30` 或 `--days=365` 独立执行，逐日统计写入 `user://`。测试结果、性能口径和人工验收步骤见 [T2 稳定化报告](tech/T2_Stabilization_Report.md)。

2026-12-04 真实公寓布局 1、7、30、365 天测试通过；逐日 CSV 及每次测试的时长、内存和年终状态见 [T2 稳定化报告](tech/T2_Stabilization_Report.md)。
