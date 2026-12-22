import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:fitness_buddy/shared/utils/thumbnail.dart';

Uint8List _photo(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(200, 40, 40));
  return img.encodeJpg(image);
}

void main() {
  testWidgets('shrinks a photo, keeping its shape and colours', (tester) async {
    final thumb = await tester.runAsync(
      () => thumbnailFromBytes(_photo(1200, 1600)),
    );
    final decoded = img.decodeJpg(thumb!)!;
    expect((decoded.width, decoded.height), (thumbnailWidth, 640));
    final pixel = decoded.getPixel(200, 300);
    expect(pixel.r, closeTo(200, 6));
    expect(pixel.b, closeTo(40, 6));
  });

  testWidgets('never enlarges a small photo', (tester) async {
    final thumb = await tester.runAsync(
      () => thumbnailFromBytes(_photo(100, 80)),
    );
    expect(img.decodeJpg(thumb!)!.width, 100);
  });
}
