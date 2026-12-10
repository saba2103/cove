import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/shape/cove_shape.dart';
import '../../core/theme/cove_tokens.dart';
import '../../core/widgets/cove_card.dart';
import '../../core/widgets/cove_pill_button.dart';
import '../../core/widgets/cove_pill_input.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../auth/auth_controller.dart';
import '../home/home_controller.dart';
import '../../v3/documents/paper_file_store.dart' show wipeMoreFiles;
import '../../sync/db/app_database.dart';
import '../../v3/documents/documents_providers.dart'
    show v3PaperFilesRootProvider;
import '../../v3/more/more_files.dart' show MoreFilesRoot;
import '../../v3/more/files/file_sync_providers.dart';
import '../../v3/more/files/file_sync_service.dart';
import '../../v3/more/files/file_transfers.dart';
import '../../core/storage/app_file_stores.dart';
import '../../v3/home/v3_home_photo_controller.dart'
    show V3HomePhotoNotifier, v3HomePhotoProvider;

class DeleteDataDialog extends ConsumerStatefulWidget {
  const DeleteDataDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DeleteDataDialog(),
    );
  }

  @override
  ConsumerState<DeleteDataDialog> createState() => _DeleteDataDialogState();
}

class _DeleteDataDialogState extends ConsumerState<DeleteDataDialog> {
  static const double _kConfirmPromptTopGap =
      16.0; // (literal) 16dp gap above confirmation prompt

  final TextEditingController _confirmController = TextEditingController();
  bool _isDeleting = false;

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cv = context.cv;
    final isConfirmed = _confirmController.text.trim() == 'DELETE';

    return AlertDialog(
      backgroundColor: cv.surfaceCard,
      shape: CoveShape.border(CoveRadius.card),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(CoveSpace.sm),
            decoration: BoxDecoration(
              color: cv.statusAlert.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.warning_amber_rounded,
              color: cv.statusAlert,
              size: CoveSize.avatarInline,
            ),
          ),
          const SizedBox(width: CoveSpace.md),
          Expanded(
            child: Text(
              'Delete Local Data',
              style: CoveType.rowTitle.copyWith(color: cv.textPrimary),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'This permanently wipes all local decrypted projections, cached event logs, and encryption keys from this device.',
              style: CoveType.body.copyWith(color: cv.textPrimary),
            ),
            const SizedBox(height: CoveSpace.md),
            CoveCard(
              padding: const EdgeInsets.all(CoveSpace.md),
              child: Text(
                'Note: If your partner is connected, their copy of the Home and history remains safe on their device.',
                style: CoveType.rowSub.copyWith(color: cv.textSecondary),
              ),
            ),
            const SizedBox(height: _kConfirmPromptTopGap),
            Text(
              'Type "DELETE" below to confirm:',
              style: CoveType.rowSub.copyWith(
                color: cv.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: CoveSpace.sm),
            CovePillInput(
              controller: _confirmController,
              hintText: 'DELETE',
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.symmetric(
        horizontal: CoveSpace.gutter,
        vertical: _kConfirmPromptTopGap,
      ),
      actions: [
        TextButton(
          onPressed:
              _isDeleting ? null : () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel',
            style: CoveType.readout.copyWith(color: cv.textSecondary),
          ),
        ),
        CovePillButton(
          label: _isDeleting ? 'Deleting...' : 'Delete Everything',
          variant: CoveButtonVariant.secondary,
          isCompact: true,
          onPressed: (isConfirmed && !_isDeleting)
              ? () async {
                  setState(() => _isDeleting = true);
                  await _purgeAllLocalData();
                  if (context.mounted) {
                    Navigator.of(context).pop(true);
                  }
                }
              : null,
        ),
      ],
    );
  }

  Future<void> _purgeAllLocalData() => purgeAllLocalData(ref);
}

/// What happened to this phone's open invite link before Delete everything
/// wiped it (V3.11j).
enum InviteLinkBeforeWipe {
  /// No open link (none made, or it was used, expired or cancelled).
  none,

  /// The open link was cancelled; it no longer works.
  cancelled,

  /// The phone had an open link and could not cancel it (offline, or the
  /// call failed). It may still work until it expires.
  failed,
}

