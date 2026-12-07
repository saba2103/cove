import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'mood_data.dart';
import 'mood_providers.dart';

/// Where the photo comes from (`V3.8e` item 4). A pop-up (V3.14a; frame
/// `692:46306`); today's words stay.
class V3MoodPhotoSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_mood_photo_sheet');
  static const ValueKey<String> cameraKey = ValueKey('v3_mood_photo_camera');
  static const ValueKey<String> galleryKey = ValueKey('v3_mood_photo_gallery');

  const V3MoodPhotoSheet({super.key});

  /// True for the camera, false for the phone's photos, null if closed.
  static Future<bool?> show(BuildContext context) => V3Popup.show<bool>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => const V3MoodPhotoSheet(),
  );

  @override
  Widget build(BuildContext context) => V3Popup(
    key: sheetKey,
    semanticLabel: 'Add a photo',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'ADD A PHOTO',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        V3Row(
          key: cameraKey,
          title: 'Take a photo',
          leadingIcon: const V3Icon(
            icon: V3IconKey.camera,
            excludeFromSemantics: true,
          ),
          onTap: () => Navigator.of(context).pop(true),
        ),
        V3Row(
          key: galleryKey,
          title: 'Choose from your phone',
          leadingIcon: const V3Icon(
            icon: V3IconKey.image,
            excludeFromSemantics: true,
          ),
          showSeparator: false,
          onTap: () => Navigator.of(context).pop(false),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'It stays on this phone.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    ),
  );
}

/// Records one voice note of up to [kMoodVoiceMaxSeconds] seconds into
/// [path]. Pops true when a note was recorded. The microphone is asked for
/// only when Record is tapped.
// NO-FRAME: Mood voice note recorder (built from the V3.2c sheet pattern).
class V3MoodVoiceSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_mood_voice_sheet');
  static const ValueKey<String> recordKey = ValueKey('v3_mood_voice_record');
  static const ValueKey<String> timeKey = ValueKey('v3_mood_voice_time');

  final V3MoodMedia media;
  final String path;

  const V3MoodVoiceSheet({super.key, required this.media, required this.path});

  static Future<bool?> show(
    BuildContext context, {
    required V3MoodMedia media,
    required String path,
  }) => V3Sheet.show<bool>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => V3MoodVoiceSheet(media: media, path: path),
  );

  @override
  State<V3MoodVoiceSheet> createState() => _V3MoodVoiceSheetState();
}

class _V3MoodVoiceSheetState extends State<V3MoodVoiceSheet> {
  Timer? _tick;
  int _seconds = 0;
  bool _recording = false;
  bool _denied = false;

  @override
  void dispose() {
    _tick?.cancel();
    if (_recording) unawaited(widget.media.stopRecording());
    super.dispose();
  }

  Future<void> _start() async {
    final ok = await widget.media.startRecording(widget.path);
    if (!mounted) return;
    if (!ok) {
      setState(() => _denied = true);
      return;
    }
    setState(() {
      _recording = true;
      _seconds = 0;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= kMoodVoiceMaxSeconds) unawaited(_stop());
    });
  }

  Future<void> _stop() async {
    _tick?.cancel();
    _tick = null;
    if (!_recording) return;
    _recording = false;
    await widget.media.stopRecording();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final time =
        '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}';
    return V3Sheet(
      key: V3MoodVoiceSheet.sheetKey,
      title: 'Voice note',
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _denied
                ? 'Cove needs the microphone to record. You can allow it in '
                      "your phone's settings."
                : 'Up to 60 seconds. It stays on this phone.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          Semantics(
            liveRegion: true,
            label: _recording ? 'Recording, $_seconds seconds' : null,
            excludeSemantics: _recording,
            child: Text(
              time,
              key: V3MoodVoiceSheet.timeKey,
              textAlign: TextAlign.center,
              style: V3Text.monoBig.copyWith(
                color: _recording ? V3Colors.burnt : V3Colors.graphite,
              ),
            ),
          ),
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3MoodVoiceSheet.recordKey,
            label: _recording ? 'Stop' : 'Record',
            expand: true,
            onPressed: _recording ? _stop : _start,
          ),
        ],
      ),
    );
  }
}
