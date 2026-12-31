# 在 Mac 上进入一套主题

想看车站主题的新版菜单、仓库、轮盘和设置，请看[07 频道的实机对照](channel-ui.md)。下文的安装链接指向已发布的 1.10.3。

从[主分支的源码安装](../README.md#安装景匣)景匣 1.10.3。在首页点「应用图鉴」，或在景匣桌面按 ⌃⌥A。先试试内置的[方块原野](../examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack)。点应用可以直接打开，右键能把它放进下方的快捷栏。换到[纸间花园](../examples/original-worlds/garden/garden-v4.scenepack)，再切回来，原来的八个位置会记住。

在图鉴点「回到场景」或「进入场景」。按 B 直接看全部应用。按 Esc 或点向导打开左侧主菜单，点名片右上角的铅笔可调整桌面控件和大小。[查看物件、地图和快捷轮盘的操作](mac-game-ui.md)。

## 想换多少，由你选

| 操作 | 结果 |
| --- | --- |
| 点主题名、拖入本地包、切换时段 | 在图鉴里试用。桌面和锁屏保持原样 |
| 点「切换到…」 | 按这台 Mac 上次记住的范围切换。只在用过「随包启用」或「联动换装」的主题上出现 |
| 在「仅预览」下点主题名 | 只试用，未写入设置 |
| 点「仅换桌面」 | 切换景匣的桌面、图鉴和随包提供的主题栏。会按本机偏好启动桌面与隐藏系统 Dock。可以勾选下次直接切换 |
| 在当前图鉴里撤销 | 还原刚才的快速切换。离开图鉴后可以在景匣的记录里撤销 |
| 主菜单 → 主题组件 | 对照包里的九类内容。未包含的项目不会因快速切换而被清掉 |
| 选择组件 | 核对整套主题，单独选应用配色、终端、浏览器、文件和视频。首次使用仍需对应应用或系统授权 |
| 按上次选择 | 适用于在本机记过其他组件或整套切换的主题。先核对是否可用，再确认启用。整套切换会收起未选择的受管效果。文件目标每次另选 |
| 在景匣首页点「暂停外观」 | 暂停桌面、访达背景、终端和应用配色，保留锁屏、屏保、登录项和开门开关 |
| 在景匣首页点「恢复原貌」 | 停用景匣效果，关闭登录自启和自动展开，保留主题库和编辑 |

自动进入的设置在「自动化与锁屏」。打开「登录后自动启动」，将「自动展开应用图鉴」选为「登录和解锁后」。登录是开始新的用户会话，解锁是回到现有会话。可以分别开启。已有开门短片会先播放，图鉴在下面准备。想停用自动展开，选「仅手动打开」。主题文件不能开启这些开关。

### 两套主题来回切换

第一次，双击带桌面的 `.scenepack`。在「随包启用」里看一眼要改的内容，点「一键启用」。第二套也这样做。以后在景匣首页点「切换」，或者在场景的主题菜单点「切换到…」。只想看效果就选「仅预览」。

| 你想怎么换 | 怎么选 |
| --- | --- |
| 有锁屏或进入视频就一起用，包里没有就保留 | 用「随包启用」。在支持当前账户动态墙纸的 Mac 上，锁屏和系统墙纸一起换。空闲计时、独立屏保和验证方式不变 |
| 只换桌面、上下栏、访达、终端和已经接入的配色 | 点「自己选组件」再选「联动换装」。它还会收起旧主题独有的访达、终端和应用配色 |
| 只改一两处 | 点「自己选组件」，只勾要改的项目。文件图标、标签和独立 Chrome 组件从这里设置 |
| 想回到安装前的桌面 | 首页点「恢复原貌」。想连应用一起移走，直接点「卸载景匣」，核对后确认一次。两种方式都保留主题包和录屏 |

点「应用配色」可看每个目标。编辑器会写入配色，保留原有自定义色。iTerm2 等会新增配置，首次需要在应用内选用。Google 搜索和新标签页共用一个扩展，首次在 Chrome 确认。新标签页优先使用包里的 [Chrome 专图](chrome.md)，没有时再跟随四时段桌面。若要同步 Codex，勾选连接并在 macOS 要求时授权。登录启动和悬浮栏是这台 Mac 上的选择，分享主题时不会带走。

[千帆归港示例](../examples/liyue/)展示了四个时段、两张地图、菜单近景和一套配色怎样装进一个包。新包可以建议先进入场景或图鉴。已经在本机改过的入口设置优先。第一次进入带建议的主题，景匣可以沿用本机的轮盘和排序。以后分别保存，不随包分享。

### 从应用回到场景

点主题名，勾选「这套主题先进入场景」。景匣默认也会勾选「关闭或最小化最后一个窗口后回到场景」。两个选项都能单独改。下次从物件、图鉴或快捷位启动应用，场景会留在它后面。只关掉两个窗口中的一个时，继续使用剩下的窗口即可。按 ⌃⌥A 可以提前回来。

景匣只在这次启动期间检查目标应用有没有普通窗口。它根据[前台应用变更](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification)和[窗口信息](https://developer.apple.com/documentation/coregraphics/cgwindowlistcopywindowinfo%28_%3A_%3A%29)判断，不取窗口标题、截图或文档内容。切换应用、切换桌面空间、睡眠或锁屏会取消这次返回。菜单栏工具、全屏独占窗口、把窗口交给另一进程的软件可能需要手动回来。主题文件不能开启这个偏好。

### 右侧常用栏和底部 Dock

常用栏显示轮盘的前四格。海港主题把它们排在右侧，本分支的车站主题排在右下角。打开「在应用右侧保留常用栏」后，切到别的软件，四个图标会留在主屏右边。点最上方回到场景，点最下方收起，再点屏幕右侧的小把手展开。每套主题分别记住开关、收起状态和收藏。锁屏、暂停桌面和退出景匣时，常用栏会收起来。

底部可以跟 Mac 共用应用顺序。点菜单栏里的景匣徽记，打开「Dock 与显示器 → 与 Mac Dock 双向同步固定和排序」。初次开启只读取系统列表。之后在景匣里固定、移除或拖动，也会修改这个 Mac 账户的程序坞，系统 Dock 可能短暂刷新。要直接使用系统程序坞，可在同一菜单取消「运行期间自动隐藏系统程序坞」。在 Mac 上改完顺序，回到桌面稍等几秒即可看到更新。

| 想做什么 | 在景匣里怎么操作 |
| --- | --- |
| 关闭应用，保留原来的固定图标 | 右键选「退出」。等应用真的关掉，运行指示才消失。没固定的图标会一同消失 |
| 以后不固定，当前继续使用 | 右键选「从两个 Dock 移除」。运行中的应用会显示到退出为止 |
| 同时关掉应用和取消固定 | 右键选「退出并从两个 Dock 移除」。如果取消退出，或六秒后仍在等待保存，保留固定图标 |
| 恢复景匣自己的排列 | 关闭双向同步。本机已经确认的系统 Dock 调整会保留 |

同步只处理已安装应用的固定和排序。访达由 Mac 管理，景匣把图鉴、桌面和收起按钮放在应用后面。文件堆栈、最近使用、最小化窗口和废纸篓仍由系统处理。景匣用 [macOS 的正常退出请求](https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate%28%29)并检查进程是否结束。不会强制结束应用。用户主动整理的固定项独立于主题，恢复主题时不会回滚。

系统 Dock 的固定列表使用 macOS 未公开的存储格式。同步默认关闭。启用后只在本机编辑当前账户的 `persistent-apps`，不会随主题导出。遇到受管理的列表、无法分辨的重复图标或新的排列冲突，景匣会停止这次修改并重读系统列表。

### 切换时段

右键景匣桌面可选「按主题时间自动换景」。在场景里点路灯或在地图中选时段只会临时预览。按 M 打开地图，点时钟回到桌面正在使用的时段。

## 两个平台共享什么

[Linux 的试验](https://github.com/Phyll1s0/scene-pack/blob/d5e4747fb26f09deb0ce5618bf9a91668845fe3c/docs/SKINPACK-NEXT.md)可以在独立的 Sway 会话内安排桌面、面板、应用列表和工作区。[实测截图](https://github.com/Phyll1s0/scene-pack/actions/runs/52806412047)来自测试用的合成器。Mac 这边用 AppKit 画景匣的窗口、上沿和 Dock，保留系统菜单。图鉴通过 [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace) 打开本机查到的应用。图标、位置和搜索都留在本机。

如果底包带有通用配色，清晨和白天用浅色，黄昏和夜晚用深色。用户在编辑器里改过的颜色会优先保留。仅预览不会向外部应用写入这些配色。

两边用同一份 [v4 规范](https://github.com/Phyll1s0/scene-pack/blob/d5e4747fb26f09deb0ce5618bf9a91668845fe3c/docs/skinpack-v4.md)和[校验代码](../pack/skinpack_v4.py)。文件仍叫 `.scenepack`。外层写 `scene.pack/4`，内部放一份 `base.scenepack`、清单与引用的静态 PNG。已有 v1 到 v3 包可直接打开。底包带桌面即可在图鉴中预览。图案可在多个时段复用，无需复制视频。

### 查看 Mac 兼容情况

在景匣的预览页点「主题兼容情况」或「查看必需项」，或用 `scenepack plan` 看每项的 `state`。下表说的是 v4 外层。底包里原有的功能可以单独启用。

| 组件 | Mac 1.8 的处理 |
| --- | --- |
| `desktop` | 底包有桌面且只声明背景时为 `native`。支持清晨、白天、黄昏、夜晚的本地时间表。指定其他样式时为 `partial` |
| `launcher`、`app-icons` | `partial`。图鉴读取主题的部分颜色、间距、外形、图案和图标。优先用作者画的图标，未指定时可用本机图标 |
| `dock`、`panel` | `partial`。景匣读取 Dock 底图和上沿徽记，其他几何与交互取决于底包及本机设置 |
| `terminal`、`file-manager`、`lock`、`entry` | `preserved`。保留外层声明。终端、访达、锁屏、验证后短片各自走底包的导入流程 |
| `toolkit`、`window`、`notification`、`control-center`、`boot`、`greeter` | `preserved`。保留作者数据，不更换第三方窗口、系统通知、控制中心、引导和身份验证界面 |

如底包没有桌面，依赖桌面的项目也只保留。作者写了 `required: true` 且本机无法完整实现时，景匣允许预览和收藏，阻止应用。文件在预览后被替换时也会要求重新核对。完整分享和原画短片保留外层。仅配色只导出色板。

[AppKit 外观](https://developer.apple.com/documentation/appkit/nsapplication/appearance)作用于本应用的控件。要改变别的软件内部，需要它提供接口，例如 [VS Code 配色](https://code.visualstudio.com/docs/configure/themes)和 [Chrome 主题](https://developer.chrome.com/docs/extensions/develop/ui/themes)。登录启动走 [Mac 登录项](https://developer.apple.com/documentation/servicemanagement/smappservice)。[FileVault 开机验证](https://support.apple.com/guide/security/volume-encryption-with-filevault-sec4c6dc1b6e/web)仍由系统处理。景匣不保存登录密码。

## 作者能自己摆放工具栏和应用吗

景匣 1.10.3 还可以读取 Linux 分支的 [v5 布局](https://github.com/Phyll1s0/scene-pack/blob/db1435e43bc83326da17af512bf148b7831a914e/docs/skinpack-v5.md)。把带桌面的 v5 文件拖到图鉴，就能在同一个 Mac 窗口里操作作者设计的工具栏、窗口、搜索和应用集合。按 Esc 清空搜索，再按一次收起窗口。左上角「应用图鉴」能回到标准入口。

可以将 Mac 预览和 [Linux 实机截图与原包](https://github.com/Phyll1s0/scene-pack/tree/e9efb20705d2f33cd43d52344042e46ad6488179/docs/native-layout-v5) 对照。实测的 [Wildcamp](https://github.com/Phyll1s0/scene-pack/blob/db1435e43bc83326da17af512bf148b7831a914e/examples/skinpack-v5/wildcamp.json) 使用底栏和四列背包，[Starbridge](https://github.com/Phyll1s0/scene-pack/blob/db1435e43bc83326da17af512bf148b7831a914e/examples/skinpack-v5/starbridge.json) 使用右侧控制台和列表搜索。两套布局都由同一个 [Mac 布局渲染器](../macos/World/WorldLayout.swift) 读取。内容太密时禁用该布局的控件，保留返回图鉴的入口。

Mac 不接管桌面工作区。工作区按钮置灰，边栏限定在图鉴内。两套示例都要求常驻布局，因此只能试用和收藏。作者明确允许布局缺省的包，仍可以按选择应用兼容的底包和背景。导入器不会擅自改作者的必需项。详见[怎样写 v5 布局](../skills/scene-pack/references/worlds.md#让作者自己排版)。

## 给作者和测试者

[用现有主题做一份四时段包](../skills/scene-pack/references/worlds.md)。以下命令只检查样例和提取预览，最后一条只查看本机的自动展开设置。

```sh
export PATH="$HOME/.local/bin:$PATH"
file=examples/original-worlds/orbit/orbit-v4.scenepack
scenepack check "$file"
scenepack world "$file" "$(mktemp -d)"
scenepack arrival
```

在装有 Xcode 命令行工具的 Mac 上，从仓库根目录运行下面的测试。原生测试会创建独立的偏好设置和临时应用。它检查应用启动、时段、搜索、快捷栏、切换和撤销，不会把你的当前桌面换成测试主题。

```sh
out="$(mktemp -d)"
bash pack/build.sh "$out"
bash tests/worlds.sh "$out/景匣.app"
python3 -IB tests/world_native.py "$out/景匣.app"
python3 -B -m unittest discover -s tests -p 'test_skinpack_v4.py'
python3 -B -m unittest discover -s tests -p 'scene_world.py'
```

另有两项需要在空闲、已解锁的 Mac 上手动启动的测试。第一项用隔离列表验证 Dock 双向更新和冲突处理，点按常用栏的按钮，并用临时应用验证退出、延迟退出和取消退出。第二项会短暂打开临时窗口，验证关闭、最小化、随窗口退出和主动切到第三个应用。它们只操作自己的临时应用，不会修改系统的固定排列。

```sh
bash tests/desktop_controls.sh
bash tests/world_return.sh examples/original-worlds/orbit/orbit-v4.scenepack
```
