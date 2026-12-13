import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';

/// The photo pop-up's line, by the day's sharing (`V3.19f` item 6): the
/// frame's words on a shared day (Figma 692:46306), the `V3.18i` words on a
/// "Just me" day.
abstract final class V3MoodFileCopy {
  static const String photoShared = 'One photo a day. Only you two see it.';
  // NO-FRAME.
  // PROPOSED (V3.19f): "One photo a day." with V3.18i's "It stays on this
  // phone." for a "Just me" day.
  static const String photoJustMe = 'One photo a day. It stays on this phone.';
}

/// Where the photo comes from: "Take a photo / Choose from your phone"
/// (pop-up, Figma 692:46306; prototype `wave9.js` `dv_moodPhoto`).
class V3MoodPhotoSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_mood_photo_sheet');
  static const ValueKey<String> cameraKey = ValueKey('v3_mood_photo_camera');
  static const ValueKey<String> galleryKey = ValueKey('v3_mood_photo_gallery');
  static const ValueKey<String> lineKey = ValueKey('v3_mood_photo_line');

  /// The day's sharing; the photo's follows it.
  final bool shared;

  const V3MoodPhotoSheet({super.key, this.shared = false});

  /// True for the camera, false for the phone's photos, null if closed.
  static Future<bool?> show(BuildContext context, {bool shared = false}) =>
      V3Popup.show<bool>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3MoodPhotoSheet(shared: shared),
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
            icon: V3IconKey.camera,
            excludeFromSemantics: true,
          ),
          showSeparator: false,
          onTap: () => Navigator.of(context).pop(false),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          shared ? V3MoodFileCopy.photoShared : V3MoodFileCopy.photoJustMe,
          key: lineKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    ),
  );
}

/// Asks once before today's mood goes (prototype `SHEETS.delMood`): the
/// face and word, what goes with it, **Delete** / **Keep it**.
abstract final class V3MoodDeleteConfirm {
  static const ValueKey<String> popupKey = ValueKey('v3_mood_delete_popup');
  static const ValueKey<String> yesKey = ValueKey('v3_mood_delete_confirm');
  static const ValueKey<String> noKey = ValueKey('v3_mood_delete_keep');

  // NO-FRAME (PROPOSED, V3.19f): Delete today's mood? and its lines.
  static Future<bool> ask(
    BuildContext context, {
    required String levelName,
    required bool hasVoice,
    required bool shared,
    required String partnerName,
    bool today = true,
  }) {
    final goes = hasVoice
        ? 'The line, the voice note and your good things go too.'
        : 'The line and your good things go too.';
    return V3ConfirmPopup.ask(
      context,
      key: popupKey,
      // PROPOSED (V3.21e): a past day's question.
      question: today ? 'Delete today’s mood?' : 'Delete this day’s mood?',
      title: levelName,
      line: shared ? '$goes $partnerName won’t see it anymore.' : goes,
      yesLabel: 'Delete',
      noLabel: 'Keep it',
      yesKey: yesKey,
      noKey: noKey,
    );
  }
}
