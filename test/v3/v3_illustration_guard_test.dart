// V3.9a guard: an illustration name in lib/ always has a file, and a file in
// assets/v3/illustrations/ is always either used or a written-down decision.
import 'dart:io';

import 'package:cove/v3/widgets/v3_illustration.dart';
import 'package:cove/v3/widgets/v3_illustration_names.dart';
import 'package:flutter_test/flutter_test.dart';

const String _namesFile = 'lib/v3/widgets/v3_illustration_names.dart';

/// Files no release screen uses yet, each with the reason. Remove a line when
/// a screen starts using the file; the test fails if a listed file is used.
const Map<String, String> kUnusedIllustrationsAllowList = <String, String>{
  'home': 'V3.9b places it on Home day one',
  'money': 'V3.9b places it on Money day one',
  'income': 'V3.9b places it on Income day one',
  'spends': 'V3.9b places it on Spends day one',
  'bills': 'V3.9b places it on Bills day one',
  'loans': 'V3.9b places it on Loans day one',
  'savings': 'V3.9b places it on Savings day one',
  'time': 'V3.9b places it on Time day one',
  'routines': 'V3.9b places it on Routines day one',
  'habits': 'V3.9b places it on Habits day one',
  'todo': 'V3.9b places it on To-do day one',
  'mood': 'V3.9b places it on Mood day one',
  'documents': 'V3.9b places it on Documents day one',
  'accounts': 'V3.9b places it on Accounts and cards day one',
  'welcome': 'V3.9b places it on Joining, Welcome',
  'join': "V3.9b places it on Joining, On Ancy's phone",
  'joined': 'V3.9b places it on Joining, Ancy is in',
  'loan-free': 'V3.9c places it on the Loan-free celebration',
  'loan-closed': 'V3.9c places it on the Loan closed page',
  'fund-full': 'V3.9c places it on the Fund full celebration',
  'budget-held': 'V3.9c places it on the Budget held celebration',
  'bills-paid': 'V3.9c places it on the All bills paid celebration',
  'habit-sticks': 'V3.9c places it on Habit sticks',
};

Map<String, String> _v3ArtConstants() {
  final src = File(_namesFile).readAsStringSync();
  return <String, String>{
    for (final m in RegExp(r'''static const String (\w+) = '([^']+)';''').allMatches(src))
      m.group(1)!: m.group(2)!,
  };
}

Iterable<File> _dartFiles(String root) => Directory(root)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

