# 桌面与应用美术

「六分街 · 录像店」的场景来自内置 ImageGen 生成的原创插画。桌面从 [Sixth.blockskin](../macos/Resources/Sixth.blockskin) 读取底图和[点击区域](../examples/sixth-zones.json)，Dock 和桌面上沿由程序绘制，菜单栏由 macOS 显示。

- [访达图标](../macos/Scene/TapeRail.swift)用不同的图形区分桌面、下载、文稿等目录。应用程序保留原图标。
- [终端](../skills/blockdesk-theme/scripts/terminal.swift)用 AppKit 在深灰底上绘制唱片，给左侧命令和输出留出空间。
- Chrome 使用独立的[茶楼与日蚀](art-directions.md)插画。

## 桌面生成提示词

<details>
<summary>六分街 · 录像店</summary>

```text
Use case: stylized-concept
Asset type: full-bleed 16:9 static interactive desktop background illustration. Wide cinematic view, high resolution. A stylish, bright Zenless Zone Zero inspired Sixth Street video rental shop. Original environment design. No characters or logos. A lived-in backroom counter full of analog electronics and carefully curated urban skater stickers opening onto a bustling Japanese-Chinese shopping street in warm late afternoon sunlight. Hand-painted anime environment key art with convincing perspective, chunky clean ink outlines, crisp hard-edged cel shading, bold graphic shapes, tiny intentional screentone and high-quality detailing. Inviting, bright and mischievous, not gloomy. Gorgeous light.
Composition: camera at human eye height inside the store looking diagonally out the open storefront. The right half of the image is a breathtaking sunlit cozy contemporary hilly pedestrian shopping alley, turquoise blue summer sky with fluffy clouds, tangled overhead power lines and a high orange elevated train curving away in the distance, a corner noodle shop with red awning, a moped and a red vending machine at street level, cats allowed, no people. Dramatic slanted bands of sunlight on the asphalt. Left side interior high contrast warm shadows, striking chartreuse decals, orange pops and slate graphite cases. The top 7 percent of the entire canvas is occupied by a nearly black flat slanted structural lintel beam, so the macOS menu bar can blend in. No UI in image.
Interactive object layout on the left half, make each object distinct and nice and big for natural click targets, substantially separated. At upper left a shop shelf with rows of colorful labeled VHS tapes, and a very distinct portable yellow and black boom box with two circular speakers on a high shelf. At center left below it sits a large clunky ivory CRT computer turned on, showing a luminous lime-green sharp waveform graphic on black. On the dark shop counter beside it, one prominent chunky red classic desk telephone. Also one glowing warm orange mushroom desk lamp and a separate chunky stack of lime green VHS cassette boxes on the counter. Two large metal file drawers with contrasting white label pulls visible below the counter. At middle center-right of frame by the shop door put a bold black, orange and lemon yellow standing vintage arcade cabinet with glowing screen and joystick in its own silhouette, facing camera. Rich storytelling details, original lightning and star motifs. No heavily overlaid text. Avoid recognizable logos, characters, watermarks, fake UI, window frames around artwork, menus or Dock bars. Keep central bottom 15% free of important objects: charcoal tiled floor and sunny diagonal light reflections. A masterful original anime city illustration with a sharp, coherent balanced palette.
```

</details>

<details>
<summary>轨道空间站 · Orbit.png</summary>

```text
Use case: stylized-concept
Asset type: a full-bleed premium macOS desktop wallpaper and interactive scene plate, widescreen 16:9.
Primary request: Enter an exquisite futuristic orbital observatory at night, with a broad curved panoramic viewing window looking down at the brilliantly illuminated curvature of a deep indigo planet. A delicate, distant arching orbital ring wraps the planet and catches warm sunlight on the right as a star rises. A small graceful white exploration spacecraft floats just beyond the glass, off center in the upper right. Scattered stars, misty aurora, city lights on the night side, vast scale and tranquility. The orbital station interior is a livable, elegant, subtly asymmetric architect-designed command deck of graphite titanium, softly bevelled porcelain white, layered smoked blue glass, gentle ice-blue light strips and subtle pale lilac glows. Hues of vivid cold cyan, deep rich midnight blue, tiny accents of warm sunlight. Immersive super polished cinematic AAA science fiction game environment, fine hard surface industrial design, wonderful depth, sharp beautiful material detail, physically convincing reflections. First person wide view. Calm and clear. Not pixel art.
Composition: central and right 70 percent expansive panoramic outer view with lots of calm dark negative space. Left third is a purposeful intimate workstation in the foreground meant for interaction. It has clearly separated identifiable objects, not generic controls. At far upper left a wall-mounted compact translucent cyan holographic star map screen, below it a small bright white-and-blue latched equipment case resting on a shelf. On the desk a distinct angled luminous terminal monitor with very minimal waveform graphics left, a slim glowing blue tablet laying flat near it, and to their right ONE small floating holographic luminous cyan globe lantern on a round magnetic stand. Underneath the left desk two wide stacked handle drawers. The very bottom 16 percent is unobstructed dark reflective deck floor. Bottom center strictly empty for later UI compositing. No chairs blocking objects. Camera at human seated height facing the window, not symmetrical. Keep left console within frame. Must be visually stunning, restrained, airy, aspirational.
Constraints: No humans. No UI overlays, NO captions, no written words, no readable text, no numbers, no logos, no cursor, no dock icons, no watermarks, no border.
```

</details>

<details>
<summary>湖畔工坊 · Workshop.png（移除旧快捷栏）</summary>

```text
Use case: object removal / clean plate for a functional original illustrated desktop on macOS. Edit the supplied original artwork of the sunny lakeside workshop. REQUIRED: completely ERASE ONLY THE ENTIRE horizontal toolbar in the BOTTOM foreground with all its seven little icons, dark slots, gold bevels and cast shadow. Fill the removed area naturally with the same continuous warm timber floor planks and sunlit reflections, as if the toolbar was never there. The bottom 18% must have a completely empty wood floor with beautiful rich golden morning light, well-drawn planks and shadows, no objects or panels on the floor, no user interface, no hotbar. PRESERVE THE EXACT ENTIRE REST OF THIS IMAGE, especially the objects on the left. The orange folder on top shelf, gold-latched wood chest on middle shelf, sealed envelope on bottom shelf, beige CRT terminal with mint >_ prompt, glowy lantern, open book and chair must all remain and stay in the same places. Preserve the beautiful detailed beveled voxel diorama, lake, snowy mountains, waterfall, sky, accurate water reflections, blocky foliage, stone, golden light and feeling of peace. No new elements or characters. Keep a landscape frame as close to 16:9 as possible, allow a small extension on the right edge if needed. No text or watermark. Highest fidelity and detail.
```

</details>
