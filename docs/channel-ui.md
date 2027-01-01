# 07 频道的七个页面

这个 Mac 预览分支用《绝区零》的玩家录像研究布局和操作。点下面的时间可以从对应片段开始看。文中的景匣截图来自项目自带的「星港总站」，使用系统示例应用。游戏录像和音频都留在原站。

[在 Mac 上试操作](../demo/channel/#在-mac-上试操作) · [看 25 秒演示](../demo/channel/screens/preview.mp4) · [给自己的主题选择页面](../skills/scene-pack/references/worlds.md)

## 先看站台，再按 Esc

| 站台 | 车厢菜单 |
| --- | --- |
| ![右上是地图，四个常用应用在右下](../demo/channel/screens/station-dusk-scene.webp) | ![中间留给近景，入口在底边和右侧](../demo/channel/screens/station-dusk-menu.webp) |

对照[罗斯凯利法街区 00:41](https://www.youtube.com/watch?v=KAsL00ZXnPY&t=41s)和[3.4 日常录像 06:55](https://www.youtube.com/watch?v=DvFPFntEItk&t=415s)，移动时画面中央很空，视线往右上找地图，往右下找常用动作。景匣把轮盘前四格放到右下。指过去才显示名称，蓝点表示正在运行。切去其他应用后，仍可在右侧保留可折叠的常用栏。

看[打开菜单 10:11 至 10:18](https://www.youtube.com/watch?v=DvFPFntEItk&t=611s)。慢放时，先看见近景，稍后才出现顶栏、右边的胶片和底部图标。景匣在第一帧铺满主题给的近景，再用约 0.15 秒显示操作。开启减少动态效果或低电量模式时直接显示。顶栏写的是示例应用总数和运行数。底栏的 12 个入口可以用左右键选择，上下键进入右边三张卡片，退回时仍停在原来的入口。

新手流程中可用功能较少，[这一段 00:04](https://www.youtube.com/watch?v=DKohJ4Qjhqo&t=4s)底部只有四个图标。12 是景匣在当前功能集下的选择，游戏版本、任务进度和输入设备都会影响实机画面。

## B 打开仓库，M 打开地图

| 应用仓库 | 场景地图 |
| --- | --- |
| ![九列应用，右侧详情上方是分类](../demo/channel/screens/station-day-inventory.webp) | ![灰色街区图与区域信息列表](../demo/channel/screens/station-day-atlas.webp) |

看[中文驱动盘页 00:16](https://www.youtube.com/watch?v=kOa631TbJNc&t=16s)、[英文驱动盘页 00:09](https://www.youtube.com/watch?v=YEoKdOz1_sI&t=9s)和[材料页 00:16](https://www.youtube.com/watch?v=-9kxHvk_kjU&t=16s)。这几段都能看到左侧九列、四行物件，右侧上方是图标分类，下面是当前物件的详情。景匣保留应用原图和名字，框线跟着选中项走。右侧可以看到应用有没有在运行、排在轮盘哪一格、是否固定在 Dock。搜索和方向键按同一行宽移动。

再看[街区地图 00:02](https://www.youtube.com/watch?v=KAsL00ZXnPY&t=2s)。缩放时区域列表留在右边，左边的浅灰建筑衬出彩色标记。景匣沿用主题自带的静态地图，每个标记和右边的一行共用同一个动作。用方向键选位置，回车使用。实机里的地图缩放和路线导航没有加入这个预览。

## Tab 打开轮盘，点空位添加

| 切换应用 | 编辑位置 |
| --- | --- |
| ![当前扇区亮黄，街区仍在后面](../demo/channel/screens/station-night-wheel.webp) | ![左边选应用，右边选要编辑的位置](../demo/channel/screens/station-night-picker.webp) |

[手柄录像 00:37 至 00:46](https://www.youtube.com/watch?v=FN9o8Vw6eMA&t=37s)里，轮盘浮在街区上，只有当前方向亮起。进到[编辑页 00:46](https://www.youtube.com/watch?v=FN9o8Vw6eMA&t=46s)，候选项和八个位置同时可见。[键鼠设置 00:27](https://www.youtube.com/watch?v=zHz0Yn_PN6s&t=27s)还可以核对 Tab 键的用途。

景匣保留数字 1 到 8 的原有顺序。轮盘打开后，背景上的小地图只用来辨认位置。点空位或右键点已有应用，可以搜索候选项。点右侧扇区或按 ⌘1 到 ⌘8 可以换目标位置，搜索词会保留。点应用才会保存。若两个位置都有应用，就交换。按 Esc 取消，右键或换格本身不会启动应用。

## 设置按用途分组

![左边选场景、快捷轮盘或按键说明，右边操作](../demo/channel/screens/station-day-settings.webp)

对照[键鼠设置 00:15](https://www.youtube.com/watch?v=zHz0Yn_PN6s&t=15s)、[图形设置 00:19](https://www.youtube.com/watch?v=DKohJ4Qjhqo&t=19s)和[手柄设置 00:49](https://www.youtube.com/watch?v=FN9o8Vw6eMA&t=49s)。入口在左边，当前分类亮黄，参数和按键靠右排列。景匣提供「场景显示」「快捷轮盘」「按键说明」。在快捷轮盘页点一行，编辑完成会回到这一页。

## 给主题作者

这些界面已随 Mac 版 1.11.0 发布。旧包继续使用 `interface` 里的 `transit`、`broadcast`、`storage`、`segments` 和 `rack`，无需升级格式。可以只选其中一项。具体字段和图片位置见[车站示例](../examples/roscaelifer/)。上面的录屏时间用来复查操作，别把时间点、个人偏好或应用清单写进主题文件。

在试用窗口先调轮盘，再切去另一套主题，最后切回来。正式桌面、外部软件和锁屏需要单独验证。浏览器预览只演示切页，应用列表里的搜索和编辑请在 Mac 试用窗口操作。
