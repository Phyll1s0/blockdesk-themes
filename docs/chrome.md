# Blockdesk · Chrome

在解压目录中直接用浏览器打开 `newtab/index.html` 即可试用。搜索表单把提交的关键词发送到 Google。该页面不需要联网加载字体、背景或脚本。时钟使用设备时间。

## 选择需要的组件

把解压后的整个文件夹移到希望长期保留的位置。用 Chrome 打开 `chrome://extensions/`，开启「开发者模式」，点「加载已解压的扩展程序」。每次选中一个含 manifest.json 的子目录，不要选择最外层文件夹。Chrome 的受管设备可能禁止加载，建议直接使用本地预览。

1. `newtab/` 提供场景、Google 搜索框、时钟和快捷入口。打开新标签页，如果 Chrome 询问是否保留更改，请按你的偏好选择。录像店主题提供茶楼、日蚀、耳机猫、云上列车和海上雨夜。每次打开新标签页会换一张图，仅在本地记住下一张图的序号。右上角的双箭头可以手动切换。点四角图标可隐藏搜索和时钟，Esc 返回。这个组件没有网站权限，不会改你的默认搜索引擎或开机启动页。
2. `theme/` 是纯外观主题。改变标签和工具栏等区域的配色，附带原生新标签页背景。Chrome 版本、操作系统和对比度设置会影响具体色彩。可和 newtab 一起用。Chrome 同时仅启用一个外观主题。
3. `google-site/` 是可选项。Chrome 会请求 Google 网站的权限。仅在 www.google.com 根首页和 /search 注入 CSS，首页使用场景和按钮样式，结果页只装饰搜索栏。Google 的页面结构、地区域名和实验版本可能使部分样式失效。没有 JavaScript、后台服务或搜索词收集。该网站同源页面可以请求公开的 scene.png，勿使用私人照片。

## 撤销

在 `chrome://extensions/` 中停用或移除新标签页和网站样式。在 Chrome 的「设置 → 外观 → 主题」重置为默认主题，或换回先前的主题。移除后再删除本地文件夹。此下载来自 Blockdesk 项目，与 Google 及游戏发行方无隶属关系。

## 自己导出

在[仓库](../README.md)根目录运行下列命令。请使用新的输出目录。

```sh
python3 skills/blockdesk-theme/scripts/theme.py chrome Sixth.blockskin my-chrome
```

默认仅在识别出内置录像店底图时启用[画廊](art-directions.md)。加 `--gallery single` 可在各处使用自己的主题原图，`--gallery studio` 可搭配内置画廊。外观主题和新标签页在 Chrome 中分别使用 [Themes](https://developer.chrome.com/docs/extensions/develop/ui/themes) 与 [Override Chrome pages](https://developer.chrome.com/docs/extensions/develop/ui/override-chrome-pages) 接口。网页正文由各网站控制。
