# macOS 终端

「六分街 · 唱片」是 Apple 自带“终端”的原生描述文件。图案由 AppKit 绘制，右下角是暗色唱片，左侧保留深灰底，正文为暖白，光标为黄绿色。

在包含 `scripts/` 的目录运行。需要 macOS 和 Swift 命令行工具。建议先保存工作并正常退出终端，避免运行中的终端缓存旧设置。工具不会关闭任何会话。

```sh
swift scripts/terminal.swift test
swift scripts/terminal.swift apply
```

- `test` 仅在临时目录中检查两套不同的启动与默认配置、背景、颜色、恢复和手动修改保护。
- `apply` 从当前默认和启动描述文件复制设置，只在副本中替换外观，保留原字体、键盘、Shell 和启动命令。原本选择不同的两个描述文件时，会分别建立两个副本。若同名配置已存在，工具会停止，避免覆盖。
- 新窗口使用新默认设置。已打开的会话保持原样。终端如果仍沿用旧设置，保存工作后正常退出再打开。也可从「Shell → 新建窗口」手动选择「六分街 · 唱片」。新标签页若设置为继承当前窗口，则仍会沿用所在窗口的配置。
- 要单独预览，使用 `swift scripts/terminal.swift export my-terminal`，输出到新的目录。它只包含标准等宽字体、配色和本机生成的背景图，不复制个人设置。导出的描述文件包含指向本机图片的书签，分享时请分发生成脚本，让对方在自己的 Mac 上重新生成。

## 恢复

```sh
swift scripts/terminal.swift restore
```

工具会在 `~/Library/Application Support/Blockdesk Workshop/Terminal/` 保存背景和本机恢复记录。记录包含个人配置副本，勿上传或分享。恢复时只改回仍指向工坊的默认选择，保留后来手工修改过的配置。背景仍被工坊配置引用时会继续保留。

如果要手动改变字体、光标或背景，请参阅 [Apple 终端的文本设置](https://support.apple.com/guide/terminal/trmltxt/mac)。修改只影响 Apple 终端。其他终端模拟器和编辑器的集成终端使用各自的外观设置。
