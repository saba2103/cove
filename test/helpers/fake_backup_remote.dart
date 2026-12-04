import 'dart:io' show SocketException;
import 'dart:typed_data';

import 'package:cove/features/backup/backup_scheduler.dart';
import 'package:cove/features/backup/drive_backup_remote.dart';
import 'package:flutter/material.dart' show TimeOfDay;

/// In-memory stand-in for Google Drive's appDataFolder.
class FakeBackupRemote implements BackupRemote {
  final Map<String, (RemoteBackupFile, Uint8List)> files = {};
  bool supported;
  String? email;
  Object? connectError;
  Object? uploadError;
  int connectCalls = 0;
  int _counter = 0;

  FakeBackupRemote({this.supported = true, this.email = 'alex@gmail.com'});

  @override
  bool get isSupported => supported;

  @override
  Future<String?> connect() async {
    connectCalls++;
    if (connectError != null) throw connectError!;
    return email;
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<RemoteBackupFile> upload(Uint8List bytes, {required DateTime createdAt, String? deviceLabel}) async {
    if (uploadError != null) throw uploadError!;
    final id = 'file-${_counter++}';
    // Guarantee strictly increasing timestamps for ordering.
    final stamped = createdAt.add(Duration(milliseconds: _counter));
    final meta = RemoteBackupFile(id: id, createdAt: stamped, sizeBytes: bytes.length, deviceLabel: deviceLabel);
    files[id] = (meta, Uint8List.fromList(bytes));
    return meta;
  }

  @override
  Future<List<RemoteBackupFile>> list() async {
    return files.values.map((e) => e.$1).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<Uint8List> download(String fileId) async {
    final entry = files[fileId];
    if (entry == null) throw StateError('No such file $fileId');
    return entry.$2;
  }

  @override
  Future<void> delete(String fileId) async {
    files.remove(fileId);
    fileCopies.remove(fileId);
  }

  /// Paper and mood file copies (`V3.8g`): id to (name, bytes).
  final Map<String, (String, Uint8List)> fileCopies = {};
  int fileCopyUploads = 0;
  int fileCopyDownloads = 0;

  /// When set, a file copy upload throws after this many uploads.
  int? failFileCopyUploadsAfter;

  @override
  Future<List<RemoteFileCopy>> listFileCopies() async => [
        for (final e in fileCopies.entries)
          RemoteFileCopy(id: e.key, name: e.value.$1, sizeBytes: e.value.$2.length),
      ];

  @override
  Future<void> uploadFileCopy(String name, Stream<List<int>> bytes, int length) async {
    if (failFileCopyUploadsAfter != null && fileCopyUploads >= failFileCopyUploadsAfter!) {
      throw StateError('Upload failed');
    }
    final b = BytesBuilder(copy: false);
    await for (final c in bytes) {
      b.add(c);
    }
    final data = b.takeBytes();
    if (data.length != length) throw StateError('Length mismatch');
    fileCopyUploads++;
    fileCopies['copy-${_counter++}'] = (name, data);
  }

  /// When set, a file copy download throws (a dropped connection) once this
  /// many have succeeded.
  int? failFileCopyDownloadsAfter;

  @override
  Future<void> downloadFileCopy(String fileId, Future<void> Function(Stream<List<int>> bytes) consume) async {
    if (failFileCopyDownloadsAfter != null && fileCopyDownloads >= failFileCopyDownloadsAfter!) {
      throw const SocketException('Connection dropped');
    }
    final entry = fileCopies[fileId];
    if (entry == null) throw StateError('No such file $fileId');
    fileCopyDownloads++;
    // In chunks, like Drive.
    const chunk = 64 * 1024;
    final data = entry.$2;
    await consume(Stream<List<int>>.fromIterable([
      for (var i = 0; i < data.length; i += chunk)
        Uint8List.sublistView(data, i, i + chunk > data.length ? data.length : i + chunk),
    ]));
  }

  /// Replaces the bytes of the copy named [name] (a damaged Drive file).
  void damageFileCopy(String name) {
    final id = fileCopies.entries.firstWhere((e) => e.value.$1 == name).key;
    final data = Uint8List.fromList(fileCopies[id]!.$2);
    data[data.length ~/ 2] ^= 0xFF;
    fileCopies[id] = (name, data);
  }
}

/// Records scheduling calls instead of talking to WorkManager.
class FakeBackupScheduler implements BackupScheduler {
  bool scheduled = false;
  TimeOfDay? time;
  bool? wifiOnly;
  int scheduleCalls = 0;
  int resetCalls = 0;
  int cancelCalls = 0;

  @override
  bool get isSupported => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> schedule({required TimeOfDay time, required bool wifiOnly, bool reset = false}) async {
    scheduleCalls++;
    if (reset) resetCalls++;
    scheduled = true;
    this.time = time;
    this.wifiOnly = wifiOnly;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    scheduled = false;
  }
}
