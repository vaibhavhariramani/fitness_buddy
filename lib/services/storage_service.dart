import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

import '../shared/utils/thumbnail.dart';

/// A stored photo and its small copy.
typedef UploadedPhoto = ({String url, String? thumbUrl});

class StorageService {
  final FirebaseStorage _storage;

  StorageService({FirebaseStorage? storage})
    : _storage = storage ?? FirebaseStorage.instance;

  /// A log's photo never changes once uploaded, so browsers may keep it.
  /// Storage's own default makes them ask for it again on every visit.
  static const _cacheControl = 'private, max-age=31536000, immutable';

  Future<String> _put(String path, Uint8List bytes, String contentType) async {
    final ref = _storage.ref(path);
    await ref.putData(
      bytes,
      SettableMetadata(contentType: contentType, cacheControl: _cacheControl),
    );
    return ref.getDownloadURL();
  }

  /// [path] has no extension. The thumbnail is optional: failing to make one
  /// must not lose the photo itself.
  Future<UploadedPhoto> _uploadWithThumb(
    String path,
    Uint8List bytes,
    String contentType,
  ) async {
    final thumb = _tryPutThumb(path, bytes);
    final url = await _put('$path.jpg', bytes, contentType);
    return (url: url, thumbUrl: await thumb);
  }

  Future<String?> _tryPutThumb(String path, Uint8List bytes) async {
    try {
      return await _put(
        '${path}_thumb.jpg',
        await thumbnailFromBytes(bytes),
        'image/jpeg',
      );
    } catch (_) {
      return null;
    }
  }

  /// [path] has no extension, as in [_uploadWithThumb].
  Future<void> _deleteWithThumb(String path) async {
    for (final file in ['$path.jpg', '${path}_thumb.jpg']) {
      try {
        await _storage.ref(file).delete();
      } on FirebaseException {
        // Already gone — nothing to do.
      }
    }
  }

  /// Adds the thumbnail for a photo that was uploaded without one, and lets
  /// browsers cache the original from now on.
  Future<String> addMissingThumbnail({
    required String uid,
    required String collection,
    required String logId,
    required Uint8List thumbnail,
  }) async {
    final path = 'users/$uid/$collection/$logId';
    final url = await _put('${path}_thumb.jpg', thumbnail, 'image/jpeg');
    try {
      await _storage
          .ref('$path.jpg')
          .updateMetadata(SettableMetadata(cacheControl: _cacheControl));
    } on FirebaseException {
      // Only a caching hint — the thumbnail is what matters.
    }
    return url;
  }

  /// Uploads meal photo bytes (works uniformly on web and mobile) and
  /// returns the public download URL to store on the meal document.
  Future<UploadedPhoto> uploadMealPhoto({
    required String uid,
    required String mealId,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) {
    return _uploadWithThumb('users/$uid/meals/$mealId', bytes, contentType);
  }

  Future<void> deleteMealPhoto({required String uid, required String mealId}) =>
      _deleteWithThumb('users/$uid/meals/$mealId');

  /// Uploads a weight-log photo (also used as a body-transformation progress
  /// pic) and returns its public download URL.
  Future<UploadedPhoto> uploadWeightPhoto({
    required String uid,
    required String logId,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) {
    return _uploadWithThumb('users/$uid/weightLogs/$logId', bytes, contentType);
  }

  Future<void> deleteWeightPhoto({
    required String uid,
    required String logId,
  }) => _deleteWithThumb('users/$uid/weightLogs/$logId');

  /// Uploads a post-workout photo and returns its public download URL.
  Future<UploadedPhoto> uploadWorkoutPhoto({
    required String uid,
    required String workoutId,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) {
    return _uploadWithThumb(
      'users/$uid/workouts/$workoutId',
      bytes,
      contentType,
    );
  }

  Future<void> deleteWorkoutPhoto({
    required String uid,
    required String workoutId,
  }) => _deleteWithThumb('users/$uid/workouts/$workoutId');
}
