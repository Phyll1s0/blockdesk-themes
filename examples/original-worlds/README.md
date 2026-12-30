# Three original worlds · 三套原创主题

这些是离线创作器的真实输出，不是手工画出来的安装器/桌面运行截图。每套提供已验证的 v3 与 v4 两个版本、可复现的 recipe、四时相和真实图标/上下栏联系表、设计 tokens、校验报告。v4 文件须用集成 v4 注册表的版本读取；旧 Mac 1.7 使用 v3。包内没有脚本、用户路径、权限、登录认证、游戏素材或音乐。

| 主题 | 作品 | 兼容 v3 | 扩展 v4 |
|---|---|---|---|
| Orbit Observatory / 星环观测站 | [预览](orbit/artwork-preview.jpg) | [下载](orbit/orbit.scenepack) | [下载](orbit/orbit-v4.scenepack) |
| Paper Garden / 纸上花园 | [预览](garden/artwork-preview.jpg) | [下载](garden/garden.scenepack) | [下载](garden/garden-v4.scenepack) |
| Brass Atelier / 黄铜工坊 | [预览](atelier/artwork-preview.jpg) | [下载](atelier/atelier.scenepack) | [下载](atelier/atelier-v4.scenepack) |

以仓库根目录为例：

```sh
python3 pack/stylegen.py list
python3 pack/stylegen.py create /tmp/my-world --style garden --seed 7 --accent '#287D80'
# 或复制 recipe.json 在新目录按同样设置生成；仅集成 v4 的版本可 --v4
python3 pack/stylegen.py create /tmp/same --recipe examples/original-worlds/garden/recipe.json --v4
python3 pack/pack.py check /tmp/same/garden.scenepack
python3 pack/skinpack_v4.py validate /tmp/same/garden-v4.scenepack
```

只生成、验证、预览，不启用。Linux 实际试用从 `ecosystem plan` 开始，确保平台支持相应角色；Mac 用对应导入器。详见 [Skill 世界创作参考](../../skills/scene-pack/references/world-creation.md)。v3 有实际七类组件；v4 另附 13 种角色及 18 个资源引用，登录/锁屏仅为静态视觉素材，不代表已实现真实平台上的认证画面。预览四时相原图、通用和分场景正文对比度，以及文件摘要均经过验证，可见 `report.json`。同一 Pillow/打包器版本和同一 recipe 可得到相同包字节；其他渲染版本可能产生不同压缩结果。
