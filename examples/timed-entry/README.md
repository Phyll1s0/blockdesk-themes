# 按时段选择锁屏和开门

这是一个 Mac 离屏实验。**景匣 1.10.3 仍然每包只带一段锁屏和一段解锁。** 这个目录用正式播放器验证多段视频能否按时段切换。运行实验不会安装屏保、修改时钟、切换墙纸或锁定 Mac。

## 哪一步能做到

| 时机 | 当前能力 | 还要解决什么 |
| --- | --- | --- |
| 等到空闲屏保启动 | [独立屏保](../fontaine/screensaver/)已支持按本地时间选白天、黄昏、夜晚，并在播放期间每分钟检查一次 | 只有在 Mac 实际启动该屏保时才生效。按锁屏键可能显示另一张系统墙纸 |
| 按锁屏键 | [本机图库](../../pack/README.md#按锁屏键就播放)可保存一至三段视频，选择其中一段作为系统航拍墙纸 | macOS 27 的这条路径依赖未公开的目录格式。当前由用户选择，尚未按钟点自动选片 |
| 验证成功进入桌面 | [景匣播放器](../../macos/Session/UnlockGate.swift)能预备首帧。本例用三段视频验证选择与解码 | 正式版需要把多段视频接入导入、预览、缓存、换包和恢复 |
| 重启后第一次输密码前 | 系统负责显示登录窗口及 FileVault 解密。景匣的登录项此时尚未运行 | 只在系统验证成功、桌面可用后播放。保留密码框、Touch ID 和系统设置 |

Apple 将[闲置屏幕保护程序](https://support.apple.com/zh-cn/guide/mac-help/mchl4b68853d/mac)、[随锁定和解锁播放动画的航拍墙纸](https://support.apple.com/zh-cn/guide/mac-help/mchlp3013/mac)和[启动时的登录窗口](https://support.apple.com/zh-cn/102675)分开处理。用户启用[文件保险箱](https://support.apple.com/zh-cn/guide/deployment/dep82064ec40/web)后，启动验证还涉及磁盘解锁。

## 怎样让门接上石桥

Linux 上的 [genshin-fedora](https://github.com/rockosdev/genshin-fedora/blob/main/Main.qml#L19-L24) 用同一个时段名取[背景](https://github.com/rockosdev/genshin-fedora/blob/main/Main.qml#L54)和[开门片段](https://github.com/rockosdev/genshin-fedora/blob/main/Main.qml#L80-L100)。第一次分界在 06:00，第二次在 12:00，18:00 起是夜景。门在显示登录表单之前打开。景匣的门接在 Mac 完成验证之后。

这个实验沿用[天空岛独立屏保](../fontaine/screensaver/Sky.m)三段模式的钟点。06:00 至 16:00 为白天，16:00 至 19:00 为黄昏，其余时间为夜晚。两段模式使用 06:00 和 18:00 作为分界。只有一段时全天播放同一段。

一次锁屏配一扇门。比如 18:59 锁屏，19:01 解锁，若系统仍在显示黄昏石桥，就沿用黄昏的门。等下一次锁屏再切夜晚。首选应当是系统实际选中的墙纸，时钟用于预先选片。正式版已有的包内 `entry` 优先于本机单张墙纸绑定的片段，参见[片段选择](../../macos/Session/UnlockGate.swift)。只给本机图库配三扇门，仍可能始终看到同一个包内视频。

枫丹与璃月的四时段桌面在 05:30、08:00、17:00、20:00 切换。这份桌面时间表和旧屏保的三段模式不同。后续可以由主题引用自己的时段，把清晨和白天指向同一组素材。缺少某个时段的素材时沿用该包默认片段。旧包仍按现有方式读取，主题切换时清掉上一套的预备帧。

## 复现

在仓库根目录运行。需要 macOS 14 或更新版本、Metal 和 Xcode 命令行工具。第一条命令用 FFmpeg 从仓库自带的海岸演示里截取三个不同的短片。第二种方法直接传入三段无声、无旋转、横向的 MOV 或 MP4，建议每段 0.5 到 6 秒。

```sh
bash examples/timed-entry/run.sh
# 或使用自己的片段
bash examples/timed-entry/run.sh day.mp4 dusk.mp4 night.mp4
```

[Probe.swift](Probe.swift) 调用景匣的 `GateReader`、`GateFilm` 和 `GateLatch`。它会读出每段的帧数，检查 Metal 首帧，模拟三个分界点前后、跨午夜、同一轮重复通知和未完成验证。这里的锁定与解锁事件由测试传入。通过测试只能说明选片、首帧和事件顺序可行，真实锁屏画面仍需另测。

要单独检查屏保，可用三段循环视频运行[屏保构建与测试](../fontaine/screensaver/README.md)。系统航拍的切换、备份和还原另用[临时目录测试](../../tests/scene_aerial.py)。
