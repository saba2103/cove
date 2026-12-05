import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Where a Home photo is centred inside its crop (`V3.11i`, Saba's finding
/// 23). [x] and [y] are each 0 to 1 across the photo; 0.5, 0.5 is the centre,
/// which is how every photo looked before. Non-destructive: the stored
/// picture never changes. Position only; a zoom later would add a scale next
/// to these two and leave them as they are.
@immutable
class HomePhotoFocus {
  final double x;
  final double y;
  const HomePhotoFocus(this.x, this.y);

  static const HomePhotoFocus centre = HomePhotoFocus(0.5, 0.5);

  /// One nudge of the Move buttons: 5 percent of the photo.
  static const double step = 0.05;

  bool get isCentre => (x - 0.5).abs() < 1e-6 && (y - 0.5).abs() < 1e-6;

  Map<String, dynamic> toJson() => <String, dynamic>{'x': x, 'y': y};

  /// A focus read from a file or an event; null unless both are numbers
  /// from 0 to 1.
  static HomePhotoFocus? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final x = raw['x'];
    final y = raw['y'];
    if (x is! num || y is! num) return null;
    final fx = x.toDouble();
    final fy = y.toDouble();
    if (!fx.isFinite || !fy.isFinite || fx < 0 || fx > 1 || fy < 0 || fy > 1) return null;
    return HomePhotoFocus(fx, fy);
  }

  /// Orders two focus points made in the same millisecond, so both phones
  /// keep the same one.
  int compareTo(HomePhotoFocus o) => x != o.x ? x.compareTo(o.x) : y.compareTo(o.y);

  @override
  bool operator ==(Object other) => other is HomePhotoFocus && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'HomePhotoFocus';
}

/// How far the focus can go on each axis while a [box] cut from an [image]
/// stays inside the photo. An axis with no spare room has min == max == 0.5.
({double minX, double maxX, double minY, double maxY}) homePhotoFocusRange(Size image, Size box) {
  final crop = _cropSize(image, box);
  if (crop == null) return (minX: 0.5, maxX: 0.5, minY: 0.5, maxY: 0.5);
  final hx = crop.width / image.width / 2;
  final hy = crop.height / image.height / 2;
  return (minX: hx, maxX: 1 - hx, minY: hy, maxY: 1 - hy);
}

/// [focus] kept to what a [box] can show of an [image].
HomePhotoFocus clampHomePhotoFocus(HomePhotoFocus focus, Size image, Size box) {
  final r = homePhotoFocusRange(image, box);
  return HomePhotoFocus(focus.x.clamp(r.minX, r.maxX), focus.y.clamp(r.minY, r.maxY));
}

/// The part of [image] (in its own pixels) that a [box] shows: the photo
/// scaled to cover the box, the cut centred on [focus] as far as the photo
/// allows. Never leaves the photo. The one rule for every crop of a Home
/// photo.
Rect homePhotoCropRect(Size image, Size box, HomePhotoFocus? focus) {
  final crop = _cropSize(image, box);
  if (crop == null) return Offset.zero & image;
  final f = focus ?? HomePhotoFocus.centre;
  final left = (f.x * image.width - crop.width / 2).clamp(0.0, image.width - crop.width);
  final top = (f.y * image.height - crop.height / 2).clamp(0.0, image.height - crop.height);
  return Rect.fromLTWH(left, top, crop.width, crop.height);
}

/// [homePhotoCropRect] as the [Alignment] for `BoxFit.cover`. No focus is
/// [Alignment.center], exactly as before `V3.11i`.
Alignment homePhotoAlignment(Size image, Size box, HomePhotoFocus? focus) {
  if (focus == null || focus.isCentre) return Alignment.center;
  final r = homePhotoCropRect(image, box, focus);
  final spareX = image.width - r.width;
  final spareY = image.height - r.height;
  return Alignment(
    spareX <= 1e-9 ? 0 : r.left / spareX * 2 - 1,
    spareY <= 1e-9 ? 0 : r.top / spareY * 2 - 1,
  );
}

/// The size of the cut in image pixels, or null for an empty size.
Size? _cropSize(Size image, Size box) {
  if (image.width <= 0 || image.height <= 0 || box.width <= 0 || box.height <= 0) return null;
  final scale = box.width / image.width > box.height / image.height
      ? box.width / image.width
      : box.height / image.height;
  final w = box.width / scale;
  final h = box.height / scale;
  return Size(w > image.width ? image.width : w, h > image.height ? image.height : h);
}
