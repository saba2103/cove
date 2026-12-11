import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/uuid_generator.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart'
    show appDatabaseProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_photo_loading.dart';
import '../../widgets/v3_photo_viewer.dart';
import '../../time/sheets/time_sheet_widgets.dart' show V3TimeSwitch;
import '../../widgets/v3_widgets.dart';
import '../more_files.dart';
import 'mood_data.dart';
import 'mood_files.dart';
import 'mood_providers.dart';
import 'mood_reminder.dart';
import 'v3_mood_sheets.dart';
import 'v3_mood_widgets.dart';

// The check-in form shared by "Add today's mood" and Edit today (`V3.19f`,
// Figma 692:43455, 692:43555, 692:43684, 692:46319; prototype `wave7.js`
// `SHEETS.addMood`, `wave9.js` batch 5). Nothing is written until Save:
// the photo waits in memory and the voice note in the recorder's scratch
// file.

/// Lengths of voice notes recorded on this phone, by attachment id, so the
/// player can show one before it is first played.
final Map<String, int> _voiceLengths = <String, int>{};

int? moodVoiceLength(String attachmentId) => _voiceLengths[attachmentId];

/// "0:24".
String moodClock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// What the form holds until Save.
class MoodFormController extends ChangeNotifier {
  final MoodDraft initial;
  MoodDraft _draft;

  /// The attachments already saved on the day (Edit).
  final LocalMoodAttachment? savedPhoto;
  final LocalMoodAttachment? savedVoice;

  MoodFormController({
    this.initial = const MoodDraft(),
    this.savedPhoto,
    this.savedVoice,
  }) : _draft = initial;

  MoodDraft get draft => _draft;
  set draft(MoodDraft next) {
    _draft = next;
    notifyListeners();
  }

  Uint8List? _newPhoto;
  bool _photoRemoved = false;
  Uint8List? get newPhoto => _newPhoto;

  /// The photo on the line now: a new one, or the saved one.
  bool get hasPhoto =>
      _newPhoto != null || (savedPhoto != null && !_photoRemoved);
  bool get keepsSavedPhoto => savedPhoto != null && !_photoRemoved;

  void setPhoto(Uint8List bytes) {
    _newPhoto = bytes;
    _photoRemoved = savedPhoto != null;
    notifyListeners();
  }

  void removePhoto() {
    _newPhoto = null;
    _photoRemoved = savedPhoto != null;
    notifyListeners();
  }

  File? _newVoice;
  String? _newVoiceId;
  int _newVoiceSeconds = 0;
  bool _voiceRemoved = false;
  File? get newVoice => _newVoice;
  String? get newVoiceId => _newVoiceId;
  int get newVoiceSeconds => _newVoiceSeconds;
  bool get keepsSavedVoice => savedVoice != null && !_voiceRemoved;
  bool get hasVoice => _newVoice != null || keepsSavedVoice;

  /// True while the recording bar shows.
  bool recording = false;

  /// Set by the form: stops a recording under way and keeps it.
  Future<void> Function()? stopRecording;

  void setVoice(File raw, String id, int seconds) {
    _discardNewVoice();
    _newVoice = raw;
    _newVoiceId = id;
    _newVoiceSeconds = seconds;
    _voiceRemoved = savedVoice != null;
    notifyListeners();
  }

  void removeVoice() {
    _discardNewVoice();
    _voiceRemoved = savedVoice != null;
    notifyListeners();
  }

  void _discardNewVoice() {
    final f = _newVoice;
    _newVoice = null;
    _newVoiceId = null;
    _newVoiceSeconds = 0;
    if (f != null) unawaited(_deleteQuietly(f));
  }

  bool get changed {
    final a = initial, b = _draft;
    return a.level != b.level ||
        a.fine != b.fine ||
        a.shared != b.shared ||
        a.line.trim() != b.line.trim() ||
        a.feelings.join('|') != b.feelings.join('|') ||
        a.goodThings.map((g) => g.trim()).join('|') !=
            b.goodThings.map((g) => g.trim()).join('|') ||
        _newPhoto != null ||
        _photoRemoved ||
        _newVoice != null ||
        _voiceRemoved ||
        recording;
  }

  /// The sheet closed without Save: the scratch recording goes.
  void discard() => _discardNewVoice();
}

