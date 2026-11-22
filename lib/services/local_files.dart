import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Device-local file storage (Batch 3).
///
/// Gallery/camera files live in temp cache dirs that Android can
/// wipe at any time — a picked photo or post saved only by its
/// cache path disappears (the profile-photo bug: upload the photo,
/// the app restarts, the photo is gone). Everything the user picks
/// is copied into the app documents dir FIRST, so it survives
/// restarts and cache cleanups.
class LocalFiles {
  LocalFiles._();

  static Future<Directory> _docsDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final sub = Directory('${dir.path}/mizolive');
    if (!await sub.exists()) await sub.create(recursive: true);
    return sub;
  }

  /// Copies [src] into the app documents dir under [name] and
  /// returns the new path. On any failure returns [src.path]
  /// unchanged — the caller keeps the original file, never loses it.
  static Future<String> copyToAppDir(File src, String name) async {
    try {
      final dir = await _docsDir();
      final dst = File('${dir.path}/$name');
      await src.copy(dst.path);
      return dst.path;
    } catch (_) {
      return src.path;
    }
  }

  /// Writes [bytes] into the app documents dir under [name]
  /// and returns the new path (Batch 5 — the in-app cropper
  /// produces bytes, not a file). On failure returns ''.
  static Future<String> writeBytesToAppDir(List<int> bytes, String name) async {
    try {
      final dir = await _docsDir();
      final dst = File('${dir.path}/$name');
      await dst.writeAsBytes(bytes);
      return dst.path;
    } catch (_) {
      return '';
    }
  }

  static String avatarFileName() =>
      'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';

  static String postFileName({required bool isVideo}) =>
      'post_${DateTime.now().millisecondsSinceEpoch}.${isVideo ? 'mp4' : 'jpg'}';

  /// Voice messages (Batch 7): AAC audio stored in the app
  /// documents dir so it survives cache cleanups.
  static String voiceFileName() =>
      'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

  /// Absolute path for a file name inside the app documents dir.
  static Future<String> appDirPath(String name) async {
    final dir = await _docsDir();
    return '${dir.path}/$name';
  }
}
