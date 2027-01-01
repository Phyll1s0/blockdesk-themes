# Chrome 外观

## 切主题时，让三处一起变

想让 Google 首页、结果页的搜索框和新标签页一起换，安装一次同步扩展就够了。要单独换 Chrome 原生标签栏，见下方的固定主题。

1. 在主题预览的「应用配色」选中 Google 搜索并应用。打开「更多 → 应用连接」。
2. 打开「新标签页跟随主题」，就能用主题里的浏览器专图。保持关闭时，景匣只为 Google 网页配色。切换这项选择后，需要在 Chrome 重新加载一次。
3. 在要用的 Chrome 个人资料里开启开发者模式，点击「协助加载」，核对选中的文件夹为 `Google`。也可以从「打开目录」把文件夹拖进扩展程序页面，无需把应用控制权交给景匣。详见 [Chrome 加载本地扩展的说明](https://developer.chrome.com/docs/extensions/get-started/tutorial/hello-world#load-unpacked)。
4. 打开新标签页。如果出现是否保留新标签页的提示，确认是「景匣 · Google 与新标签页」后再选择。首次协助加载时可勾选「自动隐藏新标签页底栏」。景匣只在收到加载信号后检查自己对应的新标签页。
5. 点「检查启用状态」。检查的是当前窗口所在的个人资料、实际文件夹和扩展版本。「上次检查已启用」只表示上次核验的结果。若 Chrome 仍显示旧页面，在扩展页停用之前的「景匣 · Google 外观」及「景匣 · 新标签页」，保留标签栏主题。更新扩展后先重新加载，刷新一次已打开的旧页面。

常规切换无需重装。保持一个新标签页和一个 Google 页面打开，再换一套含应用配色的主题。回到页面，检查搜索框、背景和时段。新标签页的图标位置留空，扩展管理页显示几何图标。从同步扩展 1.3.0 起，新标签页保留 Google 标题、搜索框和 YouTube、云端硬盘、日历、翻译、地图五个入口。右上角可以隐藏控件，按 Esc 恢复。

**浏览器可以有自己的画面**。在景匣导入时勾选 Google 配色，保存到主题库。带 Chrome 图片的包按顺序使用 `chrome/1.png` 到 `chrome/3.png`，有多张时可点右上角切换。只想用专图，无需另装固定主题或旧版新标签页。没有专图时，景匣会沿用当前同一套配色的四时段桌面图。两者都没有就只显示配色。桌面临时预览的时段不会写回浏览器。命令行导入需加 `--remember` 才能从收藏读取专图。

要从命令行做同一件事，可用 `scenepack google --prepare --newtab` 准备带新标签页的目录，或用 `scenepack google --prepare --search-only` 只保留网页配色。执行 `scenepack google` 查看本地文件状态，浏览器是否启用要在 Chrome 中核对。

### 哪些信息会离开本机

扩展匹配 `https://www.google.com/` 和该域名的搜索结果页。网页只接收五种颜色。图片、主题名和时段表仅供本地新标签页使用。新标签页上的搜索框用普通表单，提交时才把输入交给 Google。扩展不申请历史记录、管理其他扩展或读取所有网站的权限。停用配色时，页面会收起装饰。需要恢复 Chrome 自带的新标签页时，关闭该选项再重新加载，或在 Chrome 停用扩展。

### 标签栏和地址栏

Chrome 的[原生主题](https://developer.chrome.com/docs/extensions/develop/ui/themes)由静态资源定义，没有运行脚本的入口。[管理扩展的接口](https://developer.chrome.com/docs/extensions/reference/api/management#method-setEnabled)还可能要求用户操作和浏览器确认。景匣保留当前标签栏和地址栏，页面上的搜索框跟随主题。隐身窗口受 [Chrome 对替换页面的限制](https://developer.chrome.com/docs/extensions/develop/ui/override-chrome-pages)。

## 只安装某一套固定外观

用景匣打开主题包，勾选 Chrome 并导入。已导出过的主题可以直接点首页的「Chrome 外观」。只需要标签栏时，只安装对应目录。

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
python3 skills/blockdesk-theme/scripts/theme.py chrome macos/Resources/Sixth.blockskin my-chrome
```

默认通过底图内容识别录像店主题。其他主题沿用自己的底图。追加 `--gallery single` 可固定使用主题原图，`--gallery studio` 可使用内置的茶楼与日蚀。接口说明见 Chrome 的[外观主题](https://developer.chrome.com/docs/extensions/develop/ui/themes)和[替换浏览器页面](https://developer.chrome.com/docs/extensions/develop/ui/override-chrome-pages)。

## 旧版示例

[茶楼与日蚀 v0.10.0](https://github.com/Phyll1s0/scene-pack/releases/tag/v0.10.0) 的独立 Chrome 包解压后，可以打开 `newtab/index.html` 预览。

![茶楼与日蚀](scenes.png)