String _norm(File f) => f.path.replaceAll(r'\', '/');

/// A string literal: '...' or "...", no interpolation.
const String _lit = r'''(?:'([^'$\\]+)'|"([^"$\\]+)")''';

class _Use {
  final String name;
  final String where;
  _Use(this.name, this.where);
}

/// Every illustration name lib/ feeds to V3Illustration, wherever it is written:
/// a literal first argument, a `V3Art.x` reference, a literal named argument
/// called picture / illustration / art, and every string in a const list or map
/// in a file that calls V3Illustration with something other than a literal.
List<_Use> _namesUsedIn(Iterable<File> files, Map<String, String> consts) {
  final uses = <_Use>[];
  final literalCall = RegExp('V3Illustration\\(\\s*$_lit');
  final artRef = RegExp(r'\bV3Art\.(\w+)\b');
  final namedArg = RegExp('\\b(?:picture|illustration|art)\\w*:\\s*$_lit', caseSensitive: false);
  final variableCall = RegExp(r'''V3Illustration\(\s*(?!['"]|V3Art\.|\))''');
  final constCollection = RegExp(r'\bconst\b[^;\[{(]*[\[{]([^\]}]*)[\]}]');
  final anyLit = RegExp(_lit);

  for (final file in files) {
    final path = _norm(file);
    // The names file is checked on its own; the widget file is the widget.
    if (path == _namesFile || path == 'lib/v3/widgets/v3_illustration.dart') continue;
    // Comments never feed the widget; blank them so line numbers stay true.
    final src = file
        .readAsStringSync()
        .replaceAllMapped(RegExp(r'^\s*//.*$', multiLine: true), (_) => '');
    String at(int offset) =>
        '$path:${'\n'.allMatches(src.substring(0, offset)).length + 1}';

    for (final m in literalCall.allMatches(src)) {
      uses.add(_Use(m.group(1) ?? m.group(2)!, at(m.start)));
    }
    for (final m in artRef.allMatches(src)) {
      final id = m.group(1)!;
      if (const {'all', 'medium', 'large'}.contains(id)) continue;
      // An unknown V3Art member fails to compile; record it anyway.
      uses.add(_Use(consts[id] ?? 'V3Art.$id', at(m.start)));
    }
    for (final m in namedArg.allMatches(src)) {
      uses.add(_Use(m.group(1) ?? m.group(2)!, at(m.start)));
    }
    if (variableCall.hasMatch(src)) {
      for (final c in constCollection.allMatches(src)) {
        for (final l in anyLit.allMatches(c.group(1)!)) {
          uses.add(_Use(l.group(1) ?? l.group(2)!, at(c.start)));
        }
      }
    }
  }
  return uses;
}

void main() {
  final onDisk = Directory('assets/v3/illustrations')
      .listSync()
      .whereType<File>()
      .map(_norm)
      .toSet();
  final consts = _v3ArtConstants();

  test('every illustration name in lib/ has a file', () {
    expect(consts.values.toSet(), V3Art.all.toSet());
    final uses = <_Use>[
      for (final v in consts.values) _Use(v, _namesFile),
      ..._namesUsedIn(_dartFiles('lib'), consts),
    ];
    final missing = <String>[
      for (final u in uses)
        if (V3Illustration.resolveAssetPath(u.name, onDisk) == null)
          '"${u.name}" at ${u.where}',
    ];
    expect(missing, isEmpty,
        reason: 'These names have no file in assets/v3/illustrations/ and would '
            'throw in a release build:\n${missing.join('\n')}');
  });

  test('the scan finds names however they are written', () {
    final dir = Directory.systemTemp.createTempSync('v3_art_scan');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/a.dart').writeAsStringSync('''
      final a = V3Illustration('lit-one');
      final b = V3Illustration(V3Art.loanFree);
      final c = Body(picture: "named-one");
      const _pics = <String>['list-one', 'list-two'];
      const _map = {'k': 'map-one'};
      final d = V3Illustration(_pics[0]);
    ''');
    final names = _namesUsedIn(<File>[File('${dir.path}/a.dart')], consts)
        .map((u) => u.name)
        .toSet();
    expect(names, containsAll(<String>[
      'lit-one', 'loan-free', 'named-one', 'list-one', 'list-two', 'k', 'map-one',
    ]));
  });

  test('every file in assets/v3/illustrations/ is used or allow-listed with a reason', () {
    final used = _namesUsedIn(
      _dartFiles('lib').where((f) => !_norm(f).startsWith('lib/v3/gallery/')),
      consts,
    ).map((u) => u.name).toSet();

    final unexplained = <String>[];
    final staleAllowList = <String>[];
    for (final path in onDisk) {
      final file = path.split('/').last;
      final name = file.substring(0, file.lastIndexOf('.'));
      final listed = kUnusedIllustrationsAllowList.containsKey(name);
      if (!used.contains(name) && !listed) unexplained.add(file);
      if (used.contains(name) && listed) staleAllowList.add(name);
    }
    expect(unexplained, isEmpty,
        reason: 'Unused artwork: use it, delete it, or add it to '
            'kUnusedIllustrationsAllowList with a reason.');
    expect(staleAllowList, isEmpty,
        reason: 'Now used in lib/: remove from kUnusedIllustrationsAllowList.');
    for (final reason in kUnusedIllustrationsAllowList.values) {
      expect(reason.trim(), isNotEmpty);
    }
    for (final name in kUnusedIllustrationsAllowList.keys) {
      expect(V3Illustration.resolveAssetPath(name, onDisk), isNotNull,
          reason: 'Allow-listed "$name" has no file.');
    }
  });
}
