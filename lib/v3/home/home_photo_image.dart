import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Longest side of the shared Home photo, in pixels (`V3.10d`). The tile is
/// half the 393 wide screen, so about 525 px across at 3x; 1,000 px leaves
/// room for a full-screen look later.
const int kHomePhotoLongestSide = 1000;

/// JPEG quality of the shared Home photo (`V3.10d`, measured in the report).
const int kHomePhotoJpegQuality = 72;

/// Shrinks a picked picture for the home: turned upright, longest side at
/// most [kHomePhotoLongestSide], every metadata block dropped (EXIF with
/// location, camera and time, ICC profile, comments), re-encoded as JPEG.
/// Null when the bytes are not a picture.
Future<Uint8List?> shrinkHomePhoto(Uint8List raw) => compute(shrinkHomePhotoSync, raw);

/// [shrinkHomePhoto] on the calling isolate.
Uint8List? shrinkHomePhotoSync(Uint8List raw) {
  final decoded = img.decodeImage(raw);
  if (decoded == null) return null;
  var out = img.bakeOrientation(decoded);
  final longest = out.width > out.height ? out.width : out.height;
  if (longest > kHomePhotoLongestSide) {
    out = out.width >= out.height
        ? img.copyResize(out, width: kHomePhotoLongestSide, interpolation: img.Interpolation.average)
        : img.copyResize(out, height: kHomePhotoLongestSide, interpolation: img.Interpolation.average);
  }
  out.exif = img.ExifData();
  out.iccProfile = null;
  out.textData = null;
  return img.encodeJpg(out, quality: kHomePhotoJpegQuality);
}
