# 音频采样来源

本目录下的乐器采样转制自开源音源 **FluidR3_GM**（作者 Frank Wen，MIT License），
mp3 版本取自 [gleitz/midi-js-soundfonts](https://github.com/gleitz/midi-js-soundfonts)
（CDN：`cdn.jsdelivr.net/gh/gleitz/midi-js-soundfonts@gh-pages/FluidR3_GM/`）。

| 目录 | 原始乐器 | 音域密度 | 游戏中用途 | 枚举前缀 |
| --- | --- | --- | --- | --- |
| zheng | Koto（筝） | C3–C6 自然音 | 主旋律 | `AudioSample.zheng*` |
| pipa | Shamisen（三味线） | C4–C6 自然音 | 琵琶对答 | `AudioSample.pipa*` |
| wood | Woodblock（木鱼） | C5 / F5 | UI 点击 | `AudioSample.wood*` |
| drum | Taiko Drum（太鼓） | C2 / G2 / C3 | 鼓点 | `AudioSample.drum*` |
| chime | Glockenspiel（钟琴） | C5 / G5 / C6 | 风铃点景 | `AudioSample.chime*` |
| piano | Acoustic Grand Piano（钢琴） | C3–C6 自然音 | 旋律 / 伴奏 / 点击 | `AudioSample.piano*` |

每个 mp3 对应一个 `AudioSample`（如 `woodC5` → `wood/C5.mp3`）。  
在 `TenetAudio.init(clickSample: …)` 里选用为全局点击音。
