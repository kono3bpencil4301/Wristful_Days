# 开发与验证

项目目录为 `game/`，在仓库根目录运行：

```powershell
$env:GODOT_BIN = 'C:\path\to\godot_console.exe'
& $env:GODOT_BIN --path game --editor
& $env:GODOT_BIN --path game
.\tools\test.ps1
```

脚本依次执行 headless 导入、主场景短时启动、`res://tests/smoke_test.gd`，任一命令失败即返回非零退出码。也可单独运行：

```powershell
& $env:GODOT_BIN --headless --path game --editor --import
& $env:GODOT_BIN --headless --path game --quit-after 5
& $env:GODOT_BIN --headless --path game --script res://tests/smoke_test.gd
```

本机发现 Godot 4.7.2 stable .NET 版，Standard 版尚未找到；需用 Standard 重跑以上检查，再确认版本。结果以本轮报告为准；图形显示和按钮交互需另行人工检查。

Git 跟踪场景、脚本、资源及 Godot UID 文件，忽略 `.godot/`、输出与本地秘密。`git lfs version` 显示本机 LFS 3.7.1；`.gitattributes` 对 PSD、PSB、WAV、FLAC 配置 LFS。使用前在自己的 Git 环境运行 `git lfs install` 并检查 `git lfs track`；协作者需要 LFS 才能取得完整文件。本轮不提交大文件。编辑源文件放 `source_assets/`，运行时资源放 `game/assets/`；引入第三方资产前记录来源和授权。

CI 尚未配置：先验证并固定 Standard 引擎版本及可信下载来源，再执行相同检查。不要提交密钥、个人绝对路径或生成缓存。

## 2026-12-03 本机验证记录

使用本机 Godot `4.7.2.stable.mono.official.ed1daf0bf` 控制台程序执行上面三条 headless 命令，导入、短时启动及冒烟测试退出码均为 0。该版本是 .NET 版，不能代替 Standard 版验收。图形窗口显示、中文字体及退出按钮的人机交互未验证。GDD 原文件与副本的 SHA-256 均为 `BA82888B017F71572B73600232BFF383A19A972D1F0803E99F5ACF3A4B55C800`。
