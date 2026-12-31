# 在星港总站和方块原野之间切换

[看 25 秒短片](screens/preview.mp4) · [查看星港总站的主题配置](../../examples/roscaelifer/) · [在 Mac 上试用](../../docs/mac-worlds.md)

![星港总站的黄昏桌面](screens/station-dusk-scene.webp)

在仓库副本里双击 `demo/channel/index.html`。先点站牌打开主菜单，再点上方的「方块原野」。页面保持在主菜单，方便比较相同操作在两套主题中的位置。也可以点钟面换时段，或用「显示可点位置」找入口。

| 操作 | 预览中的效果 |
| --- | --- |
| Esc | 打开主菜单，或退回场景 |
| B | 打开或收起应用列表 |
| M | 打开或收起地图 |
| 左右方向键 | 切换主题，保留当前页面和时段 |
| 轮盘按钮 | 查看八个快捷位。点过场景后，下一次 Tab 也能打开轮盘 |

预览来自 Mac 版的原生画布。它只在浏览器里展示画面和切换效果，使用固定的系统应用示例，不会启动程序、读取你的应用清单或更改系统设置。短片里的锁屏是另做的[可选列车视频](../../examples/roscaelifer/#试试带锁屏视频的版本)。进场画面由景匣的 07 频道渲染器生成。系统验证仍由 macOS 处理。

## 发给朋友

在仓库根目录执行下面的命令。用 Python 3.9 或更高版本即可，导出的一个 HTML 文件包括全部预览和短片。对方可以离线打开。

```sh
python3 demo/channel/share.py ./ScenePack.html
```

## 从源码重新生成

需要 macOS 14 或更新版本、Swift、Python 3.9 或更新版本、cwebp，以及带 libx264 的 ffmpeg 和 ffprobe。短片的频道切入需要支持 Metal 的 Mac。输出目录请用新名字。

```sh
bash demo/channel/export.sh ./rendered
```

`Capture.swift` 在独立偏好设置中载入两套公开主题，调用原生键盘处理逻辑，保存五个页面在四个时段的画面和按钮坐标。`frames.py` 仅压缩演示副本并合并重复画面，原主题包保持原样。把生成的目录作为 `screens` 与 `index.html`、`player.js`、`player.css` 放在同一目录，即可离线查看。

已有 Playwright Core 和 Chromium 时，可从仓库根目录运行 `node tests/channel_demo.cjs` 检查 40 种组合、按钮、键盘、短片和窄屏布局。设置 `CHANNEL_FILE` 可以用同一组检查验证单文件演示。
