# 腱鞘炎情侣日记

WristfulDays 是暂定项目代号。游戏计划以 2018 年的磁核市为舞台，让玩家同时管理同居的主播和画师，结合模拟经营与 Galgame。设计基线见 [GDD](docs/GDD.md)。

当前正在实现 T1 时间与角色原型：已具备固定步进时钟、双角色行动/日程、基础自主行为、睡眠快进和开发调试面板；仍无经济、家具、正式内容或存档。T1 的全年 headless 测试通过，但 Standard 引擎和图形交互尚未验收。目标平台为 PC / Steam；尚未进行发行平台验证。

在 Windows PowerShell 中，先将 `GODOT_BIN` 指向本机 Godot 4.x console 程序：

```powershell
$env:GODOT_BIN = 'C:\path\to\godot_console.exe'
& $env:GODOT_BIN --path game --editor
& $env:GODOT_BIN --path game
.\tools\test.ps1
```

`game/` 是 Godot 项目根目录，`res://` 相对于该目录。开发与验证说明见 [DEVELOPMENT](docs/DEVELOPMENT.md)；分层见 [ARCHITECTURE](docs/ARCHITECTURE.md)，决策与阶段见 [DECISIONS](docs/DECISIONS.md)、[ROADMAP](docs/ROADMAP.md)，模块摘要见 [design](docs/design/README.md)。`source_assets/` 保存可编辑源资产，与 `game/assets/` 中的运行时资源分开。
