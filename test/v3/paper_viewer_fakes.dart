import 'dart:typed_data';

import 'package:cove/v3/documents/paper_share.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:flutter/material.dart';

/// A PDF in tests (pdfium is not here): [pageCount] pages, each a white
/// page reading "PDF" and its byte count and its number.
class FakePaperPdfPages extends PaperPdfPages {
  final int Function() pageCount;
  const FakePaperPdfPages(this.pageCount);

  @override
  Future<PaperPdfDocument?> open(Uint8List bytes, String id) async => _FakeDoc(bytes.length, pageCount());
}

class _FakeDoc implements PaperPdfDocument {
  final int length;
  @override
  final int pageCount;
  bool disposed = false;
  _FakeDoc(this.length, this.pageCount);

  @override
  Widget page(int index) => ColoredBox(
        color: Colors.white,
        child: Center(child: Text(index == 0 ? 'PDF $length' : 'PDF $length p${index + 1}')),
      );

  @override
  void dispose() => disposed = true;
}

/// The share sheet in tests: keeps what it was handed.
class FakePaperShare implements PaperShare {
  final List<List<PaperShareFile>> shared = [];
  final List<String> titles = [];

  @override
  Future<void> share(List<PaperShareFile> files, {required String title}) async {
    shared.add(files);
    titles.add(title);
  }
}
