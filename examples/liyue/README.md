# 千帆归港

[在主题馆试用璃月](https://phyll1s0.github.io/scene-pack-themes/liyue/) · [下载完整版](https://github.com/Phyll1s0/scene-pack-themes/releases/download/liyue-1.9.1/Liyue-Full.scenepack) · [下载原版（无视频）](https://github.com/Phyll1s0/scene-pack-themes/releases/download/collection-01/Liyue.scenepack)

完整版和原版的桌面素材相同。完整版另带作者录制的白昼石桥锁屏和解锁开门，和枫丹共用同一组画面。仅供个人非商业使用，详见[素材说明](https://github.com/Phyll1s0/scene-pack-themes/blob/main/NOTICE.md)。

本目录提供制作原版的清单、配色和绘图程序。可以沿用它的结构，用自己的画做一套海港桌面。

## 准备 11 张静态 PNG

| 文件 | 画什么 |
| --- | --- |
| `dawn.png`、`day.png`、`dusk.png`、`night.png` | 四张同机位的横图。示例使用 1586 × 992。把主体、灯、船、书和宝箱放在相同位置 |
| `menu-dawn.png`、`menu-day.png`、`menu-dusk.png`、`menu-night.png` | 四张菜单近景。右侧放主体，左边约三分之一留给主菜单 |
| `traveler.png` | 方形头像。给圆形裁切留边 |
| `finder.png` 和 `finder-dark.png` | 访达的浅色和深色背景。文件名附近保留足够的明暗对比。终端共用深色画面 |

`zones.json` 的每个矩形依次记录左上角横坐标、纵坐标、宽和高，相对原始画面归一化。这里的灯切时段，空中楼阁开图鉴，港口的船开浏览器，向导开菜单，宝箱开访达。换构图时把七块区域移到自己的物件上。

地图是 `Chart.swift` 画的两张方形底图。清晨和白天用第一张，黄昏和夜晚用第二张。指针和位置由景匣叠加。上沿、Dock 和菜单徽记使用 `../BarArtwork.swift` 的 `liyue` 方案，保留应用自己的图标。

## 打包与检查

使用装有 Swift 命令行工具和 Python 3 的 Mac。在仓库根目录执行，替换第一项路径。输出文件须为新文件。

```sh
bash examples/liyue/build.sh "$HOME/Pictures/Harbor" "$HOME/Desktop/千帆归港.scenepack"
python3 -IB pack/pack.py wear "$HOME/Desktop/千帆归港.scenepack" --dry-run
```

第一条只构建并读回检查。第二条核对你的 Mac 上将要应用和收起的项目。双击打开时会预选「联动换装」，点按钮才写入。默认按本地时间在 05:30、08:00、17:00、20:00 换景。包里不包含系统墙纸、屏保或开门视频。

## 换成你的主题

同步修改 `manifest.json` 和 `build.sh` 里的名称、标识和版本。用 `palette.json` 改应用色板，用 `appearance.json` 改默认桌面动效。地图与首屏建议的格式见[联动入口和地图](../../skills/scene-pack/references/worlds.md#联动入口和地图)。示例标了 `local-only`，发布前请确认每份素材可以分发，并填写适用的许可。

## 重复切换测试

先用 `bash pack/build.sh 输出目录` 构建景匣。提供两份含桌面、上下栏、访达、终端和应用配色的不同主题，运行以下隔离测试。测试需要 Python 3.9 以上和 Swift，不改变正在使用的桌面。

```sh
python3 -IB tests/world_native.py "输出目录/景匣.app" 第一套.scenepack 第二套.scenepack
```

测试会检查 A → B → A → B → B、移除旧图层、仅暂停外观、连续两次恢复原貌及再次启用。测试用临时偏好和用户目录，真实访达进程、系统锁屏和登录项不参与。
