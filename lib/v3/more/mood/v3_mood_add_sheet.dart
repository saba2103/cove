import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'mood_data.dart';
import 'mood_form.dart';
import 'mood_providers.dart';

/// **Add today's mood** (`V3.19f`, Figma 692:43455; prototype `wave7.js`
/// `SHEETS.addMood`): faces, slider, How it felt, Today in a line with the
/// photo and the mic, Three good things and **Save mood**. Nothing is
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

  /// True once saved.
  static Future<bool> show(
    BuildContext context, {
    required DateTime day,
  }) async =>
      await V3Sheet.show<bool>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3MoodAddSheet(day: day),
      ) ==
      true;

  @override
  ConsumerState<V3MoodAddSheet> createState() => _V3MoodAddSheetState();
}

class _V3MoodAddSheetState extends ConsumerState<V3MoodAddSheet> {
  final GlobalKey<V3DiscardGuardState> _guard = GlobalKey();
  final MoodFormController _form = MoodFormController();
  bool _saving = false;
  bool _saved = false;
  bool _askFace = false;

  @override
  void initState() {
    super.initState();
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
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    // V3.19g owns who sees a new day; until then it starts as "Just me"
    // (Phase 8) and the line says so (prototype `SHEETS.addMood`, entry 48).
    const shared = false;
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
              'Only you see this day.',
              key: V3MoodAddSheet.lineKey,
              style: graphite,
            ),
            const SizedBox(height: V3Space.lg),
            V3MoodForm(controller: _form, shared: shared),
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
