# 景匣 ScenePack

一份素材包可以只带一张终端背景，也可以包含桌面与 Dock、访达、终端、Chrome 和动态锁屏。制作端负责素材、清单和校验，Mac 导入器负责预览、勾选、授权与撤销。每个包只含声明式数据。不会运行包内命令。

## 在 Mac 上试用

1. 用景匣打开本地 `.scenepack` 文件，点击左侧预览旁的组件名查看效果。双图桌面可预览白天和夜晚。Chrome 有多张图时，可用数字切换。
2. 勾选需要更改的项目，确认「导入所选」。已匹配的素材自动跳过。「需设置」或「不可用」的项目不影响选装其他部分。
3. 使用窗口底部的回转箭头撤销最近一批改动。若后续手动换过设置，导入器会尝试保留新值，按提示检查冲突。

| 组件 | 当前能做什么 | 限制 |
|---|---|---|
| 桌面与 Dock | 通过已装的湖畔工坊切换整套场景、热点和 Dock 主题 | 需要先安装并运行该宿主，旧桌面文件仍能作为输入 |
| 访达 | 用固定窗口背景组件加载一张图 | 切换仅在当前登录期间生效，不注入 Finder 或加入开机启动 |
| 终端 | 为默认和启动配置派生新样式，保留字体和 shell | 在新窗口查看，必要时正常重开终端，已有会话保持原样 |
| Chrome | 生成标签栏主题、新标签页、Google 样式三个本地目录 | 点击「查看文件」，在 chrome://extensions 用「加载已解压的扩展程序」分别选择所需目录。移除已加载的扩展也要在浏览器完成。工具不改浏览器的权限或个人资料 |
| 动态锁屏 | 可选的原生航拍缓存适配 | 仅适配 macOS 15 已下载和联动的「红杉国家公园日出」。会影响使用同一缓存的其他账户，系统更新可能还原。保持密码验证、FileVault、自动休眠与锁屏计时不变 |

无需管理员权限即可用普通组件。只有真正写入共享航拍缓存时，终端会通过系统 sudo 请求一次授权。景匣不接收或保存密码。以后恢复航拍是另一次独立操作。系统隐私权限或 Chrome 许可可能另有提示。

## 创作与开发

从源码根目录执行下列命令。需要 macOS 14 或更新版本、Xcode 命令行工具及 Python 3.9+。本机版是 Apple Silicon 本地签名构建，未做 Apple 公证。其他机器建议从源码编译。桌面宿主在仓库根目录，通过 `bash build.sh` 独立构建。

```sh
bash pack/build.sh /tmp/scene-release
/usr/bin/python3 -B tests/scene_pack.py
python3 pack/pack.py create evening.scenepack --name 暮色 --id evening --terminal night.png
python3 pack/pack.py check evening.scenepack
python3 pack/pack.py plan evening.scenepack
```

构建产物包括景匣应用与可独立安装的 scene-pack 创作 Skill。给 Skill 一句描述即可指定所需组件，例如「用我给的海边照片设计黄昏主题，只做终端和访达，文字偏暖，桌面和锁屏保持不变，先打包预览」。创作流程见 [Skill](../skills/scene-pack/SKILL.md)，数据布局见 [格式说明](../skills/scene-pack/references/format.md) 和 [JSON Schema](../skills/scene-pack/references/manifest.schema.json)。

无声素材可在支持硬件编码的 Mac 上用 `swift pack/encode.swift input.mov output.mov 1` 生成 10 位 HEVC 分层 MOV，再作为 `--lock` 输入。分层逻辑采用 [Apple VideoToolbox 的 BaseLayerFrameRate](https://developer.apple.com/documentation/videotoolbox/kvtcompressionpropertykey_baselayerframerate)，参考[解锁黑屏的原因分析](https://github.com/AlexisBCD/macos-custom-video-wallpaper-fix)。请连续进行两次手动锁屏与解锁，核实每次都能播放。

包内摘要检测内容损坏，不能证明作者身份。只使用可信来源的包。私有导入记录在 `~/Library/Application Support/Blockdesk Workshop/Packs/transactions`。请保留记录及原片备份，勿将该目录上传或打包。
