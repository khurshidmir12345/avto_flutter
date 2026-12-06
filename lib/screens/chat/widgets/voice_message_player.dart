import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../services/media_cache_service.dart';
import '../../../services/storage_service.dart';
import '../../../utils/constants.dart';

/// Ovozli xabar pleyeri (kesh → URL stream).
class VoiceMessagePlayer extends StatefulWidget {
  const VoiceMessagePlayer({
    required this.url,
    required this.isMe,
    required this.foregroundColor,
    this.createdAt,
  });

  final String url;
  final bool isMe;
  final Color foregroundColor;
  final String? createdAt;

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  late final ja.AudioPlayer _player;
  String? _cachedPath;
  bool _loading = false;
  bool _error = false;
  bool _sourceSet = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  String _fmt(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  String _fmtCreatedAt(String? iso) {
    if (iso == null) return '';
    try {
      final dt = DateTime.parse(iso);
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }

  @override
  void initState() {
    super.initState();
    _player = ja.AudioPlayer();
    _player.positionStream.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _player.durationStream.listen((d) {
      if (mounted && d != null) setState(() => _duration = d);
    });
    _player.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ja.ProcessingState.completed) {
        _player.seek(Duration.zero);
        _player.pause();
        setState(() => _position = Duration.zero);
      }
    });
  }

  Future<void> _prepareSource() async {
    if (_sourceSet) return;
    setState(() { _loading = true; _error = false; });

    try {
      // 1) Avval cache ga yuklab ko'rish
      final cached = await MediaCacheService.instance.getCachedPath(
        widget.url,
        forceExtension: 'm4a',
      );

      if (!mounted) return;

      if (cached != null) {
        _cachedPath = cached;
        final file = File(cached);
        if (await file.exists() && await file.length() > 0) {
          try {
            await _player.setFilePath(cached);
            _sourceSet = true;
            setState(() => _loading = false);
            return;
          } catch (_) {
            // Fayl player da ochilmadi, URL orqali harakat qilamiz
          }
        }
      }

      // 2) Cache ishlamadi — URL orqali to'g'ridan-to'g'ri stream
      if (widget.url.contains('/api/chat/media/')) {
        final token = await StorageService.getToken();
        await _player.setAudioSource(
          ja.AudioSource.uri(
            Uri.parse(widget.url),
            headers: {if (token != null) 'Authorization': 'Bearer $token'},
          ),
        );
      } else {
        await _player.setUrl(widget.url);
      }
      _sourceSet = true;
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      // VoicePlayer error silently handled
      if (mounted) setState(() { _loading = false; _error = true; });
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_loading) return;

    if (_player.playing) {
      await _player.pause();
      return;
    }

    if (!_sourceSet) {
      await _prepareSource();
      if (_error || !_sourceSet) return;
    }

    await _player.play();
  }

  void _onSeek(double value) {
    _player.seek(Duration(milliseconds: value.toInt()));
  }

  Future<void> _retry() async {
    _sourceSet = false;
    _cachedPath = null;
    await _prepareSource();
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.foregroundColor;
    final fgSec = fg.withValues(alpha: 0.7);
    final totalMs = _duration.inMilliseconds.toDouble();
    final posMs = _position.inMilliseconds.toDouble().clamp(0.0, totalMs > 0 ? totalMs : 1.0);
    final isPlaying = _player.playing;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: _loading ? null : (_error ? _retry : _togglePlay),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _error ? AppColors.error.withValues(alpha: 0.2) : fg.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: _loading
                  ? Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg)))
                  : _error
                      ? PhosphorIcon(PhosphorIconsRegular.arrowClockwise, color: AppColors.error, size: 20)
                      : PhosphorIcon(
                          isPlaying ? PhosphorIconsFill.pause : PhosphorIconsFill.play,
                          color: fg,
                          size: 22,
                        ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 20,
                  child: SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: fg,
                      inactiveTrackColor: fg.withValues(alpha: 0.25),
                      thumbColor: fg,
                      overlayColor: fg.withValues(alpha: 0.1),
                    ),
                    child: Slider(
                      value: posMs,
                      max: totalMs > 0 ? totalMs : 1,
                      onChanged: totalMs > 0 ? _onSeek : null,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isPlaying || _position > Duration.zero ? _fmt(_position) : (_duration > Duration.zero ? _fmt(_duration) : '0:00'),
                        style: TextStyle(fontSize: 11, color: fgSec),
                      ),
                      if (_duration > Duration.zero) ...[
                        Text(' / ', style: TextStyle(fontSize: 11, color: fgSec)),
                        Text(_fmt(_duration), style: TextStyle(fontSize: 11, color: fgSec)),
                      ],
                      const Spacer(),
                      if (widget.createdAt != null)
                        Text(_fmtCreatedAt(widget.createdAt), style: TextStyle(fontSize: 10, color: fgSec)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