Future<void> _deleteQuietly(File f) async {
  try {
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

/// Writes the form for [memberId] on [dateKey]: the entry, then the photo
/// and voice note (sealed, `V3.18g` queues them on a shared day). The only
/// writer behind Save mood and Edit's Save. False when nothing was written.
Future<bool> saveMoodForm(
  WidgetRef ref,
  MoodFormController c, {
  required String memberId,
  required String dateKey,
  DateTime? createdAt,
}) async {
  if (c.recording) await c.stopRecording?.call();
  final draft = c.draft;
  final home = ref.read(activeHomeIdProvider);
  if (home == null || !draft.hasLevel) return false;
  final writer = ref.read(v3MoodWriterProvider);
  final vault = ref.read(v3MoodFileVaultProvider);
  final uploads = ref.read(v3MoodFileUploadsProvider);
  final filesRoot = ref.read(v3MoodFilesRootProvider);
  final db = ref.read(appDatabaseProvider);
  final now = DateTime.now().toUtc();
  final entry = draft.toEntry(
    homeId: home,
    memberId: memberId,
    dateKey: dateKey,
    createdAt: createdAt ?? now,
    now: now,
  );
  final first = createdAt == null;
  try {
    await writer.saveMoodEntry(entry, goodThings: draft.goodThings);
  } catch (_) {
    // Never log the entry: it is private.
    return false;
  }

  Future<void> drop(String kind) async {
    final old = await (db.select(
      db.localMoodAttachments,
    )..where((t) => t.entryId.equals(entry.id) & t.kind.equals(kind))).get();
    for (final o in old) {
      try {
        await uploads?.attachmentRemoved(o, writer);
      } catch (_) {}
      await (db.delete(
        db.localMoodAttachments,
      )..where((t) => t.id.equals(o.id))).go();
      final root = await filesRoot();
      final rel = safeMoreRelativePath(o.localPath);
      if (root != null && rel != null) {
        await _deleteQuietly(moreFileAt(root, rel));
      }
    }
  }

  Future<void> add(String id, String kind, String rel) => db
      .into(db.localMoodAttachments)
      .insert(
        LocalMoodAttachment(
          id: id,
          entryId: entry.id,
          kind: kind,
          localPath: rel,
        ),
      );

  final photo = c.newPhoto;
  if (photo != null) {
    final id = generateCoveUuid();
    final rel = 'mood/${entry.id}/$id.enc';
    // Sealed before it touches the disk; with no key nothing is kept.
    if (await vault.write(homeId: home, rel: rel, bytes: photo)) {
      await drop('photo');
      await add(id, 'photo', rel);
    }
  } else if (!c.keepsSavedPhoto) {
    await drop('photo');
  }

  final voice = c.newVoice;
  final voiceId = c.newVoiceId;
  if (voice != null && voiceId != null) {
    final rel = 'mood/${entry.id}/$voiceId.enc';
    if (await vault.keepRecording(recorded: voice, homeId: home, rel: rel)) {
      await drop('voice');
      await add(voiceId, 'voice', rel);
      _voiceLengths[voiceId] = c.newVoiceSeconds;
    }
  } else if (!c.keepsSavedVoice) {
    await drop('voice');
  }

  if (uploads != null) {
    unawaited(uploads.queueEntry(entry.id).then((_) {}, onError: (_) {}));
  }
  if (first) {
    try {
      await syncMoodReminderFromWidget(ref);
    } catch (_) {}
  }
  return true;
}

/// The form: faces and slider, How it felt, Today in a line with the photo
/// and the mic, the recording bar or the player, Three good things.
class V3MoodForm extends ConsumerStatefulWidget {
  static const ValueKey<String> lineKey = ValueKey<String>('v3_mood_line');
  static const ValueKey<String> photoKey = ValueKey<String>('v3_mood_photo');
  static const ValueKey<String> voiceKey = ValueKey<String>('v3_mood_voice');
  static const ValueKey<String> photoRowKey = ValueKey<String>(
    'v3_mood_photo_row',
  );
  static const ValueKey<String> removePhotoKey = ValueKey<String>(
    'v3_mood_remove_photo',
  );
  static const ValueKey<String> recordingKey = ValueKey<String>(
    'v3_mood_recording',
  );
  static const ValueKey<String> stopKey = ValueKey<String>('v3_mood_stop');
  static const ValueKey<String> timeKey = ValueKey<String>('v3_mood_time');
  static const ValueKey<String> noteKey = ValueKey<String>('v3_mood_note');
  static const ValueKey<String> micLineKey = ValueKey<String>(
    'v3_mood_mic_line',
  );
  static const ValueKey<String> photoLineKey = ValueKey<String>(
    'v3_mood_photo_line_under',
  );
  static ValueKey<String> feelingKey(String f) =>
      ValueKey<String>('v3_mood_feeling_$f');
  static ValueKey<String> goodKey(int position) =>
      ValueKey<String>('v3_mood_good_$position');

  final MoodFormController controller;

  /// "Today in a line" or "The day in a line".
  final bool isToday;

  /// Whether the day is shared, for the photo's words (`V3.18i`).
  final bool shared;

  const V3MoodForm({
    super.key,
    required this.controller,
    this.isToday = true,
    this.shared = false,
  });

  @override
  ConsumerState<V3MoodForm> createState() => _V3MoodFormState();
}

class _V3MoodFormState extends ConsumerState<V3MoodForm> {
  final TextEditingController _line = TextEditingController();
  final List<TextEditingController> _goods = List.generate(
    3,
    (_) => TextEditingController(),
  );
  late final V3MoodMedia _media;
  late final MoodFileVault _vault;

  Timer? _tick;
  int _seconds = 0;
  File? _raw;
  String? _rawId;
  bool _denied = false;
  final List<double> _live = <double>[];
  final math.Random _random = math.Random(7);

  MoodFormController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _line.text = _c.draft.line;
    for (var i = 0; i < 3; i++) {
      _goods[i].text = _c.draft.goodThings[i];
    }
    _media = ref.read(v3MoodMediaProvider);
    _vault = ref.read(v3MoodFileVaultProvider);
    _c.stopRecording = _stop;
    _c.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    _c.stopRecording = null;
    _tick?.cancel();
    if (_c.recording) {
      _c.recording = false;
      final raw = _raw;
      unawaited(
        _media.stopRecording().then((_) {
          if (raw != null) return _deleteQuietly(raw);
        }),
      );
    }
    _line.dispose();
    for (final g in _goods) {
      g.dispose();
    }
    super.dispose();
  }

  // --- photo ---------------------------------------------------------------

  Future<void> _addPhoto() async {
    final camera = await V3MoodPhotoSheet.show(context, shared: widget.shared);
    if (camera == null || !mounted) return;
    List<int>? bytes;
    try {
      bytes = await _media.photo(camera: camera);
    } catch (_) {
      bytes = null;
    }
    if (bytes == null || !mounted) return;
    _c.setPhoto(Uint8List.fromList(bytes));
  }

  // --- voice ---------------------------------------------------------------

  Future<void> _record() async {
    final id = generateCoveUuid();
    // The recorder writes to a scratch file; only Save seals and keeps it.
    final raw = await _vault.recorderFile(id);
    if (raw == null || !mounted) return;
    final ok = await _media.startRecording(raw.path);
    if (!mounted) return;
    if (!ok) {
      setState(() => _denied = true);
      return;
    }
    _raw = raw;
    _rawId = id;
    _seconds = 0;
    _live.clear();
    _denied = false;
    _c.recording = true;
    setState(() {});
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        'Recording',
        Directionality.of(context),
      ),
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _seconds++;
        _live.add(0.2 + _random.nextDouble() * 0.8);
      });
      if (_seconds >= kMoodVoiceMaxSeconds) unawaited(_stop());
    });
  }

  Future<void> _stop() async {
    _tick?.cancel();
    _tick = null;
    if (!_c.recording) return;
    _c.recording = false;
    await _media.stopRecording();
    final raw = _raw, id = _rawId;
    _raw = null;
    _rawId = null;
    if (raw != null && id != null) {
      _c.setVoice(raw, id, math.max(1, _seconds));
    }
    if (mounted) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          'Recording stopped',
          Directionality.of(context),
        ),
      );
      setState(() {});
    }
  }

  // --- build ---------------------------------------------------------------

  void _set(MoodDraft next) => _c.draft = next;

  @override
  Widget build(BuildContext context) {
    final draft = _c.draft;
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final small = V3Text.small.copyWith(color: V3Colors.graphite);

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: V3Space.lg, bottom: V3Space.xs),
      child: Semantics(
        header: true,
        child: Text(text.toUpperCase(), style: caps),
      ),
    );

    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final f in kMoodFeelings) ...[
            V3Chip(
              key: V3MoodForm.feelingKey(f),
              label: f,
              variant: V3ChipVariant.filter,
              selected: draft.feelings.contains(f),
              onSelected: (on) => _set(
                _c.draft.copyWith(
                  feelings: on
                      ? orderedMoodFeelings([..._c.draft.feelings, f])
                      : [
                          for (final x in _c.draft.feelings)
                            if (x != f) x,
                        ],
                ),
              ),
            ),
            const SizedBox(width: V3Space.sm),
          ],
        ],
      ),
    );

    final showMic = !_c.recording && !_c.hasVoice;
    final line = _MoodField(
      key: V3MoodForm.lineKey,
      controller: _line,
      hint: 'Start writing',
      label: widget.isToday ? 'Today in a line' : 'The day in a line',
      onChanged: (v) => _set(_c.draft.copyWith(line: v)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // One photo a day: the button goes once one is on.
          if (!_c.hasPhoto)
            MoodIconButton(
              key: V3MoodForm.photoKey,
              icon: V3IconKey.image,
              label: 'Add a photo',
              onTap: () => unawaited(_addPhoto()),
            ),
          if (showMic)
            MoodIconButton(
              key: V3MoodForm.voiceKey,
              icon: V3IconKey.mic,
              label: 'Record a voice note',
              onTap: () => unawaited(_record()),
            ),
        ],
      ),
    );

    Widget? voice;
    String? note;
    if (_c.recording) {
      voice = _RecordingBar(
        seconds: _seconds,
        live: _live,
        onStop: () => unawaited(_stop()),
      );
      // Entry 33 said 2 minutes; the limit stays 60 seconds (Phase 8, V3.18).
      note = 'Tap stop when you’re done. Up to 60 seconds.';
    } else if (_c.newVoice != null) {
      voice = V3MoodVoiceNote(
        rawPath: _c.newVoice!.path,
        seconds: _c.newVoiceSeconds,
        onDelete: _c.removeVoice,
      );
      note = 'Voice note saved. Play it, or tap × to record again.';
    } else if (_c.keepsSavedVoice) {
      voice = V3MoodVoiceNote(saved: _c.savedVoice, onDelete: _c.removeVoice);
      note = 'Voice note saved. Play it, or tap × to record again.';
    }
    // V3.19g item 6: with Just me on, the V3.18i words follow the frame's.
    // NO-FRAME: the frames (692:43555, 692:43684) show a shared day only.
    if (note != null && !widget.shared) {
      note = '$note ${MoodJustMeCopy.staysHere}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3MoodControl(
          level: draft.level,
          fine: draft.fine,
          onChanged: (l, f) => _set(_c.draft.copyWith(level: l, fine: f)),
        ),
        label('How it felt'),
        const SizedBox(height: V3Space.xs),
        chips,
        label(widget.isToday ? 'Today in a line' : 'The day in a line'),
        if (_c.hasPhoto) _photoRow(),
        line,
        if (_denied)
          Padding(
            key: V3MoodForm.micLineKey,
            padding: const EdgeInsets.only(top: V3Space.sm),
            child: Text(
              'Cove needs the microphone to record. You can allow it in '
              "your phone's settings.",
              style: small,
            ),
          ),
        if (voice != null) ...[
          const SizedBox(height: V3Space.gridGap),
          voice,
          const SizedBox(height: V3Space.sm),
          Text(note!, key: V3MoodForm.noteKey, style: small),
        ],
        if (_c.hasPhoto) ...[
          const SizedBox(height: V3Space.sm),
          // Figma 692:46319 on a shared day. NO-FRAME (V3.19g item 6): with
          // Just me on, V3.18i's "It stays on this phone." takes the place
          // of the sharing words.
          Text(
            widget.shared
                ? 'Tap × to take it off. The photo shows on the day, for both '
                      'of you.'
                : 'Tap × to take it off. ${MoodJustMeCopy.staysHere}',
            key: V3MoodForm.photoLineKey,
            style: small,
          ),
        ],
        label('Three good things'),
        for (var i = 0; i < 3; i++)
          _MoodField(
            key: V3MoodForm.goodKey(i + 1),
            controller: _goods[i],
            hint: 'Add one',
            label: 'Good thing ${i + 1}',
            leading: Padding(
              padding: const EdgeInsetsDirectional.only(end: V3Space.sm),
              child: Text(
                '${i + 1}',
                style: V3Text.monoSmall.copyWith(
                  color: V3Colors.graphite,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            onChanged: (v) {
              final g = [..._c.draft.goodThings];
              g[i] = v;
              _set(_c.draft.copyWith(goodThings: g));
            },
          ),
      ],
    );
  }

  /// A 40 thumbnail, "Photo added" and × (Figma 692:46319); the thumbnail
  /// and × are separate 48 targets.
  Widget _photoRow() {
    final home = ref.read(activeHomeIdProvider) ?? '';
    final bytes = _c.newPhoto;
    return Row(
      key: V3MoodForm.photoRowKey,
      children: [
        V3MinTapArea(
          child: bytes != null
              ? V3MoodPhotoThumb.bytes(bytes)
              : V3MoodPhotoThumb(
                  attachment: _c.savedPhoto!,
                  vault: _vault,
                  homeId: home,
                ),
        ),
        const SizedBox(width: V3Space.sheetTopPadding),
        Expanded(
          child: Text(
            'Photo added',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
        MoodIconButton(
          key: V3MoodForm.removePhotoKey,
          icon: V3IconKey.close,
          label: 'Remove the photo',
          onTap: _c.removePhoto,
        ),
      ],
    );
  }
}

/// A line field 44 tall with a hairline under it.
class _MoodField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final String label;
  final ValueChanged<String> onChanged;
  final Widget? leading;
  final Widget? trailing;

  const _MoodField({
    super.key,
    required this.controller,
    required this.hint,
    required this.label,
    required this.onChanged,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: V3Size.sectionHeight),
    decoration: const BoxDecoration(
      border: Border(
        bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
      ),
    ),
    child: Row(
      children: [
        if (leading != null) ExcludeSemantics(child: leading),
        Expanded(
          child: V3MinTapArea(
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: V3Text.secondary.copyWith(color: V3Colors.ink),
                cursorColor: V3Colors.burnt,
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: V3Text.secondary.copyWith(color: V3Colors.midText),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: V3Space.sheetTopPadding,
                  ),
                ),
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A graphite icon, 36 wide in the frame; the ring makes the target 48.
class MoodIconButton extends StatelessWidget {
  final V3IconKey icon;
  final String label;
  final VoidCallback? onTap;

  const MoodIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => V3MinTapArea(
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: V3Size.minTapTarget / 2,
        child: SizedBox(
          width: V3Size.minTapTarget * 3 / 4,
          height: V3Size.minTapTarget,
          child: Center(
            child: V3Icons.of(
              icon,
              size: V3Size.itemSheetIcon,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The pill the recording bar and the player share (prototype `.md-rec`,
/// `.md-au`): `paper`, 56 high, round ends.
class _Pill extends StatelessWidget {
  final Widget child;
  final bool burntEdge;
  final EdgeInsets padding;
  const _Pill({
    super.key,
    required this.child,
    required this.padding,
    this.burntEdge = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
    padding: padding,
    decoration: CoveShape.decoration(
      V3Radius.pill,
      color: V3Colors.paper,
      smoothing: V3Radius.smoothing,
      side: burntEdge
          ? const BorderSide(color: V3Colors.burnt, width: V3Size.iconStroke)
          : BorderSide.none,
    ),
    child: child,
  );
}

/// The 40 ink circle with a play, pause or stop mark.
class _RoundButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final CustomPainter mark;
  const _RoundButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.mark,
  });

  @override
  Widget build(BuildContext context) => V3MinTapArea(
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: V3Size.iconPlate,
          height: V3Size.iconPlate,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: V3Colors.ink,
          ),
          alignment: Alignment.center,
          child: CustomPaint(
            size: const Size.square(V3Size.linkArrow),
            painter: mark,
          ),
        ),
      ),
    ),
  );
}

enum _Mark { play, pause, stop }

class _MarkPainter extends CustomPainter {
  final _Mark mark;
  const _MarkPainter(this.mark);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = V3Colors.paper;
    final w = size.width, h = size.height;
    switch (mark) {
      case _Mark.play:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.25, h * 0.14)
            ..lineTo(w * 0.86, h * 0.5)
            ..lineTo(w * 0.25, h * 0.86)
            ..close(),
          p,
        );
      case _Mark.pause:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.2, h * 0.14, w * 0.22, h * 0.72),
          p,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.58, h * 0.14, w * 0.22, h * 0.72),
          p,
        );
      case _Mark.stop:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.07, h * 0.07, w * 0.86, h * 0.86),
          p,
        );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.mark != mark;
}

