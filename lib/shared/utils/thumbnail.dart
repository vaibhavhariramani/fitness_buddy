import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

/// Covers a third of a phone's width at 3x pixel density.
const thumbnailWidth = 480;

Future<Uint8List> thumbnailFromBytes(Uint8List photo) async {
  final codec = await ui.instantiateImageCodec(photo);
  final frame = await codec.getNextFrame();
  try {
    return await thumbnailFromImage(frame.image);
  } finally {
    frame.image.dispose();
    codec.dispose();
  }
}

/// Shrinks [photo] itself instead of relying on a decode size, because images
/// loaded through an HTML element on the web always arrive at full size.
Future<Uint8List> thumbnailFromImage(ui.Image photo) async {
  final scale = min(1.0, thumbnailWidth / photo.width);
  final width = (photo.width * scale).round();
  final height = max(1, (photo.height * scale).round());

  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    photo,
    ui.Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final small = await picture.toImage(width, height);
  picture.dispose();
  try {
    final pixels = await small.toByteData();
    return img.encodeJpg(
      img.Image.fromBytes(
        width: width,
        height: height,
        bytes: pixels!.buffer,
        numChannels: 4,
      ),
      quality: 80,
    );
  } finally {
    small.dispose();
  }
}
