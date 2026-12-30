# 访达里的文件图标和标签

只想改窗口底图时用 `finder.png` 和可选的 `finder-dark.png`。想让文件夹、PDF、代码或图片更容易分辨时再加图标或标签。两项能各自使用。文件图标保存在所选项目的本机属性里，换系统明暗时它们不会自动换图。用一张在两种背景上都看得清的图，分别检查轮廓与文字。

## 不写配置也能做

在主题预览点「调整主题 → 文件图标与标签」，选一个类型，再点「用自己的图」。也可以从主题色板选颜色生成图标，直接填写标签。点「完成」回到预览。只想加标签就保留原图标。清除一类文件的设置，会从新副本里删掉这条规则。要撤回已经装到本机的效果，使用「撤销最近一次」或「恢复原貌」。

使用「做主题」或 `make` 时，单独放一张 `icon-pdf.png` 即可只改 PDF 图标。生成器把同目录下的 `icon-类型.png` 合入配置，保留同类型的标签。若同时写了 `color` 并放入对应 PNG，会提示二选一。用 `create --items` 或 `share --items` 时，需要在配置里写明所有随包的图片。

## 从三条规则开始

```json
{
  "format": "scene.items/1",
  "style": "paper",
  "rules": {
    "folder": {"icon":true, "tag":"灵感", "tagColor":"blue"},
    "pdf": {"color":"#AF5440"},
    "text": {"tag":"笔记", "tagColor":"green"}
  }
}
```

在同一目录放一张 `icon-folder.png`。文件夹将使用这幅图，PDF 由景匣绘制，笔记只加标签。图案可与桌面呼应，例如把桌上的信封画成文件夹，把航海日志的书签用在文档上。

- `icon: true` 表示读取同目录的 `icon-类型.png`。要求方形、单帧、128–1024 像素、每张最多 4 MiB。图标支持透明背景。文件里不接受路径。
- `color` 让景匣按色号绘制图标，与 `icon` 二选一。两者都省略时只处理标签。内置生成器可用 `glass` 或 `paper`，默认 `glass`，不会修改自带的图。
- `tag` 长度为 1–24 个可见字符，去掉两端空格和路径符号。可配 `tagColor`，可选 none、gray、green、purple、blue、yellow、red、orange。原先已有同名标签就保留。
- `rules` 至少一项。类型键有 `folder`、`pdf`、`image`、`text`、`document`、`spreadsheet`、`presentation`、`code`、`audio`、`video`、`archive`、`font`、`design`、`book`。只写要改的类型。按扩展名匹配，例如 Markdown 归入 text，SVG 归入 design。详见[规则结构](items.schema.json)。

## 先看明细，再应用

在主题预览里点「文件外观 → 选文件夹，预览改动」。选择只改图标、只改标签或同时改。核对实际文件名、旧标签和新标签。只读所选文件夹的第一层，最多检查 2000 项，每批最多改 100 项。只处理当前用户可读写的普通文件和普通文件夹，跳过隐藏项、链接、应用包、可执行文件和识别出的云端占位文件。建议先试一个本地样本文件夹。

命令行从 Skill 所在目录执行。将 `DIGEST` 替换为 plan 的 digest，将 `REVIEW` 替换为 review-items 的 review。路径和模式必须与预览一致。只改图标用 `icons`，只改标签用 `tags`，两者都改用 `both`。

```sh
python3 scripts/scene.py plan 主题.scenepack --only items
python3 scripts/scene.py review-items 主题.scenepack ./样本 --mode both --expect DIGEST
python3 scripts/scene.py apply 主题.scenepack --only items --expect DIGEST \
  --item-folder ./样本 --item-mode both --item-review REVIEW
```

真实文件的选择不会跟着分享，首页快速切换也不会自动重用这个文件夹。下次要换同一批文件时，再选一次范围。景匣会核对自己上次加的图标和标签，能确认归属的才会换掉。文件名、位置或属性变动时，先重新检查明细。遇到冲突保留现在的文件和恢复记录，不要手动删除资源分支。用 `undo` 退一批，或用「恢复原貌」退回原来的外观。手动移动、复制出去的文件要单独核对。
