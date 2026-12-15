/// Flutter BGM + 点击音运行时。
///
/// 启动 [TenetAudio.init] 传入 BGM 列表与点击采样；
/// 支持随时切换 BGM、切换点击音效（[AudioSample]）、调节开关与音量；
/// [TenetAudioHost] 自动处理后台暂停与全局点击音。
library;

export 'src/bgm/model.dart';
export 'src/core/instruments.dart' show Instrument, AudioSample;
export 'src/prefs.dart';
export 'src/tenet_audio.dart';
