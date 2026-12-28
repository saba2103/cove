// V3.21ab: Delete everything also cleans what the server keeps. The
// ServerCleanup service against a fake server, the order of every step on
// each path, the done page's one extra line, and nothing in a log.
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe, purgeAllLocalData;
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/v3/more/files/file_sync_service.dart'
    show StoredFilesRemoval;
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/server_cleanup.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _uid = 'user_saba';
const _home = 'home_1';
const _line = 'Some encrypted leftovers may remain on Cove’s server.';

/// A fake server behind [ServerCleanupClient].
class _Client implements ServerCleanupClient {
  @override
  String? userId = _uid;

  /// What each delete call throws, in turn (null: it answers).
  final List<Object?> answers = [];
  int deleteCalls = 0;
  bool hang = false;

  String? token = 'tok_1';
  final Set<String> devices = {'tok_1', 'tok_other'};
  Object? deviceError;

  final Map<String, Set<String>> bucket = {
    _uid: {'avatar_1.jpg', 'avatar_2.jpg'},
    'user_ancy': {'avatar_9.jpg'},
  };
  final List<List<String>> removed = [];
  Object? listError;

  @override
  String? photoUrl =
      'https://x.supabase.co/storage/v1/object/public/avatars/$_uid/avatar_2.jpg';
  int clears = 0;

  @override
  Future<void> callDeleteHome(String homeId) async {
    deleteCalls++;
    if (hang) return Completer<void>().future;
    final a = answers.isEmpty ? null : answers.removeAt(0);
    if (a != null) throw a;
  }

  /// V3.21ae: what the alone function answers (after [answers]).
  Object? aloneAnswer = {
    'home': true,
    'members': 1,
    'events': 2,
    'deliveries': 0,
    'alone': true,
  };
  int aloneCalls = 0;
  bool exists = false;
  Object? existsError;

  @override
  Future<Object?> callDeleteHomeIfAlone(String homeId) async {
    aloneCalls++;
    if (hang) return Completer<Object?>().future;
    final a = answers.isEmpty ? null : answers.removeAt(0);
    if (a != null) throw a;
    return aloneAnswer;
  }

  @override
  Future<bool> homeExists(String homeId) async {
    if (existsError != null) throw existsError!;
    return exists;
  }

  @override
  Future<String?> deviceToken() async => token;

  @override
  Future<void> deleteDevice(String token) async {
    if (deviceError != null) throw deviceError!;
    devices.remove(token);
  }

  @override
  Future<List<String>> listPhotos(String folder) async {
    if (listError != null) throw listError!;
    return (bucket[folder] ?? {}).toList();
  }

  @override
  Future<void> removePhotos(List<String> paths) async {
    removed.add(paths);
    for (final p in paths) {
      final i = p.indexOf('/');
      bucket[p.substring(0, i)]?.remove(p.substring(i + 1));
    }
  }

  @override
  Future<void> clearPhotoUrl() async {
    clears++;
    photoUrl = '';
  }
}

/// A [ServerCleanup] that records into the phone's step list.
class _FakeCleanup implements ServerCleanup {
  _FakeCleanup(this.ran);
  final List<String> ran;
  ServerRemoval result = ServerRemoval.done;
  int homeCalls = 0;
  int aloneCalls = 0;

  @override
  Future<ServerRemoval> removeHome(String homeId) async {
    homeCalls++;
    ran.add('removeHome:$homeId');
    return result;
  }

  @override
  Future<ServerRemoval> removeHomeIfAlone(String homeId) async {
    aloneCalls++;
    ran.add('removeHomeIfAlone:$homeId');
    return result;
  }

  @override
  Future<bool> removeOwnDevice() async {
    ran.add('device');
    return true;
  }

  @override
  Future<bool> removeOwnPhoto() async {
    ran.add('photo');
    return true;
  }
}

class _Killed implements Exception {}

/// One phone's steps, recorded in order.
class _Phone {
  _Phone(String prefix) : store = DeleteAskStore(prefix: prefix);
  final DeleteAskStore store;
  final List<String> ran = [];
  late final _FakeCleanup server = _FakeCleanup(ran);
  String homeId = _home;
  String? killAt;

