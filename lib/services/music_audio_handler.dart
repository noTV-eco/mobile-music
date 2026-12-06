import 'package:audio_service/audio_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:just_audio/just_audio.dart';

import '../models/music_models.dart';

class MusicAudioHandler extends BaseAudioHandler {
  final AudioPlayer _player = AudioPlayer();

  void Function()? onToggleRequested;
  void Function()? onSkipNextRequested;
  void Function()? onSkipPrevRequested;
  void Function(Duration pos)? onSeekRequested;

  bool get localAudioActive => _player.playing;

  Future<void> startAudioStream(Map<String, String> headers) async {
    await _player.setAudioSource(
      AudioSource.uri(Uri.parse('$kMediaOrigin/app/api/audio'), headers: headers),
    );
    await _player.play();
  }

  Future<void> stopAudioStream() => _player.stop();

  void syncState(AppleState st) {
    final art = st.sizedArtwork(512);
    mediaItem.add(MediaItem(
      id: st.songId.isNotEmpty ? st.songId : st.title,
      title: st.title.isNotEmpty ? st.title : 'noTV Music',
      artist: st.artist,
      album: st.album,
      duration: st.durationSec > 0 ? Duration(milliseconds: (st.durationSec * 1000).round()) : null,
      artUri: art.isNotEmpty ? Uri.tryParse(art) : null,
    ));
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        st.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      systemActions: const {MediaAction.seek},
      processingState: AudioProcessingState.ready,
      playing: st.playing,
      updatePosition: Duration(milliseconds: (st.positionSec * 1000).round()),
    ));
  }

  @override
  Future<void> play() async {
    onToggleRequested?.call();
    if (!_player.playing && _player.audioSource != null) {
      await _player.play();
    }
  }

  @override
  Future<void> pause() async {
    onToggleRequested?.call();
    if (_player.playing) await _player.pause();
  }

  @override
  Future<void> skipToNext() async => onSkipNextRequested?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevRequested?.call();

  @override
  Future<void> seek(Duration position) async => onSeekRequested?.call(position);

  @override
  Future<void> stop() async {
    await stopAudioStream();
    playbackState.add(playbackState.value.copyWith(playing: false, processingState: AudioProcessingState.idle));
  }
}

class MusicNotifications {
  MusicNotifications._();
  static final MusicNotifications instance = MusicNotifications._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  MusicAudioHandler? audioHandler;
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(const InitializationSettings(android: androidInit, iOS: iosInit));
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();

    try {
      audioHandler = await AudioService.init(
        builder: MusicAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'dev.noemt.noemt_music.audio',
          androidNotificationChannelName: 'noTV Music Playback',
          androidNotificationOngoing: true,
        ),
      );
    } catch (_) {}
  }

  Future<void> notifyEvent(String title, String body) async {
    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'noemt_music_events',
          'Music & Handoff Alerts',
          channelDescription: 'Track updates, lyrics sync, and device handoff alerts',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}