/// Bars, 2 wide, filled from the left in ink up to [played], the rest ghost.
class _WavePainter extends CustomPainter {
  final List<double> bars;
  final double played;
  final bool alignEnd;
  const _WavePainter(this.bars, {this.played = 0, this.alignEnd = false});

  static const double _bar = 2;
  static const double _gap = 2;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final fit = (size.width / (_bar + _gap)).floor();
    final shown = bars.length > fit ? bars.sublist(bars.length - fit) : bars;
    final step = alignEnd || shown.length < 2
        ? _bar + _gap
        : (size.width - _bar) / (shown.length - 1);
    final start = alignEnd ? size.width - shown.length * (_bar + _gap) : 0.0;
    final paint = Paint()
      ..strokeWidth = _bar
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < shown.length; i++) {
      final x = start + i * step + _bar / 2;
      final half = math.max(_bar, shown[i] * size.height) / 2;
      paint.color = alignEnd || x / size.width < played
          ? V3Colors.ink
          : V3Colors.ghost;
      canvas.drawLine(
        Offset(x, size.height / 2 - half),
        Offset(x, size.height / 2 + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.played != played || old.bars.length != bars.length;
}

/// A steady wave from [seed]: a voice note's shape is not kept, so the
/// player draws the same bars for the same note every time.
List<double> _barsFor(String seed) {
  final r = math.Random(seed.hashCode);
  return [for (var i = 0; i < 34; i++) 0.2 + r.nextDouble() * 0.8];
}

/// A burnt dot, "Recording", the live wave, the mono timer and stop
/// (Figma 692:43555, prototype `.md-rec`).
class _RecordingBar extends StatelessWidget {
  final int seconds;
  final List<double> live;
  final VoidCallback onStop;
  const _RecordingBar({
    required this.seconds,
    required this.live,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) => _Pill(
    key: V3MoodForm.recordingKey,
    burntEdge: true,
    padding: const EdgeInsets.only(left: V3Space.pickerGap, right: V3Space.sm),
    child: Row(
      children: [
        Container(
          width: V3Size.legendDot,
          height: V3Size.legendDot,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: V3Colors.burnt,
          ),
        ),
        const SizedBox(width: V3Space.gridGap),
        // Tight, so the word and the wave share the row and stop sits at
        // the right end (a loose Flexible left a gap after stop).
        Expanded(
          child: Text(
            'Recording',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: V3Text.secondary.copyWith(
              color: V3Colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: V3Space.gridGap),
        Expanded(
          child: ExcludeSemantics(
            child: CustomPaint(
              size: const Size.fromHeight(V3Size.fabIcon),
              painter: _WavePainter(live, alignEnd: true),
            ),
          ),
        ),
        const SizedBox(width: V3Space.gridGap),
        Semantics(
          label: 'Recording, $seconds seconds',
          excludeSemantics: true,
          child: Text(
            moodClock(seconds),
            key: V3MoodForm.timeKey,
            style: V3Text.monoSmall.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(width: V3Space.xs),
        _RoundButton(
          key: V3MoodForm.stopKey,
          label: 'Stop recording',
          onTap: onStop,
          mark: const _MarkPainter(_Mark.stop),
        ),
      ],
    ),
  );
}

/// A voice note as a small player: play, the wave (the played part in ink),
/// the length and, while editing, × (Figma 692:43684, prototype `mdAudio`).
/// [rawPath] plays a recording not saved yet; [saved] a sealed one.
class V3MoodVoiceNote extends ConsumerStatefulWidget {
  static const ValueKey<String> key_ = ValueKey<String>('v3_mood_voice_note');
  static const ValueKey<String> playKey = ValueKey<String>('v3_mood_play');
  static const ValueKey<String> deleteKey = ValueKey<String>(
    'v3_mood_delete_voice',
  );
  static const ValueKey<String> lengthKey = ValueKey<String>(
    'v3_mood_voice_length',
  );

  final LocalMoodAttachment? saved;
  final String? rawPath;
  final int? seconds;
  final VoidCallback? onDelete;

  const V3MoodVoiceNote({
    super.key,
    this.saved,
    this.rawPath,
    this.seconds,
    this.onDelete,
  });

  @override
  ConsumerState<V3MoodVoiceNote> createState() => _V3MoodVoiceNoteState();
}

class _V3MoodVoiceNoteState extends ConsumerState<V3MoodVoiceNote>
    with SingleTickerProviderStateMixin {
  late final V3MoodMedia _media;
  late final MoodFileVault _vault;
  late final AnimationController _played = AnimationController(vsync: this);
  StreamSubscription<void>? _done;
  bool _playing = false;
  int? _length;

  @override
  void initState() {
    super.initState();
    _media = ref.read(v3MoodMediaProvider);
    _vault = ref.read(v3MoodFileVaultProvider);
    _length =
        widget.seconds ??
        (widget.saved == null ? null : moodVoiceLength(widget.saved!.id));
    _done = _media.playbackDone.listen((_) => _finished());
  }

  @override
  void dispose() {
    unawaited(_done?.cancel());
    if (_playing) {
      unawaited(
        _media.stopPlaying().then(
          (_) => _vault.clearPlayback(),
          onError: (_) {},
        ),
      );
    }
    _played.dispose();
    super.dispose();
  }

  void _finished() {
    if (!mounted || !_playing) return;
    _played.value = 1;
    setState(() => _playing = false);
    unawaited(_vault.clearPlayback());
  }

  Future<void> _toggle() async {
    if (_playing) {
      _played.stop();
      setState(() => _playing = false);
      await _media.stopPlaying();
      await _vault.clearPlayback();
      return;
    }
    setState(() => _playing = true);
    try {
      await _media.stopPlaying();
      String? path = widget.rawPath;
      final saved = widget.saved;
      if (path == null && saved != null) {
        final home = ref.read(activeHomeIdProvider);
        if (home == null) throw StateError('no home');
        await _vault.clearPlayback();
        path = (await _vault.playbackCopy(
          homeId: home,
          rel: saved.localPath,
        ))?.path;
      }
      if (path == null || !mounted || !_playing) {
        if (mounted) setState(() => _playing = false);
        return;
      }
      if (_length == null) {
        final d = await _media.lengthOf(path);
        if (d != null && saved != null) {
          _voiceLengths[saved.id] = math.max(1, d.inSeconds);
        }
        if (mounted && d != null) {
          setState(() => _length = math.max(1, d.inSeconds));
        }
      }
      await _media.play(path);
      final len = _length;
      if (mounted && len != null && !MediaQuery.disableAnimationsOf(context)) {
        _played.duration = Duration(seconds: len);
        unawaited(_played.forward(from: 0).orCancel.catchError((_) {}));
      }
    } catch (_) {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Decorative: a saved note's wave follows its id; one not saved yet
    // follows its length, so it draws the same every time.
    final seed = widget.saved?.id ?? 'raw:${widget.seconds ?? 0}';
    final bars = _barsFor(seed);
    final len = _length;
    return _Pill(
      key: V3MoodVoiceNote.key_,
      padding: EdgeInsets.only(
        left: V3Space.sm,
        right: widget.onDelete == null ? V3Space.gridGap : V3Space.xs,
      ),
      child: Row(
        children: [
          _RoundButton(
            key: V3MoodVoiceNote.playKey,
            label: _playing ? 'Pause the voice note' : 'Play the voice note',
            onTap: () => unawaited(_toggle()),
            mark: _MarkPainter(_playing ? _Mark.pause : _Mark.play),
          ),
          const SizedBox(width: V3Space.xs),
          Expanded(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _played,
                builder: (_, _) => CustomPaint(
                  size: const Size.fromHeight(V3Size.fabIcon),
                  painter: _WavePainter(
                    bars,
                    played: _playing || _played.value < 1 ? _played.value : 0,
                  ),
                ),
              ),
            ),
          ),
          if (len != null) ...[
            const SizedBox(width: V3Space.gridGap),
            Semantics(
              label: 'Length ${moodSpokenLength(len)}',
              excludeSemantics: true,
              child: Text(
                moodClock(len),
                key: V3MoodVoiceNote.lengthKey,
                style: V3Text.monoSmall.copyWith(
                  color: V3Colors.graphite,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
          if (widget.onDelete != null)
            MoodIconButton(
              key: V3MoodVoiceNote.deleteKey,
              icon: V3IconKey.close,
              label: 'Delete the voice note',
              onTap: widget.onDelete,
            )
          else
            const SizedBox(width: V3Space.xs),
        ],
      ),
    );
  }
}

/// "24 seconds", "1 minute 5 seconds".
String moodSpokenLength(int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  String unit(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';
  if (m == 0) return unit(s, 'second');
  return s == 0
      ? unit(m, 'minute')
      : '${unit(m, 'minute')} ${unit(s, 'second')}';
}

/// A photo thumbnail, 40 in the frame. A tap opens it full screen.
class V3MoodPhotoThumb extends StatefulWidget {
  static const ValueKey<String> openKey = ValueKey<String>(
    'v3_mood_photo_open',
  );

  final LocalMoodAttachment? attachment;
  final MoodFileVault? vault;
  final String homeId;
  final Uint8List? memory;
  final double size;

  const V3MoodPhotoThumb({
    super.key,
    required LocalMoodAttachment this.attachment,
    required MoodFileVault this.vault,
    required this.homeId,
    this.size = V3Size.iconPlate,
  }) : memory = null;

  const V3MoodPhotoThumb.bytes(
    Uint8List this.memory, {
    super.key,
    this.size = V3Size.iconPlate,
  }) : attachment = null,
       vault = null,
       homeId = '';

  @override
  State<V3MoodPhotoThumb> createState() => _V3MoodPhotoThumbState();
}

/// Decrypts the photo into memory once per attachment; never to disk.
class _V3MoodPhotoThumbState extends State<V3MoodPhotoThumb> {
  late Future<Uint8List?> _bytes = _load();
  final GlobalKey _reveal = GlobalKey();

  Future<Uint8List?> _load() {
    final m = widget.memory;
    if (m != null) return Future<Uint8List?>.value(m);
    return widget.vault!.read(
      homeId: widget.homeId,
      rel: widget.attachment!.localPath,
    );
  }

  @override
  void didUpdateWidget(V3MoodPhotoThumb old) {
    super.didUpdateWidget(old);
    if (old.memory != widget.memory ||
        old.attachment?.id != widget.attachment?.id ||
        old.attachment?.localPath != widget.attachment?.localPath) {
      _bytes = _load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _bytes,
    builder: (context, snap) {
      final bytes = snap.data;
      final size = widget.size;
      final placeholder = Container(
        width: size,
        height: size,
        decoration: CoveShape.decoration(
          V3Radius.iconPlate,
          color: V3Colors.mist,
          smoothing: V3Radius.smoothing,
        ),
        alignment: Alignment.center,
        child: V3Icons.of(
          V3IconKey.image,
          size: V3Size.itemSheetIcon,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
      );
      Widget thumb(ImageProvider? image) => CoveShape.clip(
        V3Radius.iconPlate,
        smoothing: V3Radius.smoothing,
        SizedBox(
          width: size,
          height: size,
          child: V3PhotoReveal(
            key: _reveal,
            image: image,
            failed: false,
            failedChild: placeholder,
          ),
        ),
      );
      if (snap.connectionState != ConnectionState.done) {
        return Semantics(image: true, label: 'Photo', child: thumb(null));
      }
      if (bytes == null) {
        return Semantics(image: true, label: 'Photo', child: placeholder);
      }
      void open() =>
          unawaited(V3PhotoViewerPage.push(context, pages: [() => _bytes]));
      return Semantics(
        image: true,
        button: true,
        label: 'Photo',
        onTap: open,
        excludeSemantics: true,
        child: GestureDetector(
          key: V3MoodPhotoThumb.openKey,
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: thumb(
            ResizeImage(
              MemoryImage(bytes),
              width: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            ),
          ),
        ),
      );
    },
  );
}

/// **Just me** above Save mood (`V3.19g`, entry 48, Figma 692:43455;
/// prototype `wave8.js` `.md-priv`): SemiBold 15, the line under it, the
/// switch on the right. One control: "Just me, off. Off, so Ancy sees it
/// once you save." At large text the words wrap beside the switch.
class V3MoodJustMeRow extends StatelessWidget {
  static const ValueKey<String> rowKey = ValueKey<String>('v3_mood_just_me');
  static const ValueKey<String> lineKey = ValueKey<String>(
    'v3_mood_just_me_line',
  );

  /// True while Just me is on (the day is private).
  final bool on;
  final String partnerName;
  final ValueChanged<bool> onChanged;

  const V3MoodJustMeRow({
    super.key,
    required this.on,
    required this.partnerName,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final line = on ? MoodJustMeCopy.on : MoodJustMeCopy.off(partnerName);
    return Semantics(
      container: true,
      toggled: on,
      label: MoodJustMeCopy.title,
      hint: line,
      excludeSemantics: true,
      onTap: () => onChanged(!on),
      child: GestureDetector(
        key: rowKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!on),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      MoodJustMeCopy.title,
                      style: V3Text.pill.copyWith(
                        color: V3Colors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: V3Space.xxs),
                    Text(
                      line,
                      key: lineKey,
                      style: V3Text.small.copyWith(color: V3Colors.graphite),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: V3Space.gridGap),
              V3TimeSwitch(on: on),
            ],
          ),
        ),
      ),
    );
  }
}
