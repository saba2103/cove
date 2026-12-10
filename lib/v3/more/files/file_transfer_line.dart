// What a person sees of a file's trip between the two phones (`V3.18i`):
// one small grey line on the file, never a banner or a toast, never red,
// never a count of tries. Nothing shows when all is well, and nothing on web.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import 'file_sync_providers.dart';
import 'file_transfers.dart';

/// The states a file line can show.
enum FileTransferLine {
  /// An 'up' row waiting or working.
  sending,

  /// A 'down' row not done yet.
  onItsWay,

  /// An 'up' row that failed; Try again runs it now.
  couldNotSend,

  /// An 'up' row refused (too big): it never leaves this phone.
  staysHere,
}

// NO-FRAME (PROPOSED, V3.18i): the file transfer line words.
abstract final class FileTransferLineCopy {
  static const String sending = 'Sending';
  static const String onItsWay = 'On its way';
  static const String couldNotSend = "Couldn't send.";
  static const String tryAgain = 'Try again';
  static const String staysHere = 'Stays on this phone';

  static String of(FileTransferLine line) => switch (line) {
        FileTransferLine.sending => sending,
        FileTransferLine.onItsWay => onItsWay,
        FileTransferLine.couldNotSend => '$couldNotSend $tryAgain',
        FileTransferLine.staysHere => staysHere,
      };
}

/// The one line for [rows] (one file's rows, or the rows of the files shown
/// together), or null when all is well. A failure comes first, then
/// anything still moving, then a refused file.
FileTransferLine? fileTransferLineFor(Iterable<LocalFileTransfer> rows) {
  var sending = false, coming = false, refused = false;
  for (final r in rows) {
    if (r.direction == FileTransferDirection.up) {
      switch (r.state) {
        case FileTransferState.failed:
          return FileTransferLine.couldNotSend;
        case FileTransferState.waiting || FileTransferState.working:
          sending = true;
        case FileTransferState.refused:
          refused = true;
      }
    } else if (r.direction == FileTransferDirection.down &&
        r.state != FileTransferState.done &&
        r.state != FileTransferState.refused) {
      coming = true;
    }
  }
  if (sending) return FileTransferLine.sending;
  if (coming) return FileTransferLine.onItsWay;
  if (refused) return FileTransferLine.staysHere;
  return null;
}

/// True only where files can travel: not on web (no files there) and with
/// Supabase set up, the same rule as the engine ([fileSyncServiceProvider]).
final v3FileTransfersShownProvider = Provider<bool>(
  (ref) => !kIsWeb && ref.watch(supabaseClientProvider) != null,
);

/// The transfer rows of one paper or mood entry, live. Empty on web.
final v3FileTransfersForParentProvider =
    StreamProvider.autoDispose.family<List<LocalFileTransfer>, String>(
  (ref, parentId) {
    if (!ref.watch(v3FileTransfersShownProvider)) {
      return Stream.value(const <LocalFileTransfer>[]);
    }
    final db = ref.watch(appDatabaseProvider);
    return (db.select(db.localFileTransfers)
          ..where((r) => r.parentId.equals(parentId)))
        .watch();
  },
);

/// Try again: the failed rows among [fileIds] are due now, then the engine
/// runs. Never waits for the network.
Future<void> retryFileTransfers(WidgetRef ref, Iterable<String> fileIds) async {
  await ref.read(fileTransfersProvider).retryNow(fileIds);
  ref.read(fileSyncServiceProvider)?.run();
}

/// The small grey line on a file. "Couldn't send." carries a Try again link
/// (44 square at least), read as one sentence with its action.
// NO-FRAME: file transfer line (Sending / On its way / Couldn't send. Try
// again / Stays on this phone), built from the small grey line pattern.
class V3FileTransferLineView extends StatelessWidget {
  static const ValueKey<String> lineKey = ValueKey('v3_file_transfer_line');
  static const ValueKey<String> retryKey = ValueKey('v3_file_transfer_retry');

  final FileTransferLine line;
  final VoidCallback? onRetry;

  const V3FileTransferLineView({super.key, required this.line, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final grey = V3Text.small.copyWith(color: V3Colors.graphite);
    if (line != FileTransferLine.couldNotSend) {
      return Text(FileTransferLineCopy.of(line), key: lineKey, style: grey);
    }
    final retry = onRetry;
    // The whole line is the link, at least the tap size tall (`V3.18i`).
    return Semantics(
      button: retry != null,
      label: FileTransferLineCopy.of(line),
      excludeSemantics: true,
      onTap: retry,
      child: GestureDetector(
        key: retryKey,
        behavior: HitTestBehavior.opaque,
        onTap: retry,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: V3Size.minTapTarget,
            minWidth: V3Size.minTapTarget,
          ),
          // Top-aligned, so it sits where the other lines do.
          child: Align(
            alignment: Alignment.topLeft,
            widthFactor: 1,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${FileTransferLineCopy.couldNotSend} '),
                  TextSpan(
                    text: FileTransferLineCopy.tryAgain,
                    style: grey.copyWith(
                      color: V3Colors.ink,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
              key: lineKey,
              style: grey,
            ),
          ),
        ),
      ),
    );
  }
}

/// The line for [rows] (filtered by [fileIds] when given, and by
/// [direction] when given), or nothing.
class V3FileTransferLineFor extends ConsumerWidget {
  final String parentId;
  final Set<String>? fileIds;
  final Set<String>? excludeFileIds;
  final String? direction;
  final EdgeInsetsGeometry padding;

  const V3FileTransferLineFor({
    super.key,
    required this.parentId,
    this.fileIds,
    this.excludeFileIds,
    this.direction,
    this.padding = const EdgeInsets.only(top: V3Space.xs),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = (ref.watch(v3FileTransfersForParentProvider(parentId)).value ??
            const <LocalFileTransfer>[])
        .where((r) =>
            (fileIds == null || fileIds!.contains(r.fileId)) &&
            !(excludeFileIds?.contains(r.fileId) ?? false) &&
            (direction == null || r.direction == direction))
        .toList();
    final line = fileTransferLineFor(rows);
    if (line == null) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: V3FileTransferLineView(
        line: line,
        onRetry: () => retryFileTransfers(ref, [
          for (final r in rows)
            if (r.state == FileTransferState.failed) r.fileId,
        ]),
      ),
    );
  }
}
