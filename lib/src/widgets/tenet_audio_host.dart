part of '../tenet_audio.dart';

/// 根组件：后台暂停 BGM + 可选全局点击音（抬起且未拖动才播）。
///
/// BGM 列表与点击采样在 [TenetAudio.init] 中配置，运行期可随时切换。
class TenetAudioHost extends StatefulWidget {
  const TenetAudioHost({
    super.key,
    required this.child,
    this.pauseBgmInBackground = true,
    this.playClickOnTap = true,
    this.clickDragSlop = 18,
  });

  final Widget child;

  /// 随 App 生命周期暂停 / 恢复 BGM。
  final bool pauseBgmInBackground;

  /// 子树内轻点播 [TenetAudio] 的点击采样。
  final bool playClickOnTap;

  /// 超过该位移（逻辑像素）视为拖动，不播点击。
  final double clickDragSlop;

  @override
  State<TenetAudioHost> createState() => _TenetAudioHostState();
}

class _TenetAudioHostState extends State<TenetAudioHost>
    with WidgetsBindingObserver {
  final Map<int, _PointerTapTrack> _tracks = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant TenetAudioHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playClickOnTap && !widget.playClickOnTap) {
      _tracks.clear();
    }
  }

  @override
  void dispose() {
    _tracks.clear();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.pauseBgmInBackground) return;
    final audio = TenetAudio.instance;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        audio._pauseBgm();
      case AppLifecycleState.resumed:
        audio._resumeBgm();
      case AppLifecycleState.inactive:
        break;
    }
  }

  bool _acceptPointer(PointerEvent event) {
    switch (event.kind) {
      case PointerDeviceKind.touch:
      case PointerDeviceKind.mouse:
      case PointerDeviceKind.stylus:
      case PointerDeviceKind.invertedStylus:
      case PointerDeviceKind.trackpad:
        break;
      case PointerDeviceKind.unknown:
        return false;
    }
    if (event is PointerDownEvent &&
        event.kind == PointerDeviceKind.mouse &&
        (event.buttons & kPrimaryMouseButton) == 0) {
      return false;
    }
    return true;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.playClickOnTap) return;
    if (!_acceptPointer(event)) return;
    _tracks[event.pointer] = _PointerTapTrack(event.position);
  }

  void _onPointerMove(PointerMoveEvent event) {
    final track = _tracks[event.pointer];
    if (track == null || track.dragged) return;
    final dx = event.position.dx - track.origin.dx;
    final dy = event.position.dy - track.origin.dy;
    final slop = widget.clickDragSlop;
    if (dx * dx + dy * dy > slop * slop) {
      track.dragged = true;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final track = _tracks.remove(event.pointer);
    if (track == null || track.dragged) return;
    if (!widget.playClickOnTap) return;
    // Defer past the gesture arena sweep so handlers like ChoiceChip.onSelected
    // can update clickSample before the tap sound fires.
    scheduleMicrotask(() {
      if (!mounted || !widget.playClickOnTap) return;
      TenetAudio.instance.playClick();
    });
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _tracks.remove(event.pointer);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.playClickOnTap) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: widget.child,
    );
  }
}

final class _PointerTapTrack {
  _PointerTapTrack(this.origin);

  final Offset origin;
  bool dragged = false;
}
