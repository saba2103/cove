import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';

import '../../features/backup/backup_crypto.dart' show BackupCrypto;

/// A sealed file could not be opened: it was changed, cut short, or sealed
/// with another key (`V3.8g`).
class PaperFileDamagedException implements Exception {
  const PaperFileDamagedException();
  @override
  String toString() => 'The file is damaged.';
}

/// AES-256-GCM for paper files and Mood attachments (`V3.8g`, `V3.9e`).
///
/// Layout of a sealed file: `CVF1` (4 bytes), nonce (12), ciphertext + tag.
/// The key is never the home key itself: it is HKDF-SHA256 of the home key
/// with a fixed label, so a file key and the relay key never coincide.
abstract final class PaperCrypto {
  static const List<int> _magic = <int>[0x43, 0x56, 0x46, 0x31]; // CVF1
  static const int headerLength = 4 + BackupCrypto.nonceLength;
  static const int tagLength = BackupCrypto.tagBits ~/ 8;

  /// Bytes a sealed file adds to its plaintext.
  static const int overhead = headerLength + tagLength;

  static final Uint8List _aad = Uint8List.fromList(utf8.encode('cove-file/v1'));
  static final Uint8List _info =
      Uint8List.fromList(utf8.encode('cove-paper-files/v1'));

  /// The file key for a home, from its 256-bit home key.
  static Uint8List fileKey(Uint8List homeKey) {
    final hkdf = HKDFKeyDerivator(SHA256Digest())
      ..init(HkdfParameters(homeKey, BackupCrypto.keyLength, null, _info));
    final out = Uint8List(BackupCrypto.keyLength);
    hkdf.deriveKey(null, 0, out, 0);
    return out;
  }

  /// True when [bytes] start like a sealed file (`CVF1`). A JPEG, PNG, PDF
  /// or M4A never does, so a plain Mood file is told apart from a sealed one.
  static bool isSealed(List<int> bytes) {
    if (bytes.length < overhead) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  /// Seals [plain] with a random nonce, or with [nonce] when given.
  static Uint8List seal(Uint8List key, List<int> plain, {Uint8List? nonce}) {
    final n = nonce ?? BackupCrypto.randomBytes(BackupCrypto.nonceLength);
    final ct = _gcm(true, key, n, plain);
    return Uint8List(headerLength + ct.length)
      ..setAll(0, _magic)
      ..setAll(4, n)
      ..setAll(headerLength, ct);
  }

  /// Seals [plain] with a nonce derived from its content (HMAC-SHA256 under
  /// [key]), so the same file always seals to the same bytes. Used for the
  /// backup copy of a mood attachment, so an unchanged one is never uploaded
  /// twice. One key never seals two different plaintexts with one nonce.
  static Uint8List sealStable(Uint8List key, List<int> plain) {
    final mac = HMac(SHA256Digest(), 64)..init(KeyParameter(key));
    final digest = mac.process(Uint8List.fromList(plain));
    return seal(key, plain,
        nonce: Uint8List.sublistView(digest, 0, BackupCrypto.nonceLength));
  }

  /// Opens a sealed file. Throws [PaperFileDamagedException] when it was
  /// changed in any way or the key is wrong.
  static Uint8List open(Uint8List key, Uint8List sealed) {
    if (sealed.length < overhead) throw const PaperFileDamagedException();
    for (var i = 0; i < _magic.length; i++) {
      if (sealed[i] != _magic[i]) throw const PaperFileDamagedException();
    }
    final nonce = Uint8List.sublistView(sealed, 4, headerLength);
    try {
      return _gcm(false, key, nonce, Uint8List.sublistView(sealed, headerLength));
    } on InvalidCipherTextException {
      throw const PaperFileDamagedException();
    } on ArgumentError {
      throw const PaperFileDamagedException();
    }
  }

  /// [seal] on a background isolate (a 10 MB file takes seconds in Dart).
  static Future<Uint8List> sealInBackground(Uint8List key, Uint8List plain) =>
      compute(_sealArgs, <Uint8List>[key, plain]);

  /// [open] on a background isolate.
  static Future<Uint8List> openInBackground(Uint8List key, Uint8List sealed) =>
      compute(_openArgs, <Uint8List>[key, sealed]);

  static Uint8List _sealArgs(List<Uint8List> a) => seal(a[0], a[1]);
  static Uint8List _openArgs(List<Uint8List> a) => open(a[0], a[1]);

  static Uint8List _gcm(bool encrypt, Uint8List key, Uint8List nonce, List<int> input) {
    if (key.length != BackupCrypto.keyLength) {
      throw ArgumentError('Key must be ${BackupCrypto.keyLength} bytes.');
    }
    final cipher = GCMBlockCipher(AESEngine())
      ..init(encrypt, AEADParameters(KeyParameter(key), BackupCrypto.tagBits, nonce, _aad));
    return cipher.process(input is Uint8List ? input : Uint8List.fromList(input));
  }
}

/// Streaming SHA-256 of a file's bytes, chunk by chunk, so hashing a 10 MB
/// file never holds it in memory (`V3.8g` item 6).
class Sha256Sink {
  final SHA256Digest _d = SHA256Digest();
  void add(List<int> chunk) {
    final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    _d.update(bytes, 0, bytes.length);
  }

  String closeHex() {
    final out = Uint8List(_d.digestSize);
    _d.doFinal(out, 0);
    return hexOf(out);
  }

  static String hexOf(List<int> bytes) {
    final b = StringBuffer();
    for (final x in bytes) {
      b.write(x.toRadixString(16).padLeft(2, '0'));
    }
    return b.toString();
  }

  static String ofBytes(List<int> bytes) => (Sha256Sink()..add(bytes)).closeHex();

  static Future<String> ofStream(Stream<List<int>> stream) async {
    final s = Sha256Sink();
    await for (final c in stream) {
      s.add(c);
    }
    return s.closeHex();
  }
}
