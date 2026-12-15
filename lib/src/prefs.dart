/// Music / SFX preference snapshot (volumes are 0~1).
final class AudioPrefs {
  const AudioPrefs({
    this.musicOn = true,
    this.sfxOn = true,
    this.musicVol = 0.5,
    this.sfxVol = 1.0,
    this.bgmId,
    this.clickSampleName,
  });

  final bool musicOn;
  final bool sfxOn;

  /// 0~1
  final double musicVol;

  /// 0~1
  final double sfxVol;

  /// Persisted active BGM [BgmScore.id], if any.
  final String? bgmId;

  /// Persisted [AudioSample.name], if any.
  final String? clickSampleName;

  static double _finiteUnit(double value, double fallback) {
    final v = value.isFinite ? value : fallback;
    return v.clamp(0.0, 1.0);
  }

  AudioPrefs clamped() => AudioPrefs(
        musicOn: musicOn,
        sfxOn: sfxOn,
        musicVol: _finiteUnit(musicVol, 0.5),
        sfxVol: _finiteUnit(sfxVol, 1.0),
        bgmId: bgmId,
        clickSampleName: clickSampleName,
      );

  AudioPrefs copyWith({
    bool? musicOn,
    bool? sfxOn,
    double? musicVol,
    double? sfxVol,
    String? bgmId,
    String? clickSampleName,
  }) {
    return AudioPrefs(
      musicOn: musicOn ?? this.musicOn,
      sfxOn: sfxOn ?? this.sfxOn,
      musicVol: _finiteUnit(musicVol ?? this.musicVol, this.musicVol),
      sfxVol: _finiteUnit(sfxVol ?? this.sfxVol, this.sfxVol),
      bgmId: bgmId ?? this.bgmId,
      clickSampleName: clickSampleName ?? this.clickSampleName,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AudioPrefs &&
        other.musicOn == musicOn &&
        other.sfxOn == sfxOn &&
        other.musicVol == musicVol &&
        other.sfxVol == sfxVol &&
        other.bgmId == bgmId &&
        other.clickSampleName == clickSampleName;
  }

  @override
  int get hashCode => Object.hash(
        musicOn,
        sfxOn,
        musicVol,
        sfxVol,
        bgmId,
        clickSampleName,
      );

  Map<String, Object> toJson() => {
        'musicOn': musicOn,
        'sfxOn': sfxOn,
        'musicVol': musicVol,
        'sfxVol': sfxVol,
        'bgmId': ?bgmId,
        'clickSampleName': ?clickSampleName,
      };

  factory AudioPrefs.fromJson(
    Map<String, Object?>? json, {
    AudioPrefs fallback = const AudioPrefs(),
  }) {
    if (json == null) return fallback.clamped();
    final musicOn = json['musicOn'];
    final sfxOn = json['sfxOn'];
    final musicVol = json['musicVol'];
    final sfxVol = json['sfxVol'];
    final bgmId = json['bgmId'];
    final clickSampleName = json['clickSampleName'];
    return AudioPrefs(
      musicOn: musicOn is bool ? musicOn : fallback.musicOn,
      sfxOn: sfxOn is bool ? sfxOn : fallback.sfxOn,
      musicVol: musicVol is num ? musicVol.toDouble() : fallback.musicVol,
      sfxVol: sfxVol is num ? sfxVol.toDouble() : fallback.sfxVol,
      bgmId: bgmId is String && bgmId.isNotEmpty ? bgmId : fallback.bgmId,
      clickSampleName: clickSampleName is String && clickSampleName.isNotEmpty
          ? clickSampleName
          : fallback.clickSampleName,
    ).clamped();
  }
}
