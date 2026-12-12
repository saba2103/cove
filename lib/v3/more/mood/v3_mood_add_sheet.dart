import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../privacy/share_providers.dart' show shareSwitchesProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'mood_data.dart';
import 'mood_form.dart';
import 'mood_providers.dart';

/// **Add today's mood** (`V3.19f`, Figma 692:43455; prototype `wave7.js`
/// `SHEETS.addMood`): faces, slider, How it felt, Today in a line with the
/// photo and the mic, Three good things, **Just me** (`V3.19g`, entry 48:
/// off by default, so the day is shared) and **Save mood**. Nothing is
/// written until Save mood; closing with something picked asks "Discard
/// this?".
class V3MoodAddSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>(
    'v3_mood_add_sheet',
  );
  static const ValueKey<String> saveKey = ValueKey<String>('v3_mood_save');
  static const ValueKey<String> lineKey = ValueKey<String>(
    'v3_mood_add_privacy',
  );
  static const ValueKey<String> pickFaceKey = ValueKey<String>(
    'v3_mood_pick_face',
  );

  final DateTime day;

  const V3MoodAddSheet({super.key, required this.day});

  /// Null when closed without saving; otherwise whether the day was saved
  /// shared (true) or "Just me" (false).
  static Future<bool?> show(BuildContext context, {required DateTime day}) =>
      V3Sheet.show<bool>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3MoodAddSheet(day: day),
      );

  @override
  ConsumerState<V3MoodAddSheet> createState() => _V3MoodAddSheetState();
}

class _V3MoodAddSheetState extends ConsumerState<V3MoodAddSheet> {
  final GlobalKey<V3DiscardGuardState> _guard = GlobalKey();
  late final MoodFormController _form;
  bool _saving = false;
  bool _saved = false;
  bool _askFace = false;

  @override
  void initState() {
    super.initState();
    // A new day starts as Privacy's Your mood says (`V3.20h`, PROPOSED 6):
    // on, shared; off, Just me. The day's own switch still wins. With
    // nobody to share with it stays private and the switch is not drawn.
    _form = MoodFormController(
      initial: MoodDraft(
        shared:
            ref.read(v3MoodPeopleProvider).hasPartner &&
            ref.read(shareSwitchesProvider).mood,
      ),
    );
    _form.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (!_saved) _form.discard();
    _form.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_form.draft.hasLevel) {
      setState(() => _askFace = true);
      return;
    }
    setState(() => _saving = true);
    final people = ref.read(v3MoodPeopleProvider);
    final ok = await saveMoodForm(
      ref,
      _form,
      memberId: people.viewerId,
      dateKey: moodDateKey(widget.day),
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _saving = false);
      return;
    }
    _saved = true;
    Navigator.of(context).pop(_form.draft.shared);
  }

  @override
  Widget build(BuildContext context) {
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final people = ref.watch(v3MoodPeopleProvider);
    final shared = _form.draft.shared;
    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _form.changed,
      child: V3Sheet(
        key: V3MoodAddSheet.sheetKey,
        semanticLabel: 'Add today’s mood',
        onDismiss: () => unawaited(_guard.currentState?.requestClose()),
        topBar: Align(
          alignment: Alignment.centerLeft,
          child: V3Icons.of(
            V3IconKey.smile,
            size: V3Size.avatar,
            color: V3Colors.ink,
            excludeFromSemantics: true,
          ),
        ),
        title: 'How was today?',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              shared
                  ? MoodJustMeCopy.addLine(people.partnerName)
                  : MoodJustMeCopy.on,
              key: V3MoodAddSheet.lineKey,
              style: graphite,
            ),
            const SizedBox(height: V3Space.lg),
            V3MoodForm(controller: _form, shared: shared),
            if (people.hasPartner) ...[
              const SizedBox(height: V3Space.pageMargin),
              V3MoodJustMeRow(
                on: !shared,
                partnerName: people.partnerName,
                onChanged: (on) =>
                    _form.draft = _form.draft.copyWith(shared: !on),
              ),
            ],
            const SizedBox(height: V3Space.lg),
            V3Button.primary(
              key: V3MoodAddSheet.saveKey,
              label: 'Save mood',
              expand: true,
              onPressed: _saving ? null : () => unawaited(_save()),
            ),
            if (_askFace && !_form.draft.hasLevel) ...[
              const SizedBox(height: V3Space.sm),
              // NO-FRAME: Save mood with no face picked. Words from the
              // prototype's toast (`ACT.mdSave`).
              Semantics(
                liveRegion: true,
                child: Text(
                  'Pick a face first',
                  key: V3MoodAddSheet.pickFaceKey,
                  textAlign: TextAlign.center,
                  style: graphite,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
