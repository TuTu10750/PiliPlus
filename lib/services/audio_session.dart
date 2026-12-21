import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  late AudioSession _session;
  bool _shouldResume = false;

  Future<bool> setActive(bool active) {
    return _session.setActive(active);
  }

  /// PaJiPaJi 第四批: 后台保活重申音频会话。
  /// 第三批开关开仍被杀的下一层：stock mpv ao_audiounit uninit 时
  /// 原生 setActive:NO（BiliSail 为此打了 shared-session 补丁做引用计数），
  /// Dart 层「不释放」挡不住原生 deactivate；音量插件 removeListener
  /// 也可能重置会话。保活开时在暂停完成/切后台后重新 configure+activate，
  /// 配置对齐 BiliSail playback/moviePlayback、无 duck、暂停无渲染不压音量。
  Future<void> reassertKeepAlive() async {
    if (!Pref.bgKeepAliveAudio) return;
    try {
      await _session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionMode: AVAudioSessionMode.moviePlayback,
          avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.none,
        ),
      );
      await _session.setActive(true);
    } catch (_) {}
  }

  AudioSessionHandler() {
    initSession();
  }

  Future<void> initSession() async {
    _session = await AudioSession.instance;
    // PaJiPaJi: 对齐 BiliSail playback/moviePlayback（原 music() mode=default）
    _session.configure(
      const AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        avAudioSessionMode: AVAudioSessionMode.moviePlayback,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.none,
      ),
    );

    _session.interruptionEventStream.listen(_onInterrupted);

    // 耳机拔出暂停
    _session.becomingNoisyEventStream.listen((_) {
      videoPlayerServiceHandler?.onPause?.call() ??
          PlPlayerController.pauseIfExists();
    });
  }

  void _onInterrupted(AudioInterruptionEvent event) {
    if (event.begin) {
      final player = PlPlayerController.instance;
      switch (event.type) {
        case .duck:
          if (player != null && player.playerStatus.isPlaying) {
            player.setVolume(player.volume.value * 0.5, showIndicator: false);
          }
        case .pause:
        case .unknown:
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (isAudioPlaying != null) {
            if (isAudioPlaying()) {
              _shouldResume = true;
              videoPlayerServiceHandler?.onPause?.call();
            }
          } else if (player != null && player.playerStatus.isPlaying) {
            _shouldResume = true;
            player.pause(isInterrupt: true);
          }
      }
    } else {
      switch (event.type) {
        case .duck:
          final player = PlPlayerController.instance;
          player?.setVolume(player.volume.value * 2, showIndicator: false);
        case .pause:
          if (_shouldResume) {
            _shouldResume = false;
            videoPlayerServiceHandler?.onPlay?.call() ??
                PlPlayerController.instance?.play();
          }
        case .unknown:
      }
    }
  }
}
