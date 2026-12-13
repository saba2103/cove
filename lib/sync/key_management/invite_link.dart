import 'dart:convert';
import 'dart:typed_data';

import 'pairing_crypto.dart';

/// The one-time invite link (V3.10h, decision d27), next to the 6-digit code.
///
/// The link carries only a random token: 32 bytes from libsodium's
/// `randombytes`, base64url without padding (43 characters, 256 bits). It says
/// nothing about the home or the people. The relay stores only the SHA-256 of
/// the token (`invite_links.token_hash`); the plain token reaches the relay
/// only inside the `lookup_invite_link` / `redeem_invite_link` calls, which
/// hash it and compare. Redeeming makes an ordinary 10-minute 6-digit code, and
/// the join then runs the code flow unchanged (two words, approval on the
/// inviter's phone, the home key sealed to the joiner's key).
abstract final class InviteLink {
  /// How long a link works.
  static const Duration lifetime = Duration(days: 7);

  /// Token bytes (256 bits).
  static const int tokenBytes = 32;

  /// base64url, no padding, of [tokenBytes].
  static final RegExp tokenShape = RegExp(r'^[A-Za-z0-9_-]{43}$');

  /// The web origin the link points at (`--dart-define=COVE_WEB_ORIGIN=
  /// https://...`). Until Saba sets it, the link is the `cove://` scheme,
  /// which opens Cove on a phone that has it and never touches a website.
  static const String webOrigin = String.fromEnvironment('COVE_WEB_ORIGIN');

  static const String scheme = 'cove';
  static const String path = 'join';

