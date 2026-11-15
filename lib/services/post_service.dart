import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A user post (photo or video) uploaded from Discover
/// (video issue #10). Posts live on the device until the backend
/// arrives — the file paths persist in SharedPreferences and the
/// posts sync to the API later. Nothing is faked: a post exists
/// only because the user actually picked the media.
class LocalPost {
  final String id;
  final String path;
  final bool isVideo;
  final String caption;
  final DateTime createdAt;

  const LocalPost({
    required this.id,
    required this.path,
    required this.isVideo,
    required this.caption,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'isVideo': isVideo,
        'caption': caption,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory LocalPost.fromJson(Map<String, dynamic> j) => LocalPost(
        id: '${j['id'] ?? ''}',
        path: '${j['path'] ?? ''}',
        isVideo: j['isVideo'] == true,
        caption: '${j['caption'] ?? ''}',
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          (j['createdAt'] as num?)?.toInt() ?? 0,
        ),
      );
}

class PostService extends ChangeNotifier {
  PostService._();
  static final PostService instance = PostService._();

  static const _kPosts = 'pl_local_posts';

  final List<LocalPost> _posts = [];
  bool _loaded = false;

  List<LocalPost> get posts => List.unmodifiable(_posts);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_kPosts) ?? const [];
      _posts.clear();
      for (final item in raw) {
        try {
          _posts.add(LocalPost.fromJson(
            jsonDecode(item) as Map<String, dynamic>,
          ));
        } catch (_) {
          // One corrupt entry must not drop the rest.
        }
      }
      _posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();
    } catch (_) {
      // Posts are best-effort device data; a storage hiccup must
      // never break the screen.
    }
  }

  Future<void> addPost({
    required String path,
    required bool isVideo,
    String caption = '',
  }) async {
    final post = LocalPost(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      path: path,
      isVideo: isVideo,
      caption: caption.trim(),
      createdAt: DateTime.now(),
    );
    _posts.insert(0, post);
    notifyListeners();
    await _persist();
  }

  Future<void> removePost(String id) async {
    _posts.removeWhere((p) => p.id == id);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _kPosts,
        _posts.map((p) => jsonEncode(p.toJson())).toList(),
      );
    } catch (_) {
      // Best effort only.
    }
  }
}
