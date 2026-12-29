# Chrome 外观

[下载 v0.10.0](https://github.com/Phyll1s0/blockdesk-themes/releases/tag/v0.10.0) 中的 Chrome 包。解压后，打开 `newtab/index.html` 可直接预览。预览不会改变浏览器设置。

![茶楼与日蚀](scenes.png)

## 选择要修改的位置

| 加载的目录 | 在哪里看效果 | 范围 |
| --- | --- | --- |
| `theme/` | 浏览器窗口 | 修改标签栏、工具栏和地址栏配色，原生新标签页使用茶楼背景。 |
| `newtab/` | 按 ⌘T 打开新标签页 | [茶楼与日蚀](art-directions.md)轮换，右上角双箭头换图，四角图标隐藏搜索和时钟，Esc 返回。 |
| `google-site/` | 刷新 [Google 首页](https://www.google.com/) 或搜索结果页 | 首页使用日蚀背景，结果页只装饰搜索栏。需要 Google 网站访问权限。 |

若 Chrome 在新标签页下方另加一条扩展名称栏，点右下角「自定义 Chrome」，在「页脚」中关闭「在“新标签页”页面上显示页脚」。这是 Chrome 个人资料的选项，扩展不会自行修改。可从 Chrome 菜单再次打开自定义面板。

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
