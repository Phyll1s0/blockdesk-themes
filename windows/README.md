# 景匣 ScenePack for Windows

基于 [Phyll1s0/scene-pack](https://github.com/Phyll1s0/scene-pack) 的 Windows x64 独立移植版 1.0.0。应用是带系统托盘、全局快捷键和原生文件对话框的 WinForms 程序。WebView2 绘制本地场景，主题引擎复用上游 Python 格式校验器。

## 安装、启动和卸载

在 Windows 11 x64 上开发及验证。程序需要 .NET Framework 4.8 和 [Microsoft Edge WebView2 运行时](https://developer.microsoft.com/microsoft-edge/webview2/)。运行时随程序附带 Python 3.12.10，不需安装 Python、Node.js 或 Mac 工具。截取无声短片需要 PATH 中的 `ffmpeg.exe` 和 `ffprobe.exe`。已安装的系统解码器决定不同视频格式能否播放，优先使用 H.264 MP4。

- 安装版运行 `ScenePack-Setup-x64.exe`，只安装到当前账户，添加桌面与开始菜单入口、主题包打开方式和 Windows 卸载入口。`--quiet` 用于静默安装。安装程序没有数字签名。首次安装不修改壁纸、登录项或第三方应用配置。
- 便携版将 `ScenePack-Windows-x64.zip` **全部解压**到独立目录，再打开 `ScenePack.exe`。请保留旁边的 DLL、runtime、engine、ui 和 Worlds。数据与安装版共用，同一用户只运行一个实例。`ScenePack.exe --tray` 直接启动到托盘。
- 关闭窗口默认隐藏到托盘。单击托盘图标返回，右击可正常退出。更新安装前先退出。需要卸载时先在「设置与恢复 → 恢复与退出」恢复原貌，退出后在 Windows 的「已安装的应用」中移除。便携版可退出后自行移除解压目录。已手动加载的扩展需要在浏览器内停用或删除。
- 安装目录为 `%LOCALAPPDATA%\Programs\ScenePack\Desktop`。偏好、主题、备份和日志在 `%LOCALAPPDATA%\ScenePack`，安装版升级和卸载时保留上一个目录到 `Removed`，不会递归清空用户数据。手动修改过的命令行入口会保留。

## 用一套主题试用

首次打开默认显示潮汐电台。点击灯塔、月亮、小屋和天线可试用终端、昼夜、文件柜与地图。按 `L` 切到星港总站，试站牌、车头、信箱和售票机。其他内置场景有方块原野、轨道天文台、纸间花园、黄铜工坊。

| 按键 | 操作 |
| --- | --- |
| `Esc`、`B`、`Tab`、`M` | 主菜单或返回、应用图鉴、八格轮盘、热点地图 |
| `1` 到 `8` | 启动对应快捷位。空位进入应用选择 |
| `L`、`E`、`,` | 主题库、文件柜、设置与恢复 |
| `T`、`H`、`F`、`F11` | 切换昼夜、切换提示、只看风景、全屏 |
| `Ctrl+O`、`Ctrl+S` | 导入主题、在创作台保存副本 |
| `Ctrl+Alt+A` | 从其他应用回到景匣。若冲突，依次尝试 S、J，实际组合在设置中显示 |

在应用图鉴里输入关键词，按回车启动首项。右键收藏或指定快捷位，拖到另一格可交换。图鉴读取本机开始菜单和商店应用。快捷位、排序、物件绑定和时段分别跟随每套主题。可在「这套场景」中选用右侧常用栏，或让景匣在所启动的窗口关闭后回来。多进程软件、提权程序和复用其他进程窗口的应用不一定能够跟踪。

在文件柜中选好目录和筛选条件后，点「生成主题快捷方式」。确认最多 100 个匹配到主题规则的项目，再选择生成位置。景匣会在新建的子目录里放置带图标的 Windows 快捷方式，标签会显示在快捷方式说明中。请保留配套的图标目录。快捷方式含本机文件路径，请勿随主题分享。移除这组快捷方式不会改动原文件。

双击或拖入 `.scenepack` / `.blockskin`，只导入副本。选择组件后可单独启用、联动换装或全套启用。未提供的视频会保留。仅预览时不启动本机应用，也不写入外观设置。切换历史保留最近 24 次组合。主题包中不含个人快捷位、应用列表、原文件路径或外部应用配置。

创作台可从图片、文件夹或现有主题开始。支持清晨、白昼、黄昏和夜晚图片，拖动及测试热点，设置动效、明暗配色、上下栏、文件图标和影片。保存为新主题后再导出完整包、轻量包、仅配色、指定组件或待机短片。完整导出保持原包字节，导出的包会先校验再移到目标位置。

## 与系统集成的范围

| 功能 | Windows 实现 |
| --- | --- |
| 主题格式 | v1–v4，部分 v5 布局仅在图鉴内预览。不能实现的必需组件会阻止启用，原包可保留。 |
| 桌面和 Dock | 独立互动窗口，可全屏、切换显示器、置底，选用底边呼出栏、右侧栏和前台描边。能带入部分 Win32 任务栏快捷方式，不会重排系统任务栏。 |
| 壁纸和文件 | 按显示器确认后更换静态壁纸，有原图记录和冲突检查。文件柜按类型显示图标、标签和深浅背景，原文件和资源管理器保持原样。 |
| 外部配色 | 可选 VS Code、Cursor、VSCodium、Windsurf、Antigravity、Windows Terminal。保留已有个人颜色，备份原始内容。如检测到后续修改，会保留外部改动并报告冲突。Codex 和 Slack 可复制颜色代码。 |
| 浏览器 | 可导出 Chrome 主题，或生成同步 Google 搜索及可选新标签页的本地扩展。目录在 `%LOCALAPPDATA%\ScenePack\Google`。首次需自行加载，浏览器配置由用户管理。 |
| 待机与进入动画 | 景匣在前台空闲时可循环播放 `lock`，Windows 解锁或登录后可播放 `entry`。登录启动、空闲播放、解锁播放均默认关闭。Windows 验证界面不变。 |

针对本地 JSONC 文件的备份位于 `Connections`。不要将该目录随主题分享。配置变化后可先备份当前文件，检查原始备份和现有版本，再决定如何合并。暂停外观会暂时恢复可管理的配色，保留关联。恢复原貌会断开这些关联、还原可恢复的壁纸并关闭登录启动。手动导入的主题需自行在对应软件中恢复。

## PowerShell

在包含 `ScenePack.exe` 的目录中使用 `.\scenepack.ps1`。已把 `%USERPROFILE%\.local\bin` 加入 PATH 的安装账户可直接使用 `scenepack`。

```powershell
.\scenepack.ps1 status
.\scenepack.ps1 list
.\scenepack.ps1 switch '星港总站'
.\scenepack.ps1 apps
.\scenepack.ps1 studio
.\scenepack.ps1 guide
.\scenepack.ps1 init '海岸 来信'
.\scenepack.ps1 make '海岸 来信' '海岸 来信.scenepack'
.\scenepack.ps1 check '海岸 来信.scenepack'
.\scenepack.ps1 open '海岸 来信.scenepack'
```

`off` 打开恢复页面，由用户确认要恢复的项目。使用 `uninstall` 可打开安装版卸载程序。遇到启动错误检查数据目录的 `ScenePack.log`，静默安装出错检查 `Setup.log`。

## 从完整源码构建

在仓库根目录执行。使用 Windows x64、PowerShell 7、Python 3.12、Node.js 20 或更新版本及 npm，C# 编译器取自 .NET Framework 4.x。首次构建需要联网下载锁定版本的 WebView2 SDK、Python 嵌入发行版、Lucide 图标和画布库。源码包不含私人账户数据和已生成的二进制依赖。

```powershell
.\windows\build.ps1 -RefreshWorlds
.\windows\test.ps1
.\windows\package.ps1 -TestInstaller
```

默认构建目录在仓库同级的 `winbuild`。`app` 是开发版，`packages` 是未签名的安装包和便携包。`-BuildRoot` 可选其他工作目录。打包总是创建独立发行目录，不会把验证脚本带进正式程序。`test.ps1 -WithInstaller` 依次运行主题服务测试、隔离界面测试和打包测试。

验证程序只在 `-Verify` 构建中存在。界面测试会只读枚举本机应用、显示器和任务栏快捷方式，使用隔离的偏好目录与模拟应用配置。界面截图和日志可能包含本机应用名，留在本地。安装测试使用临时账户目录，核对快捷方式、升级保留、移除与重新安装，不写系统注册表。

本分支复用上游 MIT 代码和原创示例，星港场景按项目矢量画面重新绘制。许可见 `LICENSE`、`licenses` 和 `runtime\LICENSE.txt`。外部主题的使用和再分发遵循各自的授权。