  /// A fresh token from libsodium's CSPRNG.
  static String newToken() {
    final bytes = PairingCrypto.sodium.randombytes.buf(tokenBytes);
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Lowercase hex SHA-256 of the token's UTF-8 bytes, the same as the SQL
  /// `encode(sha256(convert_to(token, 'UTF8')), 'hex')`.
  static String hashToken(String token) {
    final digest = PairingCrypto.sha256Bytes(
      Uint8List.fromList(utf8.encode(token)),
    );
    final b = StringBuffer();
    for (final byte in digest) {
      b.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return b.toString();
  }

  /// The shareable link. The token rides in the fragment (`#`), which a
  /// browser never sends to the web server.
  static String urlFor(String token, {String origin = webOrigin}) {
    final o = origin.trim();
    if (o.isEmpty) return '$scheme://$path#$token';
    final base = o.endsWith('/') ? o.substring(0, o.length - 1) : o;
    return '$base/$path#$token';
  }

  /// The link as Saba's screen shows it: host and path, then the start of
  /// the token (the full link is what Copy and Share hand over).
  static String shortFor(String token, {String origin = webOrigin}) {
    final url = urlFor(token, origin: origin);
    final cut = url.indexOf('#');
    final head = url.substring(0, cut).replaceFirst(RegExp(r'^[a-z]+://'), '');
    return '$head/${token.substring(0, 4)}…';
  }

  /// The address with no token yet (`cove.app/join/…`), shown before a
  /// link is made. Carries nothing secret.
  static String shortHead({String origin = webOrigin}) {
    final url = urlFor('', origin: origin);
    final head = url
        .substring(0, url.indexOf('#'))
        .replaceFirst(RegExp(r'^[a-z]+://'), '');
    return '$head/…';
  }

  /// The token in a link Cove was opened with, or null when the link is not
  /// an invite (`cove://join#<token>` or `<origin>/join#<token>`).
  static String? tokenFrom(Uri uri) {
    final isScheme = uri.scheme == scheme && uri.host == path;
    final isWeb =
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.pathSegments.isNotEmpty &&
        uri.pathSegments.first == path;
    if (!isScheme && !isWeb) return null;
    final token = uri.fragment.trim();
    return tokenShape.hasMatch(token) ? token : null;
  }
}

/// The QR on Invite your partner (V3.21j, PROPOSED 11). With a web origin
/// set for the build it is `<origin>/join#c=<code>`, a link any phone camera
/// opens; the code rides in the fragment, which a browser never sends to the
/// web server. With no origin it is the six digits, as in V3.20c.
abstract final class InviteQr {
  /// The fragment key for a 6-digit code (`#c=123456`).
  static const String codeKey = 'c';

  static final RegExp _code = RegExp(r'^[0-9]{6}$');

  /// What the QR holds for [code].
  static String payloadFor(String code, {String origin = InviteLink.webOrigin}) {
    if (origin.trim().isEmpty) return code;
    final url = InviteLink.urlFor('', origin: origin);
    return '$url$codeKey=$code';
  }

  /// `cove://join#c=<code>`: what the web page's Open in Cove opens.
  static String appLinkFor(String code) =>
      '${InviteLink.scheme}://${InviteLink.path}#$codeKey=$code';

  /// The code in `cove://join#c=<code>` or `<any origin>/join#c=<code>`, or
  /// null when the link is not that form.
  static String? codeFrom(Uri uri) {
    final isScheme =
        uri.scheme == InviteLink.scheme && uri.host == InviteLink.path;
    final isWeb =
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.pathSegments.isNotEmpty &&
        uri.pathSegments.first == InviteLink.path;
    if (!isScheme && !isWeb) return null;
    final f = uri.fragment.trim();
    if (!f.startsWith('$codeKey=')) return null;
    final code = f.substring(codeKey.length + 1);
    return _code.hasMatch(code) ? code : null;
  }
}

/// A link's state, as the joiner's screen tells it.
enum InviteLinkState { open, used, expired, cancelled, unknown }

/// Thrown when a link cannot be opened or redeemed. Carries the state only.
class InviteLinkException implements Exception {
  final InviteLinkState state;
  const InviteLinkException(this.state);

  @override
  String toString() => 'InviteLinkException: ${state.name}';
}

/// The server row in `public.invite_links` (only the inviter reads it).
/// Never holds the token, a key, or anything from the home.
class InviteLinkRecord {
  final String id;
  final String tokenHash;
  final String homeId;
  final String inviterId;
  final DateTime expiresAt;

  /// `open`, `used` or `cancelled` (expired is read from [expiresAt]).
  final String status;
  final DateTime createdAt;
  final String? usedBy;

  /// The 6-digit code made when the link was redeemed, so the inviter's
  /// screen can show the two words for the request on it.
  final String? redeemedCode;

  // In-memory relay only (the server joins these from `homes` and
  // `home_members`, as it does for codes).
  final String? homeName;
  final String? inviterName;

  const InviteLinkRecord({
    required this.id,
    required this.tokenHash,
    required this.homeId,
    required this.inviterId,
    required this.expiresAt,
    required this.status,
    required this.createdAt,
    this.usedBy,
    this.redeemedCode,
    this.homeName,
    this.inviterName,
  });

  InviteLinkState stateAt(DateTime nowUtc) {
    if (status == 'cancelled') return InviteLinkState.cancelled;
    if (status == 'used') return InviteLinkState.used;
    if (!nowUtc.isBefore(expiresAt)) return InviteLinkState.expired;
    return InviteLinkState.open;
  }

  factory InviteLinkRecord.fromRow(Map<String, dynamic> row) => InviteLinkRecord(
    id: row['id'] as String,
    tokenHash: row['token_hash'] as String,
    homeId: row['home_id'] as String,
    inviterId: row['inviter_id'] as String,
    expiresAt: DateTime.parse(row['expires_at'] as String).toUtc(),
    status: (row['status'] as String?) ?? 'open',
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    usedBy: row['used_by'] as String?,
    redeemedCode: row['redeemed_code'] as String?,
  );

  Map<String, dynamic> toRow() => <String, dynamic>{
    'id': id,
    'token_hash': tokenHash,
    'home_id': homeId,
    'inviter_id': inviterId,
    'expires_at': expiresAt.toUtc().toIso8601String(),
    'status': status,
    'created_at': createdAt.toUtc().toIso8601String(),
    'used_by': usedBy,
    'redeemed_code': redeemedCode,
  };

  InviteLinkRecord copyWith({
    String? status,
    String? usedBy,
    String? redeemedCode,
  }) => InviteLinkRecord(
    id: id,
    tokenHash: tokenHash,
    homeId: homeId,
    inviterId: inviterId,
    expiresAt: expiresAt,
    status: status ?? this.status,
    createdAt: createdAt,
    usedBy: usedBy ?? this.usedBy,
    redeemedCode: redeemedCode ?? this.redeemedCode,
    homeName: homeName,
    inviterName: inviterName,
  );
}

/// What `lookup_invite_link(token)` returns: the state, and the two names
/// (as a code lookup gives) only while the link is open.
class InviteLinkLookupResult {
  final InviteLinkState state;
  final String? homeName;
  final String? inviterName;

  const InviteLinkLookupResult({
    required this.state,
    this.homeName,
    this.inviterName,
  });

  factory InviteLinkLookupResult.fromRow(Map<String, dynamic> row) =>
      InviteLinkLookupResult(
        state: InviteLinkState.values.firstWhere(
          (s) => s.name == row['state'],
          orElse: () => InviteLinkState.unknown,
        ),
        homeName: row['home_name'] as String?,
        inviterName: row['inviter_name'] as String?,
      );
}
