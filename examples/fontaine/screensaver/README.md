# 天空岛屏幕保护程序

这是一个独立的 macOS 屏保，用 [Screen Saver](https://developer.apple.com/documentation/screensaver) 和 AVFoundation 显示本地原片。画面居中等比铺满，超出屏幕的部分会裁掉。标题静图版在宽屏上保留下方文字，避开两侧残缺的移动端按钮。它没有输入框，也不接管登录、FileVault、密码或 Touch ID。锁定后何时出现屏保由 macOS 决定。它独立于 `.scenepack` 的航拍组件，无需改系统缓存。

## 构建并验证

需要 macOS 14 以上、Xcode 命令行工具和图形登录会话。在仓库根目录执行，输出目录必须是新的。以下例子使用随仓库提供的潮汐电台测试素材，项目不附带游戏素材。

```sh
bash examples/fontaine/screensaver/build.sh .build/sky-still demo/art/day.png
SKY_TEST_LOOP=1 bash examples/fontaine/screensaver/build.sh .build/sky-video demo/art/lock.mp4
bash examples/fontaine/screensaver/build.sh --title .build/sky-title demo/art/day.png  # 静图版「原神 · 点击进入」，可与「天空岛」共存
```

换成自己有权使用的本地文件即可。支持一张横向 PNG 或 JPEG，或一至三段各自仅含一条视频轨的横向 MP4。带音轨的文件即使音量为零也会被拒绝。请先确认素材里没有个人资料、账户信息或私密元数据。

```sh
bash examples/fontaine/screensaver/build.sh "$HOME/Downloads/Sky" day.mp4 dusk.mp4 night.mp4
```

| 按参数顺序提供的文件 | 本地时间 |
| --- | --- |
| 单图或单段 | 全天显示同一份素材 |
| 白天、夜晚 | 06:00 进入白天，18:00 进入夜晚 |
| 白天、黄昏、夜晚 | 06:00 进入白天，16:00 进入黄昏，19:00 进入夜晚 |

每次启动读取本地时钟，运行中每分钟检查一次。视频循环播放，加载期间显示从同一视频取得的静帧。

构建时先检查本地资源，再完成本机架构的临时签名和严格验签。无窗口测试宿主检查预览、缩放、时段切换、播放器进度和停止。设置 `SKY_TEST_LOOP=1` 会额外等待首段完整播放一轮。构建不会安装、启动系统屏保、锁定电脑或改动设置。测试通过仍需在当前 Mac 上自行确认实际锁屏效果。

## 选用和恢复

构建生成 `天空岛.saver` 和 `天空岛.saver.zip`。仅供本地使用，未做 Apple 公证。云同步文件夹可能向插件附加 Finder 属性，推荐在普通本地文件夹构建或解压并复核签名。

```sh
codesign --verify --strict --deep "$HOME/Downloads/Sky/天空岛.saver"
```

需要启用时，可双击插件按系统提示选择仅为当前用户安装，再到「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」选择「天空岛」并预览。若系统拒绝加载，请保留原屏保。恢复时先选回原屏保，再从 `~/Library/Screen Savers/` 移除该插件。[Apple 屏保设置说明](https://support.apple.com/zh-cn/guide/mac-help/mchl4b68853d/27/mac/27)
