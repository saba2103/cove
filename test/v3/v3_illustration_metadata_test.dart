// V3.10i (finding 16): the content-credential block (`<metadata><c2pa:manifest>`
// and its `xmlns:c2pa` namespace) was stripped from the 23 illustration files.
// The drawing must be unchanged pixel for pixel, and no parse may log.
//
// [kIllustrationPixelHashes] holds the sha256 of the raw RGBA pixels of every
// file rendered with flutter_svg at 140 and 200 wide, recorded from the files
// as they were BEFORE the strip (commit 67463436). Any pixel difference fails.
// To re-record after redrawn artwork: COVE_RECORD_SVG_HASHES=1 flutter test <this file>.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:pointycastle/digests/sha256.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_graphics_compiler/vector_graphics_compiler.dart' as vgc;

const List<int> _widths = <int>[140, 200];

const Map<String, String> kIllustrationPixelHashes = <String, String>{
  'accounts.svg@140': '140x140:16f29d6864dee98a5d51305196dc8be23f85d97301c2b1e8b45b9e53001d4942',
  'accounts.svg@200': '200x200:45836d79ef0996c36cad7196b9e854216d70c31bf33de149c890cb3e52fb5155',
  'bills-paid.svg@140': '140x140:eb2611df65ad140b2da504f316c958bc6895825738a83774fd9ce208a981e47c',
  'bills-paid.svg@200': '200x200:8fdbec368e3e67cdc39a4a7bf7b0c7496d6ecc2af80406878c6a56796a733fd2',
  'bills.svg@140': '140x140:bf9a70cb8b7d9416aaeed60077873ae8422b4936f12784ec0af0e953950c347b',
  'bills.svg@200': '200x200:b7259bd84cb7f969b4580d32e5cce7a7ce213327b12300ab39a28ce8cb9befd1',
  'budget-held.svg@140': '140x140:1743e4d9add051e5411e101d65dc9aee92961974160cdda625f8b25d5e50e5e7',
  'budget-held.svg@200': '200x200:72271f92099fee87da9d180c5a37cd9a29944328f399305dc94944ef0f3aa34c',
  // V3.13f: mood and documents redrawn (changes 40, 65).
  'documents.svg@140': '140x140:aaefc2e614ac16220c19d68076e07a494dfe39b7784fce759b47f563df0ed4c6',
  'documents.svg@200': '200x200:f6b99d24d3fd4d523b0c3fbc806962ba4bf5f4e289beaa0fca9af527a0087d5a',
  'fund-full.svg@140': '140x140:57a17d6c33453363f51259e8f9b6b4e6f2291dc3e1c57d6d94b8ab68a3f1cbeb',
  'fund-full.svg@200': '200x200:02977674a86a07a8f487c0770ba5ecb24c1ee778ec2fed6f64401b0ae757d43b',
  'habit-sticks.svg@140': '140x140:d012e017b27d5f0a63bf91a2a8d2aec446415e558140c0272f24066b2b9592cb',
  'habit-sticks.svg@200': '200x200:c55d8ae6d34a615a1845f5064916a65f2a73a1e73a551f698f468897442074ad',
  'habits.svg@140': '140x140:8722eb6e20c056fdcd22f8d18d52e298f4e7df12af92e46235b9b38b52b07f38',
  'habits.svg@200': '200x200:5f28a47ef3b9346e4ed22bba63c9507c84ade83572d12ba8808615f2c30d1509',
  'home.svg@140': '140x140:d8eb8991d5fc0d9155834c564dfef9e0fec32ce5da21170823bf5c71c01e6056',
  'home.svg@200': '200x200:cfee72c3baa55e0eeb4aa113fe62b4aa29c3160e7ccec2d617526aa47b183c38',
  'income.svg@140': '140x140:82902b2bf60d1f3c1e0865d0935908c63be5d3a41868955174c5cc7188ed8e5e',
  'income.svg@200': '200x200:1ed8a523f575f1cd864a6b86bf7fb3b77d3e28813960f1d7386432c2140ea8c1',
  'join.svg@140': '140x140:2ff4d815037b81ad23c2a934f21a4b3dfc54777a87994230d79e47612ce192cd',
  'join.svg@200': '200x200:2f4865c661ea6a2a5c467f75ff8c6f37a330e1ff2e34c8e88d0d1d6cd6814e2a',
  'joined.svg@140': '140x140:5f5024bb6f6aac4091f6cffecd4a0ccdc3fedd189c53d130a706759397f8e713',
  'joined.svg@200': '200x200:2e9c76ecdfa167730eefd508a0d753860428fa92a6e8fe72e6a42f748357413e',
  'loan-closed.svg@140': '140x140:ef01ce2a44ac8d46e5cdc5cc465170b62c7684901b9b775eb9a71f6ecd0a9123',
  'loan-closed.svg@200': '200x200:3c4d25fd72393e50b78431ca0b4539581918b3f145e25abf7363d222a5959870',
  'loan-free.svg@140': '140x140:ef01ce2a44ac8d46e5cdc5cc465170b62c7684901b9b775eb9a71f6ecd0a9123',
  'loan-free.svg@200': '200x200:3c4d25fd72393e50b78431ca0b4539581918b3f145e25abf7363d222a5959870',
  'loans.svg@140': '140x140:09207e133fbca699cb49f75470c18c8344ceef13b33c7b135262fd3e152556a3',
  'loans.svg@200': '200x200:a41f7715413722e90601af283a83c9f07b1156fd70bb32a76c64af4b4e89aa42',
  'money.svg@140': '140x140:b8a3a7ec4375b5e86175b859527f8be9d9ffa56dfc96b96457ee25703e8377d0',
  'money.svg@200': '200x200:cdbb871c8cc661c3006bad70479bab64225253b94959f1bb22c924932acdbf14',
  'mood.svg@140': '140x140:3b255c10a42ffea6f40b913219aaaeb0c0f1e96bb35fcef48386f3465da81145',
  'mood.svg@200': '200x200:f2c8b6bf0bf22746274d59da9deaad66a492f128f2ad0b80649069e56075f772',
  'routines.svg@140': '140x140:f165f2ccae335b719d29ee1fb12ad846444969f04802ce319aceae3a7b6d313a',
  'routines.svg@200': '200x200:2910e916ef1dec32008147fde4aa9451e388c5058cf68f8e195b6fa8961e7d0b',
  'savings.svg@140': '140x140:a73ca4a9b895df95805e35cd0875ed13fe73e17f2856d5a71b70b538d83097c7',
  'savings.svg@200': '200x200:1ab84ffc3df4ae3253888d836da0f6c84a55fd90ee2ae7927222f0a297650b95',
  'spends.svg@140': '140x140:5931d6ec8bd5c52e97d171dcddc23d6d4346fbfdd4ee0068e8c3b6cca763bbd2',
  'spends.svg@200': '200x200:ec7d5d329e9e16f561b0dc2780b9311ab75707a52178912b9086b9239f00cd6d',
  'time.svg@140': '140x140:0f22d1809094e1dca7103582d1b7c2638d77422cb7951e79531bbf71237bad6f',
  'time.svg@200': '200x200:fa3900f45a7e003bb032f92c0e8fc558b9a2cb474e61ddd946cc4b974f870522',
  'todo.svg@140': '140x140:68759a554ab5ae1245c2a37e505eebb27e2942349b3b8623e3d54f90e55815a6',
  'todo.svg@200': '200x200:4f568f686bc8ac83971ee0985b655ab6f3184ae9823a9eaac6d91ffb2390c8f6',
  'welcome.svg@140': '140x140:57a17d6c33453363f51259e8f9b6b4e6f2291dc3e1c57d6d94b8ab68a3f1cbeb',
  'welcome.svg@200': '200x200:02977674a86a07a8f487c0770ba5ecb24c1ee778ec2fed6f64401b0ae757d43b',
};