/// V3.11j: cancels the open invite link this phone made for [homeId], with
/// the call the invite screen uses, before Delete everything wipes. Never
/// throws, so it never blocks the wipe. Logs nothing about the link.
Future<InviteLinkBeforeWipe> cancelOpenInviteLinkBeforeWipe(
  HomeController controller,
  String homeId, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  if (homeId.isEmpty) return InviteLinkBeforeWipe.none;
  final open = await controller.hasOpenInviteLink(homeId);
  if (!open) return InviteLinkBeforeWipe.none;
  try {
    await controller.cancelInviteLink(homeId: homeId).timeout(timeout);
    return InviteLinkBeforeWipe.cancelled;
  } catch (_) {
    return InviteLinkBeforeWipe.failed;
  }
}

/// Wipes this phone: every table, the paper and mood files, the keys, the
/// active home, then signs out. Shared by [DeleteDataDialog] (v2) and the v3
/// Delete everything sheet. Returns what the removal of stored copies did
/// (`V3.18h`); the wipe happens whatever it says.
Future<StoredFilesRemoval> purgeAllLocalData(WidgetRef ref) async {
  // 0. The stored copies of files this phone uploaded (V3.18h).
  final files = await deleteAllStoredFiles(
    ref.read(appDatabaseProvider),
    ref.read(fileSyncServiceProvider),
  );

  // 1. Every table and every file the app wrote (V3.9e).
  await wipeThisPhoneData(
    ref.read(appDatabaseProvider),
    ref.read(v3PaperFilesRootProvider),
    roots: ref.read(appFileRootsProvider),
  );
  ref.invalidate(v3HomePhotoProvider);

  // 2. Wipe secure storage keys
  try {
    const storage = FlutterSecureStorage();
    await storage.deleteAll();
  } catch (_) {}

  // 3. Clear active home
  ref.read(activeHomeIdProvider.notifier).setActiveHome('');

  // 4. Sign out
  await ref.read(authProvider.notifier).signOut();
  return files;
}

/// `V3.18h` item 6: before Delete everything, removes this phone's stored
/// copies for every home on it. Copies it cannot reach are counted, not
/// kept: the wipe that follows leaves no note of them. Never throws.
Future<StoredFilesRemoval> deleteAllStoredFiles(
  AppDatabase db,
  FileSyncService? service,
) async {
  if (service == null) return StoredFilesRemoval.none;
  var removed = 0;
  var unreachable = 0;
  try {
    // Every home on this phone, and any home left earlier whose removals
    // are still queued.
    final homes = <String>{
      for (final h in await db.select(db.localHomes).get()) h.id,
      for (final row in await db.select(db.localFileTransfers).get())
        if (row.direction == FileTransferDirection.remove)
          ?FileTransfers.remoteNameOf(row)?.split('/').first,
    };
    for (final home in homes) {
      final r = await service.deleteAllStoredForHome(home);
      removed += r.removed;
      unreachable += r.unreachable;
    }
  } catch (_) {}
  return StoredFilesRemoval(removed: removed, unreachable: unreachable);
}

/// Empties every table on this phone (v2 and every v3 table, `V3.8j`), then
/// deletes every file the app wrote (`V3.9e`): the private folder of paper
/// files and Mood attachments, Home and goal photos, the Mood playback and
/// recorder scratch files, picker copies, and everything else in the
/// documents, support, cache, temp and external folders. The database file
/// stays open and empty. Never touches the relay or the partner's phone.
Future<void> wipeThisPhoneData(
  AppDatabase db,
  MoreFilesRoot root, {
  AppFileRoots roots = defaultAppFileRoots,
}) async {
  for (final table in db.allTables) {
    try {
      await db.delete(table).go();
    } catch (_) {}
  }
  // Deleted rows can linger in free pages and the journal; rewrite the file.
  try {
    await db.customStatement('VACUUM');
    await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  } catch (_) {}
  await wipeMoreFiles(root);
  await wipePhotoPrefs();
  V3HomePhotoNotifier.cachedPhotos.clear();
  await wipeAppFiles(roots);
}

/// Every folder root the app writes to (tests point it at a temp folder).
final appFileRootsProvider = Provider<AppFileRoots>((ref) => defaultAppFileRoots);
