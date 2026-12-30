# Chrome 外观

在[景匣 1.7](../README.md#安装景匣)中打开主题包，勾选 Chrome 并导入。已经导出过的主题可以直接点首页的「Chrome 外观」。

## 只想让 Google 颜色跟着主题换

在主题预览里点「应用配色」，选择 Google 搜索并应用。在首页「更多 → 应用连接」准备固定目录。在你实际用的 Chrome 个人资料里，按[加载本地扩展](https://developer.chrome.com/docs/extensions/get-started/tutorial/hello-world#load-unpacked)的步骤加载一次景匣的 Google 文件夹。命令行也可以用 `scenepack google --prepare` 查看目录。装过旧版单独的 Google 外观扩展时，先停用那一个，以免两套样式叠加。

以后只要新主题也选了 Google，回到 Google 首页或搜索结果页就会读到新颜色。也可以刷新一次。扩展只读取固定的本地配色文件，匹配 `https://www.google.com/` 和该域的搜索页。不会改账户、搜索请求和结果内容。撤销配色后扩展会去掉装饰，彻底移除扩展仍要在 Chrome 里操作。

## 从景匣安装

点「安装到 Chrome」。助手会用景匣自带模板核对三份目录。未通过核验时先检查文件内容，避免直接加载。

1. 在所需的 Chrome 个人资料窗口打开扩展页。若「打开扩展页」没有跳转，点「复制地址」，在地址栏粘贴并回车。请自行决定是否开启[开发者模式](https://developer.chrome.com/docs/extensions/get-started/tutorial/hello-world#load-unpacked)。受管理的浏览器可能禁止加载。关闭开发者模式可能导致未打包的扩展停用。
2. 每次只装一个组件。可以把组件行左侧拖进扩展页，也可点「协助加载」，让景匣尝试打开目录选择框并填入已核验的路径。后者需允许 macOS [辅助功能](https://support.apple.com/zh-cn/guide/mac-help/mh43185/mac)。在 macOS 27.3 上可以按应用请求，建议按 [Apple 的说明](https://support.apple.com/en-us/149699)仅选择 Google Chrome。更新本地签名的景匣后，系统可能要求再次授权。请确认目录后点「选择」，并按浏览器提示处理。景匣不会替你更改开发者模式或同意网站权限。
3. 若系统语言、浏览器版本或窗口切换使助手无法识别按钮，点行末的「…」复制路径，在 Chrome 手动点「加载已解压的扩展程序」，按 ⇧⌘G，粘贴、回车、确认。使用过程中请保留本地目录。移除浏览器中的组件后再撤销景匣导入。
4. 「已生成」只指本地文件。「检测启用状态」经确认后会打开 `chrome://extensions-internals/`，用辅助功能在内存中解析诊断页，按完整路径、组件类型、加载方式和注册状态匹配当前窗口的三项。页面可能包含其他扩展信息，景匣不保存或上传它。读不到时保留「未核实」，可在扩展管理页和「设置 → 外观」核对。检测结果只表示检测时的注册状态，网站访问权限和实际效果仍需分别检查。

## 选择要修改的位置

| 加载的目录 | 在哪里看效果 | 范围 |
| --- | --- | --- |
| `theme/` | 浏览器窗口 | 修改标签栏、工具栏和地址栏配色，原生新标签页使用茶楼背景。 |
| `newtab/` | 按 ⌘T 打开新标签页 | [茶楼与日蚀](art-directions.md)轮换，右上角双箭头换图，四角图标隐藏搜索和时钟，Esc 返回。 |
| `google-site/` | 刷新 [Google 首页](https://www.google.com/) 或搜索结果页 | 首页使用日蚀背景，结果页只装饰搜索栏。需要 Google 网站访问权限。 |

### 安装时隐藏新标签页底栏

景匣 1.3 默认勾选「安装后自动隐藏页脚」，取消勾选后会记住选择。在允许景匣控制 Chrome 的情况下，保持安装窗口打开，用「协助加载」安装新标签页，或将对应组件从景匣直接拖到当前 Chrome 的扩展页。也可以从助手点「打开扩展页」，留在同一窗口手动加载。请照常确认文件夹和 Chrome 的「保留更改」提示。

景匣在同一 Chrome 窗口检测新标签页组件的扩展 ID。确认加载后，它会打开新标签页，核对页面属于当前主题，再通过 Chrome 自定义面板关闭页脚。若已安装同一套新标签页，安装标签栏时也会在识别到主题安装提示后检查。只导出文件、仅载入 Google 外观或取消选择不会触发。关闭自动功能只会停止后续操作，不会反向打开页脚。

开关属于当前 Chrome 个人资料。没有授权、安装提示无法识别、切换到其他窗口或浏览器策略限制时，自动操作可能无法完成。可用「隐藏页脚」重试，或右键点击页脚选择隐藏。要恢复可从「自定义 Chrome → 页脚」打开。详见 [Chrome 帮助](https://support.google.com/chrome/answer/11032183?hl=zh-Hans)。

## 加载

1. 把解压后的文件夹放在打算长期保留的位置。用目标 Chrome 个人资料打开 `chrome://extensions/`。
2. 开启「开发者模式」，点「加载已解压的扩展程序」。选中表格里对应的子目录，里面应有 `manifest.json`。
3. 每次加载一个组件。若 Chrome 提示确认新标签页或网站权限，请查看提示再决定是否保留。受管理的浏览器可能限制加载。

**打开 Google 没有变化时**，检查 `google-site/` 是否已启用且允许访问 `www.google.com`，再刷新原网页。只安装 `newtab/` 会影响新标签页。地区域名、页面结构变化和 Google 的界面实验可能影响效果。

新标签页只在本地记住下一张图的序号，提交搜索时将关键词发送给 Google。它不申请网站访问权限，也不改默认搜索引擎和启动页。网站组件只在 `https://www.google.com/` 和 `/search` 注入 CSS，不含 JavaScript 或后台服务。该域名的页面可以请求 `scene.png`，请勿使用私人照片。

## 恢复

在 `chrome://extensions/` 停用或移除新标签页和 Google 样式组件。到「设置 → 外观 → 主题」恢复默认主题，或换回先前的主题。移除后再删除本地目录。

## 从源码导出

在[仓库](../README.md)根目录运行，使用一个新的输出目录。

```sh
python3 skills/blockdesk-theme/scripts/theme.py chrome Sixth.blockskin my-chrome
```

默认通过底图内容识别录像店主题。其他主题沿用自己的底图。追加 `--gallery single` 可固定使用主题原图，`--gallery studio` 可使用内置的茶楼与日蚀。接口说明见 Chrome 的[外观主题](https://developer.chrome.com/docs/extensions/develop/ui/themes)和[替换浏览器页面](https://developer.chrome.com/docs/extensions/develop/ui/override-chrome-pages)。

## 旧版示例

[茶楼与日蚀 v0.10.0](https://github.com/Phyll1s0/scene-pack/releases/tag/v0.10.0) 的独立 Chrome 包解压后，可以打开 `newtab/index.html` 预览。

![茶楼与日蚀](scenes.png)