  Future<void> _step(String name) async {
    if (killAt == name) {
      killAt = null;
      throw _Killed();
    }
    ran.add(name);
  }

  late final DeleteSteps steps = DeleteSteps(
    store: store,
    server: server,
    homeId: () => homeId,
    removeStoredFiles: () async {
      await _step('files');
      return StoredFilesRemoval.none;
    },
    cancelLink: () async {
      await _step('link');
      return InviteLinkBeforeWipe.none;
    },
    wipeThisPhone: () async {
      await _step('wipe');
      // The home id is gone once the phone is wiped.
      homeId = '';
    },
    deleteKeys: () => _step('keys'),
    signOut: () => _step('signOut'),
  );
}

/// The relay always accepts.
class _Transport implements DeleteAskTransport {
  final List<String> sent = [];
  @override
  Future<void> send(String eventType, Map<String, dynamic> payload) async =>
      sent.add(eventType);
  @override
  Future<bool> sendConfirmed(
    String eventType,
    Map<String, dynamic> payload,
  ) async {
    sent.add(eventType);
    return true;
  }
}

class _Partner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      const PartnerProfileState(displayName: 'Ancy', hasCustomName: true);
}

final _now = DateTime.utc(2026, 12, 28, 10);
final _ask = DeleteAsk(id: 'ask1', askerId: _uid, at: _now);

/// The alone path (V3.21ae): the server decides, then token and photo.
const _alone = [
  'files',
  'removeHomeIfAlone:home_1',
  'device',
  'photo',
  'wipe',
  'keys',
  'signOut',
];

