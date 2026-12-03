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

T1 原型使用 Godot 4.7.2 stable .NET console 版进行 headless 检查；Standard 版尚未验证。结果以本轮报告为准；图形显示、窗口缩放、中文字体及按钮交互需另行人工检查。

Git 跟踪场景、脚本、资源及 Godot UID 文件，忽略 `.godot/`、输出与本地秘密。`git lfs version` 显示本机 LFS 3.7.1；`.gitattributes` 对 PSD、PSB、WAV、FLAC 配置 LFS。使用前在自己的 Git 环境运行 `git lfs install` 并检查 `git lfs track`；协作者需要 LFS 才能取得完整文件。本轮不提交大文件。编辑源文件放 `source_assets/`，运行时资源放 `game/assets/`；引入第三方资产前记录来源和授权。

CI 尚未配置：先验证并固定 Standard 引擎版本及可信下载来源，再执行相同检查。不要提交密钥、个人绝对路径或生成缓存。

## 2026-12-03 本机验证记录

使用本机 Godot `4.7.2.stable.mono.official.ed1daf0bf` console 程序执行导入、启动、测试 runner 和调试场景无头启动。测试包含105,120 Tick全年不变量、364次日事件、11次月事件、1次年终事件；Standard 版未验证。图形窗口显示、中文字体及实际交互未人工检查。