List<File> _files() => Directory('assets/v3/illustrations')
    .listSync()
    .whereType<File>()
    .where((f) => f.path.endsWith('.svg'))
    .toList()
  ..sort((a, b) => a.path.compareTo(b.path));

String _name(File f) => f.uri.pathSegments.last;

Future<String> _pixelHash(String xml, int width) async {
  final info = await vg.loadPicture(SvgStringLoader(xml), null);
  final scale = width / info.size.width;
  final height = (info.size.height * scale).round();
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..scale(scale)
    ..drawPicture(info.picture);
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  info.picture.dispose();
  image.dispose();
  return '${width}x$height:${_hex(SHA256Digest().process(bytes!.buffer.asUint8List()))}';
}

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('there are 23 illustration files', () {
    expect(_files(), hasLength(23));
  });

  test('no file carries a content-credential block', () {
    for (final f in _files()) {
      final s = f.readAsStringSync();
      for (final marker in const ['c2pa', 'jumd', '<metadata', 'xmpmeta']) {
        expect(s.contains(marker), isFalse, reason: '${_name(f)} still has $marker');
      }
    }
  });

  test('no file logs or warns when parsed', () {
    for (final f in _files()) {
      final logs = <String>[];
      runZonedPrint(() {
        // Throws on any unhandled element instead of printing it.
        vgc.parseWithoutOptimizers(f.readAsStringSync(), key: _name(f), warningsAsErrors: true);
      }, logs);
      expect(logs, isEmpty, reason: _name(f));
    }
  });

  testWidgets('every file renders identically to before the strip, at 140 and 200',
      (tester) async {
    final record = Platform.environment['COVE_RECORD_SVG_HASHES'] == '1';
    final got = <String, String>{};
    await tester.runAsync(() async {
      for (final f in _files()) {
        for (final w in _widths) {
          got['${_name(f)}@$w'] = await _pixelHash(f.readAsStringSync(), w);
        }
      }
    });
    if (record) {
      // ignore: avoid_print
      print(got.entries.map((e) => "  '${e.key}': '${e.value}',").join('\n'));
      return;
    }
    expect(got.keys.toSet(), kIllustrationPixelHashes.keys.toSet());
    for (final e in got.entries) {
      expect(e.value, kIllustrationPixelHashes[e.key], reason: '${e.key} pixels changed');
    }
  });
}

void runZonedPrint(void Function() body, List<String> logs) {
  Zone.current
      .fork(specification: ZoneSpecification(print: (_, _, _, line) => logs.add(line)))
      .run(body);
}
