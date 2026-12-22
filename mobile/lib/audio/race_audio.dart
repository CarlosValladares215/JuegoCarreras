import 'package:audioplayers/audioplayers.dart';

/// Reproductor offline de efectos y música de carrera empaquetados en `assets/audio/`.
/// Falla en silencio si el entorno no soporta audio nativo (p. ej., pruebas).
class RaceAudio {
  RaceAudio();

  final AudioPlayer _countdownPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final AudioPlayer _musicPlayer = AudioPlayer();
  bool muted = false;

  Future<void> startMusic() async {
    if (muted) return;
    try {
      await _musicPlayer.setReleaseMode(ReleaseMode.loop);
      await _musicPlayer.setVolume(0.32);
      await _musicPlayer.play(AssetSource('audio/music_race.wav'));
    } catch (_) {}
  }

  Future<void> stopMusic() async {
    try {
      await _musicPlayer.stop();
    } catch (_) {}
  }

  Future<void> setMuted(bool value) async {
    muted = value;
    try {
      if (muted) {
        await _musicPlayer.setVolume(0);
      } else {
        await _musicPlayer.setVolume(0.32);
      }
    } catch (_) {}
  }

  Future<void> playCountdown() =>
      _play(_countdownPlayer, 'audio/countdown.wav', 0.9);

  Future<void> playGo() => _play(_countdownPlayer, 'audio/go.wav', 1.0);

  Future<void> playBoost() => _play(_sfxPlayer, 'audio/boost.wav', 0.7);

  Future<void> playCrash() => _play(_sfxPlayer, 'audio/crash.wav', 0.9);

  Future<void> playExplosion() => _play(_sfxPlayer, 'audio/explosion.wav', 1.0);

  Future<void> playStar() => _play(_sfxPlayer, 'audio/star.wav', 0.85);

  Future<void> playShield() => _play(_sfxPlayer, 'audio/shield.wav', 0.9);

  Future<void> playFinish() => _play(_sfxPlayer, 'audio/finish.wav', 0.95);

  Future<void> _play(AudioPlayer player, String asset, double volume) async {
    if (muted) return;
    try {
      await player.stop();
      await player.setVolume(volume);
      await player.play(AssetSource(asset));
    } catch (_) {
      // Sin audio nativo disponible (emulador sin audio o widget tests).
    }
  }

  void dispose() {
    _countdownPlayer.dispose();
    _sfxPlayer.dispose();
    _musicPlayer.dispose();
  }
}
