# tenet_audio

Flutter 音频运行时（基于 `flutter_soloud`）：支持初始化 BGM 播放列表与全局点击音效（`AudioSample` 覆盖项目全部音频），运行期可随时切换 BGM、切换点击音效、试听任意音效，并自动持久化开关与音量。

## 接入

```yaml
dependencies:
  tenet_audio:
    path: ../tenet_audio
```

```dart
import 'package:tenet_audio/tenet_audio.dart';

runApp(const TenetAudioHost(child: MyApp()));

await TenetAudio.instance.init(
  bgmList: [themeScore, battleScore], // 支持传入 BGM 列表
  initialBgmIndex: 0,
  clickSample: AudioSample.woodC5,    // 全局点击音（AudioSample 含全量音频枚举）
  // 以下 4 个仅「从未保存过」时生效；有本地存档则优先读存档
  musicOn: true,
  sfxOn: true,
  musicVol: 0.5, // 0~1
  sfxVol: 1.0,   // 0~1
);
```

`TenetAudioHost`：后台自动暂停 / 恢复 BGM；子树内轻点自动播当前点击采样（拖动 / 滚动不播）。

## BGM 切换与播放列表

```dart
final audio = TenetAudio.instance;

audio.bgmList;                   // 当前 BGM 列表
audio.currentBgm;                // 当前曲目
audio.currentBgmIndex;           // 当前索引

audio.switchBgm(1);              // 按索引切换
audio.switchBgmById('battle');   // 按 id 切换
audio.nextBgm();                 // 下一首（循环）
audio.prevBgm();                 // 上一首（循环）
audio.playBgm(customScore);      // 播放任意自定义 BgmScore
audio.setBgmList([s1, s2]);      // 运行期替换列表
audio.stopBgm(fadeOut: const Duration(milliseconds: 500));
```

## 点击音效与开发期试听

`AudioSample` 枚举包含 `assets/audio/` 下全部 67 个采样文件，可在开发或设置页随时切换与试听：

```dart
// 随时切换全局点击音效（preview: true 会立刻试听一次）
audio.setClickSample(AudioSample.chimeG5, preview: true);

// 随时播放任意枚举音效
audio.playSfx(AudioSample.pipaC5);
audio.playClick(); // 手动触发当前点击音
```

## 开关与音量（设置页）

`TenetAudio` 继承自 `ChangeNotifier`，可直接配合 `ListenableBuilder` 监听状态变化：

```dart
audio.prefs;              // 读取当前开关 / 音量
audio.setMusicOn(false);  // 立刻生效 + 防抖写入 SharedPreferences
audio.setSfxOn(true);
audio.setMusicVol(0.4);   // 0~1
audio.setSfxVol(0.8);
```

## 采样枚举总览

| 前缀 | 数量 | 示例 |
| --- | --- | --- |
| `wood*` | 2 | `woodC5`, `woodF5` |
| `drum*` | 3 | `drumC2`, `drumG2`, `drumC3` |
| `chime*` | 3 | `chimeC5`, `chimeG5`, `chimeC6` |
| `pipa*` | 15 | `pipaC4` … `pipaC6` |
| `zheng*` | 22 | `zhengC3` … `zhengC6` |
| `piano*` | 22 | `pianoC3` … `pianoC6` |

采样来源说明见 [`assets/audio/README.md`](assets/audio/README.md)。
