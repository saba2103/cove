// V3.11e: a Home photo state held still, for goldens, the one-bar walk and
// widget tests that only draw.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// A 1×1 PNG, so a photo decodes like a real one.
final Uint8List kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);

class FixedHomePhotoNotifier extends V3HomePhotoNotifier {
  final V3HomePhotoState initial;
  FixedHomePhotoNotifier(this.initial);

  @override
  V3HomePhotoState build() => initial;
}

/// [n] photos (ids `p0`, `p1`, …) all drawn with [image].
V3HomePhotoState fixedHomePhotos(
  int n, {
  ImageProvider? image,
  int arriving = 0,
  List<String> damagedIds = const <String>[],
}) =>
    V3HomePhotoState(
      imageOverride: n == 0 ? null : image,
      memoryBytes: n == 0 ? null : kTinyPng,
      photos: [
        for (var i = 0; i < n; i++)
          V3HomePhoto(
            id: 'p$i',
            order: i,
            updatedAt: DateTime.utc(2026, 12, 1, 0, i),
            bytes: kTinyPng,
          ),
      ],
      arriving: arriving,
      damagedIds: damagedIds,
    );

Override fixedHomePhotosOverride(V3HomePhotoState state) =>
    v3HomePhotoProvider.overrideWith(() => FixedHomePhotoNotifier(state));