const _asker = [
  'files',
  'link',
  'removeHome:home_1',
  'device',
  'photo',
  'wipe',
  'keys',
  'signOut',
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('ServerCleanup.removeHome', () {
    test('the function answers: done, one call', () async {
      final c = _Client();
      expect(
        await ClientServerCleanup(c).removeHome(_home),
        ServerRemoval.done,
      );
      expect(c.deleteCalls, 1);
    });

    test('the function is missing (PGRST202 or 42883): notInstalled', () async {
      for (final code in ['PGRST202', '42883']) {
        final c = _Client()
          ..answers.add(PostgrestException(message: 'not found', code: code));
        expect(
          await ClientServerCleanup(c).removeHome(_home),
          ServerRemoval.notInstalled,
        );
        expect(c.deleteCalls, 1);
      }
    });

    test('any other server error: failed, no retry', () async {
      final c = _Client()
        ..answers.add(PostgrestException(message: 'boom', code: '500'));
      expect(
        await ClientServerCleanup(c).removeHome(_home),
        ServerRemoval.failed,
      );
      expect(c.deleteCalls, 1);
    });

    test('a network error once: one retry, then done', () async {
      final c = _Client()..answers.add(const SocketException('down'));
      expect(
        await ClientServerCleanup(c).removeHome(_home),
        ServerRemoval.done,
      );
      expect(c.deleteCalls, 2);
    });

    test('offline (a network error twice): skipped, two calls only', () async {
      final c = _Client()
        ..answers.addAll([
          const SocketException('down'),
          const SocketException('down'),
        ]);
      expect(
        await ClientServerCleanup(c).removeHome(_home),
        ServerRemoval.skipped,
      );
      expect(c.deleteCalls, 2);
    });

    test('no client, no home id, or signed out: skipped, no call', () async {
      expect(
        await ClientServerCleanup(null).removeHome(_home),
        ServerRemoval.skipped,
      );
      final c = _Client();
      expect(
        await ClientServerCleanup(c).removeHome(''),
        ServerRemoval.skipped,
      );
      c.userId = null;
      expect(
        await ClientServerCleanup(c).removeHome(_home),
        ServerRemoval.skipped,
      );
      expect(c.deleteCalls, 0);
    });

    test('8 seconds at most: a call that never answers is failed', () {
      fakeAsync((async) {
        final c = _Client()..hang = true;
        ServerRemoval? got;
        ClientServerCleanup(c).removeHome(_home).then((r) => got = r);
        async.elapse(const Duration(milliseconds: 7999));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 2));
        expect(got, ServerRemoval.failed);
      });
    });

    test('a second call after the rows are gone counts as done', () async {
      final c = _Client();
      final s = ClientServerCleanup(c);
      expect(await s.removeHome(_home), ServerRemoval.done);
      expect(await s.removeHome(_home), ServerRemoval.done);
    });
  });

  group('ServerCleanup.removeOwnDevice and removeOwnPhoto', () {
    test('the token: only this phone\'s row goes', () async {
      final c = _Client();
      expect(await ClientServerCleanup(c).removeOwnDevice(), isTrue);
      expect(c.devices, {'tok_other'});
    });

    test(
      'the token: no client, or an error, is false and never throws',
      () async {
        expect(await ClientServerCleanup(null).removeOwnDevice(), isFalse);
        final c = _Client()..deviceError = const SocketException('down');
        expect(await ClientServerCleanup(c).removeOwnDevice(), isFalse);
      },
    );

    test('the photo: every object under <userId>/ goes, the setting is '
        'cleared; another person\'s folder is untouched', () async {
      final c = _Client();
      expect(await ClientServerCleanup(c).removeOwnPhoto(), isTrue);
      expect(c.removed.single.toSet(), {
        '$_uid/avatar_1.jpg',
        '$_uid/avatar_2.jpg',
      });
      expect(c.bucket[_uid], isEmpty);
      expect(c.bucket['user_ancy'], {'avatar_9.jpg'});
      expect(c.clears, 1);
    });

    test(
      'the photo: an empty listing removes nothing and still works',
      () async {
        final c = _Client()..bucket[_uid] = {};
        expect(await ClientServerCleanup(c).removeOwnPhoto(), isTrue);
        expect(c.removed, isEmpty);
      },
    );

    test('the photo: a Google photo address is not cleared', () async {
      final c = _Client()
        ..photoUrl = 'https://lh3.googleusercontent.com/a/photo';
      expect(await ClientServerCleanup(c).removeOwnPhoto(), isTrue);
      expect(c.clears, 0);
    });

    test('the photo: no client, signed out or an error is false', () async {
      expect(await ClientServerCleanup(null).removeOwnPhoto(), isFalse);
      expect(
        await ClientServerCleanup(_Client()..userId = null).removeOwnPhoto(),
        isFalse,
      );
      final c = _Client()..listError = const SocketException('down');
      expect(await ClientServerCleanup(c).removeOwnPhoto(), isFalse);
    });
  });

  group('the order on each path', () {
    test('the asker: files, link, removeHome (home id read before the '
        'wipe), token, photo, then the wipe', () async {
      await withClock(Clock.fixed(_now), () async {
        final p = _Phone('a1');
        await p.store.markRelayed();
        final r = await DeleteAskFlow.finishAsker(_ask, p.steps, _Transport());
        expect(p.ran, _asker);
        expect(r!.$3, ServerRemoval.done);
        // V3.21ae: the asker never asks the server whether it is alone.
        expect(p.server.aloneCalls, 0);
      });
    });

    test('the answerer: its token and photo, never removeHome', () async {
      final p = _Phone('b1');
      final t = _Transport();
      expect(await DeleteAskFlow.answerYes(_ask, p.steps, t), isTrue);
      expect(p.ran, ['files', 'device', 'photo', 'wipe', 'keys', 'signOut']);
      expect(p.server.homeCalls, 0);
      expect(p.server.aloneCalls, 0);
      expect(t.sent, [DeleteAskEvents.answered]);
    });

    test('the answerer resumed after a kill: still never removeHome', () async {
      final p = _Phone('b2')..killAt = 'wipe';
      await expectLater(
        DeleteAskFlow.answerYes(_ask, p.steps, _Transport()),
        throwsA(isA<_Killed>()),
      );
      expect(
        await DeleteAskFlow.answerYes(_ask, p.steps, _Transport()),
        isTrue,
      );
      expect(p.server.homeCalls, 0);
      expect(p.server.aloneCalls, 0);
      expect(p.ran.last, 'signOut');
    });

    test('alone: files, removeHomeIfAlone (V3.21ae), token, photo, then '
        'the wipe; never removeHome', () async {
      final p = _Phone('c1');
      final (_, r) = await p.steps.wipeEverywhere();
      expect(p.ran, _alone);
      expect(r, ServerRemoval.done);
      expect(p.server.homeCalls, 0);
    });

    test('Delete only on this phone and the v2 dialog (wipeAndSignOut): '
        'nothing server-side, no removeHome, no token, no photo', () async {
      final p = _Phone('d1');
      await p.steps.wipeAndSignOut();
      expect(p.ran, ['files', 'wipe', 'keys', 'signOut']);
      // Both still call only wipeAndSignOut.
      final pages = File(
        'lib/v3/more/profile/v3_delete_ask_pages.dart',
      ).readAsStringSync();
      final onlyHere = pages.substring(
        pages.indexOf('abstract final class V3DeleteOnlyHere'),
        pages.indexOf('class V3DeleteResultPopup'),
      );
      expect(onlyHere, contains('steps.wipeAndSignOut()'));
      expect(onlyHere, isNot(contains('cleanServer')));
      expect(onlyHere, isNot(contains('removeOwnServerTraces')));
      expect(onlyHere, isNot(contains('wipeEverywhere')));
      final dialog = File(
        'lib/features/profile/delete_data_dialog.dart',
      ).readAsStringSync();
      expect(dialog, contains('purgeAllLocalData(ref)'));
      expect(purgeAllLocalData, isNotNull);
    });

    for (final r in [
      ServerRemoval.notInstalled,
      ServerRemoval.skipped,
      ServerRemoval.failed,
    ]) {
      test('the asker, removeHome ${r.name}: the wipe still runs', () async {
        final p = _Phone('e_${r.name}');
        p.server.result = r;
        await p.store.markRelayed();
        final res = await DeleteAskFlow.finishAsker(
          _ask,
          p.steps,
          _Transport(),
        );
        expect(p.ran, _asker);
        expect(res!.$3, r);
        expect(p.server.aloneCalls, 0);
      });
    }

    test('a step that throws in ServerCleanup never blocks the wipe', () async {
      final p = _Phone('f1');
      final steps = DeleteSteps(
        store: p.store,
        server: _Throwing(),
        homeId: () => _home,
        removeStoredFiles: () async => StoredFilesRemoval.none,
        cancelLink: () async => InviteLinkBeforeWipe.none,
        wipeThisPhone: () async => p.ran.add('wipe'),
        deleteKeys: () async => p.ran.add('keys'),
        signOut: () async => p.ran.add('signOut'),
      );
      final (_, r) = await steps.wipeEverywhere();
      expect(r, ServerRemoval.failed);
      expect(p.ran, ['wipe', 'keys', 'signOut']);
    });

    test(
      'a kill after removeHome and before the wipe: the next open runs '
      'the rest; the second removeHome is the zero result, counted done',
      () async {
        final p = _Phone('g1')..killAt = 'wipe';
        await p.store.markRelayed();
        await expectLater(
          DeleteAskFlow.finishAsker(_ask, p.steps, _Transport()),
          throwsA(isA<_Killed>()),
        );
        expect(p.ran, _asker.sublist(0, 5));
        p.ran.clear();
        final r = await DeleteAskFlow.finishAsker(_ask, p.steps, _Transport());
        expect(p.ran, _asker);
        expect(r!.$3, ServerRemoval.done);
        expect(p.server.homeCalls, 2);
      },
    );

    test('with the real service and no Supabase client: skipped, the wipe '
        'runs', () async {
      final p = _Phone('h1');
      final steps = DeleteSteps(
        store: p.store,
        server: ClientServerCleanup(null),
        homeId: () => _home,
        removeStoredFiles: () async => StoredFilesRemoval.none,
        cancelLink: () async => InviteLinkBeforeWipe.none,
        wipeThisPhone: () async => p.ran.add('wipe'),
        deleteKeys: () async => p.ran.add('keys'),
        signOut: () async => p.ran.add('signOut'),
      );
      final (_, r) = await steps.wipeEverywhere();
      expect(r, ServerRemoval.skipped);
      expect(p.ran, ['wipe', 'keys', 'signOut']);
    });

    test('with the real service offline: skipped, the wipe runs', () async {
      final c = _Client()
        ..answers.addAll([
          const SocketException('down'),
          const SocketException('down'),
        ])
        ..deviceError = const SocketException('down')
        ..listError = const SocketException('down');
      final p = _Phone('h2');
      final steps = DeleteSteps(
        store: p.store,
        server: ClientServerCleanup(c),
        homeId: () => _home,
        removeStoredFiles: () async => StoredFilesRemoval.none,
        cancelLink: () async => InviteLinkBeforeWipe.none,
        wipeThisPhone: () async => p.ran.add('wipe'),
        deleteKeys: () async => p.ran.add('keys'),
        signOut: () async => p.ran.add('signOut'),
      );
      await p.store.markRelayed();
      final r = await DeleteAskFlow.finishAsker(_ask, steps, _Transport());
      expect(r!.$3, ServerRemoval.skipped);
      expect(p.ran, ['wipe', 'keys', 'signOut']);
    });
  });

  group('V3.21ae: the alone path asks the server whether you are alone', () {
    Map<String, Object> zero() => {
      'home': false,
      'members': 0,
      'events': 0,
      'deliveries': 0,
      'alone': false,
    };

    test(
      '"alone": true: done, one call, never the asker\'s function',
      () async {
        final c = _Client();
        expect(
          await ClientServerCleanup(c).removeHomeIfAlone(_home),
          ServerRemoval.done,
        );
        expect(c.aloneCalls, 1);
        expect(c.deleteCalls, 0);
      },
    );

    test('"alone": false and the home is still there: notAlone', () async {
      final c = _Client()
        ..aloneAnswer = zero()
        ..exists = true;
      expect(
        await ClientServerCleanup(c).removeHomeIfAlone(_home),
        ServerRemoval.notAlone,
      );
    });

    test(
      '"alone": false and the home already gone (a second call): done',
      () async {
        final c = _Client()..aloneAnswer = zero();
        expect(
          await ClientServerCleanup(c).removeHomeIfAlone(_home),
          ServerRemoval.done,
        );
      },
    );

    test(
      '"alone": false and the home check fails: notAlone (the safe side)',
      () async {
        final c = _Client()
          ..aloneAnswer = zero()
          ..existsError = const SocketException('down');
        expect(
          await ClientServerCleanup(c).removeHomeIfAlone(_home),
          ServerRemoval.notAlone,
        );
      },
    );

    test('no "alone" key (an older function), or no map: failed', () async {
      for (final a in <Object?>[
        {'home': true, 'members': 1, 'events': 0, 'deliveries': 0},
        null,
        'yes',
      ]) {
        final c = _Client()..aloneAnswer = a;
        expect(
          await ClientServerCleanup(c).removeHomeIfAlone(_home),
          ServerRemoval.failed,
          reason: '$a',
        );
      }
    });

    test('not installed, other errors, retry, offline, nothing to call: as '
        'removeHome', () async {
      for (final code in ['PGRST202', '42883']) {
        final c = _Client()
          ..answers.add(PostgrestException(message: 'not found', code: code));
        expect(
          await ClientServerCleanup(c).removeHomeIfAlone(_home),
          ServerRemoval.notInstalled,
        );
      }
      final boom = _Client()
        ..answers.add(PostgrestException(message: 'boom', code: '500'));
      expect(
        await ClientServerCleanup(boom).removeHomeIfAlone(_home),
        ServerRemoval.failed,
      );
      expect(boom.aloneCalls, 1);
      final once = _Client()..answers.add(const SocketException('down'));
      expect(
        await ClientServerCleanup(once).removeHomeIfAlone(_home),
        ServerRemoval.done,
      );
      expect(once.aloneCalls, 2);
      final twice = _Client()
        ..answers.addAll([
          const SocketException('down'),
          const SocketException('down'),
        ]);
      expect(
        await ClientServerCleanup(twice).removeHomeIfAlone(_home),
        ServerRemoval.skipped,
      );
      expect(twice.aloneCalls, 2);
      expect(
        await ClientServerCleanup(null).removeHomeIfAlone(_home),
        ServerRemoval.skipped,
      );
      final c = _Client();
      expect(
        await ClientServerCleanup(c).removeHomeIfAlone(''),
        ServerRemoval.skipped,
      );
      c.userId = null;
      expect(
        await ClientServerCleanup(c).removeHomeIfAlone(_home),
        ServerRemoval.skipped,
      );
      expect(c.aloneCalls, 0);
    });

    test('8 seconds at most: a call that never answers is failed', () {
      fakeAsync((async) {
        final c = _Client()..hang = true;
        ServerRemoval? got;
        ClientServerCleanup(c).removeHomeIfAlone(_home).then((r) => got = r);
        async.elapse(const Duration(milliseconds: 7999));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 2));
        expect(got, ServerRemoval.failed);
      });
    });

    test('the leftovers line: only for notInstalled, skipped and failed', () {
      expect(
        {for (final r in ServerRemoval.values) r: r.leftovers},
        {
          ServerRemoval.done: false,
          ServerRemoval.notAlone: false,
          ServerRemoval.notInstalled: true,
          ServerRemoval.skipped: true,
          ServerRemoval.failed: true,
        },
      );
    });

    test('notAlone: as Delete only on this phone (no token, no photo), the '
        'wipe goes on, no leftovers line', () async {
      final p = _Phone('ae_not_alone');
      p.server.result = ServerRemoval.notAlone;
      final (_, r) = await p.steps.wipeEverywhere();
      expect(p.ran, [
        'files',
        'removeHomeIfAlone:home_1',
        'wipe',
        'keys',
        'signOut',
      ]);
      expect(r, ServerRemoval.notAlone);
      expect(r.leftovers, isFalse);
      expect(p.server.homeCalls, 0);
    });

    for (final r in [
      ServerRemoval.notInstalled,
      ServerRemoval.skipped,
      ServerRemoval.failed,
    ]) {
      test('alone, ${r.name}: token, photo and the wipe as in V3.21ab; the '
          'line stays', () async {
        final p = _Phone('ae_${r.name}');
        p.server.result = r;
        final (_, got) = await p.steps.wipeEverywhere();
        expect(p.ran, _alone);
        expect(got, r);
        expect(got.leftovers, isTrue);
      });
    }

    DeleteSteps real(_Phone p, _Client c) => DeleteSteps(
      store: p.store,
      server: ClientServerCleanup(c),
      homeId: () => _home,
      removeStoredFiles: () async => StoredFilesRemoval.none,
      cancelLink: () async => InviteLinkBeforeWipe.none,
      wipeThisPhone: () => p._step('wipe'),
      deleteKeys: () => p._step('keys'),
      signOut: () => p._step('signOut'),
    );

    test('alone, a result with no "alone" key (an older function): failed, '
        'the wipe goes on, the token and photo go, the line stays', () async {
      final c = _Client()
        ..aloneAnswer = {
          'home': true,
          'members': 1,
          'events': 0,
          'deliveries': 0,
        };
      final p = _Phone('ae_old');
      final (_, r) = await real(p, c).wipeEverywhere();
      expect(r, ServerRemoval.failed);
      expect(r.leftovers, isTrue);
      expect(p.ran, ['wipe', 'keys', 'signOut']);
      expect(c.devices, {'tok_other'});
      expect(c.bucket[_uid], isEmpty);
    });

    test('alone with two members (the partner not loaded): every server '
        'row stays, the token and photo stay, the phone is wiped', () async {
      final c = _Client()
        ..aloneAnswer = zero()
        ..exists = true;
      final p = _Phone('ae_two');
      final (_, r) = await real(p, c).wipeEverywhere();
      expect(r, ServerRemoval.notAlone);
      expect(p.ran, ['wipe', 'keys', 'signOut']);
      expect(c.deleteCalls, 0);
      expect(c.devices, {'tok_1', 'tok_other'});
      expect(c.bucket[_uid], hasLength(2));
      expect(c.clears, 0);
    });

    test('a kill after the call and before the wipe: the next try runs the '
        'rest; the second call finds the home gone and counts done', () async {
      final c = _Client();
      final p = _Phone('ae_kill')..killAt = 'wipe';
      await expectLater(real(p, c).wipeEverywhere(), throwsA(isA<_Killed>()));
      expect(c.aloneCalls, 1);
      // The server removed the home: the next call is the zero result.
      c.aloneAnswer = zero();
      final (_, r) = await real(p, c).wipeEverywhere();
      expect(r, ServerRemoval.done);
      expect(c.aloneCalls, 2);
      expect(p.ran, ['wipe', 'keys', 'signOut']);
    });

    test('a kill on the two-member path: the next try is still notAlone and '
        'still touches nothing', () async {
      final c = _Client()
        ..aloneAnswer = zero()
        ..exists = true;
      final p = _Phone('ae_kill_two')..killAt = 'wipe';
      await expectLater(real(p, c).wipeEverywhere(), throwsA(isA<_Killed>()));
      final (_, r) = await real(p, c).wipeEverywhere();
      expect(r, ServerRemoval.notAlone);
      expect(c.deleteCalls, 0);
      expect(c.devices, {'tok_1', 'tok_other'});
    });

    test('the source: wipeEverywhere calls removeHomeIfAlone and not '
        'removeHome or cleanServer; the asker keeps removeHome', () {
      final src = File(
        'lib/v3/more/profile/delete_ask_flow.dart',
      ).readAsStringSync();
      final alone = src.substring(
        src.indexOf('wipeEverywhere() async'),
        src.indexOf('Future<StoredFilesRemoval> wipeAndSignOut('),
      );
      expect(alone, contains('server.removeHomeIfAlone(homeId())'));
      expect(alone, isNot(contains('removeHome(')));
      expect(alone, isNot(contains('cleanServer')));
      final clean = src.substring(
        src.indexOf('Future<ServerRemoval> cleanServer()'),
        src.indexOf('wipeEverywhere() async'),
      );
      expect(clean, contains('server.removeHome(homeId())'));
      expect(src.split('removeHomeIfAlone').length - 1, 1);
    });
  });

  group('the pages', () {
    Future<_Phone> host(WidgetTester tester, ServerRemoval r) async {
      final p = _Phone('host_${r.name}');
      p.server.result = r;
      await tester.runAsync(() async {
        await p.store.saveMine(_ask);
        await p.store.setAnswer(DeleteAskAnswer.yes);
        await p.store.markRelayed();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deleteAskStoreProvider.overrideWithValue(p.store),
            deleteStepsProvider.overrideWithValue(p.steps),
            deleteAskTransportProvider.overrideWithValue(_Transport()),
            deleteAskViewerIdProvider.overrideWithValue(_uid),
            deleteAskPartnerIdProvider.overrideWithValue('user_ancy'),
            deleteAskPullProvider.overrideWithValue(() async {}),
            partnerProfileProvider.overrideWith(_Partner.new),
          ],
          child: const MaterialApp(home: V3DeleteAskHost(child: Text('Home'))),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      return p;
    }

    testWidgets('done: the done page has no extra line', (tester) async {
      final p = await host(tester, ServerRemoval.done);
      expect(p.ran, _asker);
      expect(find.byKey(V3DeleteAskDonePage.pageKey), findsOneWidget);
      expect(find.text(_line), findsNothing);
    });

    for (final r in [
      ServerRemoval.notInstalled,
      ServerRemoval.skipped,
      ServerRemoval.failed,
    ]) {
      testWidgets('${r.name}: wiped, and the done page adds the one line', (
        tester,
      ) async {
        final p = await host(tester, r);
        expect(p.ran, _asker);
        expect(find.byKey(V3DeleteAskDonePage.pageKey), findsOneWidget);
        expect(find.text(_line), findsOneWidget);
      });
    }

    testWidgets('alone, the sheet: the link, then files, removeHome, token, '
        'photo, the wipe; no extra pop-up', (tester) async {
      final p = _Phone('sheet');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deleteStepsProvider.overrideWithValue(p.steps),
            deleteAskPartnerIdProvider.overrideWithValue(''),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: V3DeleteEverythingSheet(
                hasOpenLink: (_) async => false,
                cancelLink: (_) async {
                  p.ran.add('link');
                  return InviteLinkBeforeWipe.none;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3DeleteEverythingSheet.fieldKey),
        V3DeleteEverythingSheet.word,
      );
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      // The sheet cancels the link first, as since V3.11j.
      expect(p.ran, ['link', ..._alone]);
      expect(p.server.homeCalls, 0);
      expect(find.text(_line), findsNothing);
    });

    testWidgets('V3.21ae, alone sheet, the server counts two members: no '
        'token or photo, the wipe, no extra pop-up or line', (tester) async {
      final p = _Phone('sheet_two');
      p.server.result = ServerRemoval.notAlone;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deleteStepsProvider.overrideWithValue(p.steps),
            deleteAskPartnerIdProvider.overrideWithValue(''),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: V3DeleteEverythingSheet(
                hasOpenLink: (_) async => false,
                cancelLink: (_) async {
                  p.ran.add('link');
                  return InviteLinkBeforeWipe.none;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3DeleteEverythingSheet.fieldKey),
        V3DeleteEverythingSheet.word,
      );
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(p.ran, [
        'link',
        'files',
        'removeHomeIfAlone:home_1',
        'wipe',
        'keys',
        'signOut',
      ]);
      expect(p.server.homeCalls, 0);
      expect(find.text(_line), findsNothing);
    });

    testWidgets('Delete only on this phone: no ServerCleanup call at all', (
      tester,
    ) async {
      final p = _Phone('only');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    V3DeleteOnlyHere.run(context, p.steps, partner: 'Ancy'),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(p.ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
      expect(p.server.homeCalls, 0);
      expect(p.server.aloneCalls, 0);
      expect(p.ran.where((s) => s == 'device' || s == 'photo'), isEmpty);
    });
  });

  test('nothing leaks: no log, analytics, crash-report or activity line in '
      'lib/ names the cleanup or its result', () {
    final report = RegExp(
      r'\b(debugPrint|print|log|developer\.log|logger\.\w+|recordError|'
      r'logEvent|setCustomKey|addBreadcrumb|captureException|captureMessage)\s*\(',
    );
    final field = RegExp(
      r'ServerRemoval|ServerCleanup|removeHome|removeOwnDevice|'
      r'removeOwnPhoto|cleanServer|serverLeftovers|delete_home_server_data|'
      r'notAlone|leftovers|homeExists',
    );
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!report.hasMatch(lines[i])) continue;
        final text = lines[i] + (i + 1 < lines.length ? lines[i + 1] : '');
        if (field.hasMatch(text)) hits.add('${f.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
    // The service itself logs, reports and records nothing.
    final src = File(
      'lib/v3/more/profile/server_cleanup.dart',
    ).readAsStringSync();
    expect(report.hasMatch(src), isFalse);
    expect(src.contains('activity'), isFalse);
    expect(src.contains('dispatchLocalEvent'), isFalse);
    // The result reaches only the done page's one line.
    final uses = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.readAsStringSync().contains('ServerRemoval')) uses.add(f.path);
    }
    expect(uses.toSet(), {
      'lib/v3/more/profile/server_cleanup.dart',
      'lib/v3/more/profile/delete_ask_flow.dart',
      'lib/v3/more/profile/v3_delete_ask_pages.dart',
    });
  });
}

class _Throwing implements ServerCleanup {
  @override
  Future<ServerRemoval> removeHome(String homeId) => throw StateError('x');
  @override
  Future<ServerRemoval> removeHomeIfAlone(String homeId) =>
      throw StateError('x');
  @override
  Future<bool> removeOwnDevice() => throw StateError('x');
  @override
  Future<bool> removeOwnPhoto() => throw StateError('x');
}
