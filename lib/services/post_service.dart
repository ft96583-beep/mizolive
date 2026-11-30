import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_config.dart';
import '../state/app_state.dart';
import 'api_service.dart';

/// One comment on a post. `imagePath` is a device file path (or
/// a remote URL) when the comment carries a photo (Batch 6).
class PostComment {
  final String id;
  final String author;
  final String text;
  final String? imagePath;
  final DateTime createdAt;

  const PostComment({
    required this.id,
    required this.author,
    required this.text,
    this.imagePath,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'author': author,
        'text': text,
        if (imagePath != null) 'imagePath': imagePath,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory PostComment.fromJson(Map<String, dynamic> j) => PostComment(
        id: '${j['id'] ?? ''}',
        author: '${j['author'] ?? j['author_name'] ?? 'Mizo Live user'}',
        text: '${j['text'] ?? ''}',
        imagePath: (j['imagePath'] ?? j['image_path']) is String && (j['imagePath'] ?? j['image_path'] as String).trim().isNotEmpty ? (j['imagePath'] ?? j['image_path'] as String) : null,
        createdAt: _parseTime(j['createdAt'] ?? j['created_at']),
      );

  static DateTime _parseTime(dynamic raw) {
    if (raw is num) return DateTime.fromMillisecondsSinceEpoch(raw.toInt());
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}

/// A user post (photo or video) — Batch 2, system 4.
///
/// Demo mode: posts live on this device (SharedPreferences) until
/// the backend arrives; the feed then comes from GET /posts and
/// these fields map 1:1 to the server JSON (see
/// BACKEND-HANDOVER.md). Counts are REAL: they only ever change
/// because the user (or another user, via the server) actually
/// liked / commented / shared / saved. Demo seed posts carry
/// `isSeed` and are labelled DEMO in the UI — their counts are
/// sample data, shown as such.
class LocalPost {
  final String id;
  final String authorId;
  final String authorName;
  final String authorHandle;
  final String path;
  final bool isVideo;
  final String caption;
  final DateTime createdAt;
  final bool isSeed;

  int likesCount;
  int commentsCount;
  int sharesCount;
  bool liked;
  bool saved;
  bool followingAuthor;

  /// New Reel flow (Batch 6): the author can turn comments off
  /// for this post. Default true.
  bool allowComments;

  /// New Reel flow (Batch 6): Private audience — the post shows a
  /// "Private" badge in the feed. In demo mode the feed lives on
  /// this device, so the badge marks it; the server enforces the
  /// audience once connected.
  bool isPrivate;
  final List<PostComment> comments;

  LocalPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorHandle,
    required this.path,
    required this.isVideo,
    required this.caption,
    required this.createdAt,
    this.isSeed = false,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.liked = false,
    this.saved = false,
    this.followingAuthor = false,
    this.allowComments = true,
    this.isPrivate = false,
    List<PostComment>? comments,
  }) : comments = comments ?? [];

  /// True when the media is a remote URL (server post); local
  /// posts keep a device file path, seed posts keep '' (the card
  /// shows a gradient cover instead).
  bool get isRemoteMedia => path.startsWith('http');

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'authorHandle': authorHandle,
        'path': path,
        'isVideo': isVideo,
        'caption': caption,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'isSeed': isSeed,
        'likesCount': likesCount,
        'commentsCount': commentsCount,
        'sharesCount': sharesCount,
        'liked': liked,
        'saved': saved,
        'followingAuthor': followingAuthor,
        'allowComments': allowComments,
        'isPrivate': isPrivate,
        'comments': comments.map((c) => c.toJson()).toList(),
      };

  factory LocalPost.fromJson(Map<String, dynamic> j) {
    final createdRaw = j['createdAt'] ?? j['created_at'];
    final created = createdRaw is num
        ? DateTime.fromMillisecondsSinceEpoch(createdRaw.toInt())
        : (createdRaw is String ? DateTime.tryParse(createdRaw) ?? DateTime.now() : DateTime.now());
    final rawComments = j['comments'];
    final parsedComments = <PostComment>[];
    if (rawComments is List) {
      for (final c in rawComments) {
        if (c is Map) parsedComments.add(PostComment.fromJson(c.cast<String, dynamic>()));
      }
    }
    final type = '${j['type'] ?? ''}';
    return LocalPost(
      id: '${j['id'] ?? ''}',
      authorId: '${j['authorId'] ?? j['user_id'] ?? 'me'}',
      authorName: '${j['authorName'] ?? j['author_name'] ?? 'Mizo Live user'}',
      authorHandle: '${j['authorHandle'] ?? j['author_handle'] ?? '@user'}',
      path: '${j['path'] ?? j['media_url'] ?? ''}',
      isVideo: j['isVideo'] == true || type == 'video',
      caption: '${j['caption'] ?? ''}',
      createdAt: created,
      isSeed: j['isSeed'] == true,
      likesCount: (j['likesCount'] as num?)?.toInt() ?? (j['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (j['commentsCount'] as num?)?.toInt() ?? (j['comments_count'] as num?)?.toInt() ?? parsedComments.length,
      sharesCount: (j['sharesCount'] as num?)?.toInt() ?? (j['shares_count'] as num?)?.toInt() ?? 0,
      liked: j['liked'] == true,
      saved: j['saved'] == true,
      followingAuthor: j['followingAuthor'] == true || j['following_author'] == true,
      allowComments: j['allowComments'] == false || j['allow_comments'] == false ? false : true,
      isPrivate: j['isPrivate'] == true || j['is_private'] == true,
      comments: parsedComments,
    );
  }
}

class PostService extends ChangeNotifier {
  PostService._();
  static final PostService instance = PostService._();

  static const _kPosts = 'pl_local_posts';
  static const _kSeeded = 'pl_posts_seeded';

  final List<LocalPost> _posts = [];
  bool _loaded = false;

  List<LocalPost> get posts => List.unmodifiable(_posts);

  LocalPost? postById(String id) {
    for (final p in _posts) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Feed entry point: server feed when the backend is connected,
  /// local posts (+ one-time DEMO seeds) otherwise.
  Future<void> loadFeed() async {
    if (ApiConfig.isConfigured) {
      final r = await ApiService.getPosts();
      if (r.isSuccess) {
        _posts
          ..clear()
          ..addAll((r.data ?? []).map(LocalPost.fromJson));
        _posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _loaded = true;
        notifyListeners();
      }
      return;
    }
    await load();
  }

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
      // First launch: three clearly-labelled DEMO posts so the
      // feed is reviewable before anyone posts. Their counts are
      // sample data — the card says DEMO.
      if (_posts.isEmpty && !(prefs.getBool(_kSeeded) ?? false)) {
        _posts.addAll(_seedPosts());
        await prefs.setBool(_kSeeded, true);
        await _persist();
      }
      _posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();
    } catch (_) {
      // Posts are best-effort device data; a storage hiccup must
      // never break the screen.
    }
  }

  static List<LocalPost> _seedPosts() {
    final now = DateTime.now();
    return [
      LocalPost(
        id: 'seed-1',
        authorId: 'seed-ayesha',
        authorName: 'Ayesha Khan',
        authorHandle: '@ayesha',
        path: '',
        isVideo: false,
        caption: 'Evening vibes — new song cover coming tonight! What should I sing first?',
        createdAt: now.subtract(const Duration(hours: 2)),
        isSeed: true,
        likesCount: 128,
        commentsCount: 12,
        sharesCount: 9,
      ),
      LocalPost(
        id: 'seed-2',
        authorId: 'seed-bilal',
        authorName: 'Bilal Ahmed',
        authorHandle: '@bilal',
        path: '',
        isVideo: true,
        caption: 'My first week on Mizo Live — thank you for 500 followers!',
        createdAt: now.subtract(const Duration(hours: 7)),
        isSeed: true,
        likesCount: 342,
        commentsCount: 41,
        sharesCount: 23,
      ),
      LocalPost(
        id: 'seed-3',
        authorId: 'seed-sara',
        authorName: 'Sara Malik',
        authorHandle: '@sara',
        path: '',
        isVideo: false,
        caption: 'Behind the scenes of my audio room. See you at 9 tonight!',
        createdAt: now.subtract(const Duration(days: 1, hours: 3)),
        isSeed: true,
        likesCount: 87,
        commentsCount: 8,
        sharesCount: 4,
      ),
    ];
  }

  /// Creates a post. Server-connected: the media is uploaded to
  /// POST /posts (multipart) and the server-confirmed post is
  /// inserted — the post then lives in the backend, not just on
  /// this device. Returns false when the server refuses (nothing
  /// is saved locally in that case — a failed upload must never
  /// look posted). Not connected: the post is stored on-device
  /// as before. Callers show the error snack when this is false.
  Future<bool> addPost({
    required String path,
    required bool isVideo,
    String caption = '',
    bool allowComments = true,
    bool isPrivate = false,
  }) async {
    if (ApiConfig.isConfigured) {
      final r = await ApiService.createPost(
        path: path,
        isVideo: isVideo,
        caption: caption,
        allowComments: allowComments,
        isPrivate: isPrivate,
      );
      if (!r.isSuccess) return false;
      final d = r.data ?? const {};
      if (d['id'] == null) return false;
      await insertServerPost(LocalPost.fromJson(d));
      return true;
    }
    final s = AppState.instance;
    final post = LocalPost(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      authorId: s.userId,
      authorName: s.userName,
      authorHandle: s.userHandle,
      path: path,
      isVideo: isVideo,
      caption: caption.trim(),
      createdAt: DateTime.now(),
      allowComments: allowComments,
      isPrivate: isPrivate,
    );
    _posts.insert(0, post);
    notifyListeners();
    await _persist();
    return true;
  }

  /// Deletes a post. Server-connected: DELETE /posts/:id must
  /// confirm first — the local copy is removed only on success,
  /// so a failed delete never drops a post the server still has.
  /// Returns false when the server refuses.
  Future<bool> removePost(String id) async {
    if (ApiConfig.isConfigured) {
      final r = await ApiService.deletePost(id);
      if (!r.isSuccess) return false;
    }
    _posts.removeWhere((p) => p.id == id);
    notifyListeners();
    await _persist();
    return true;
  }

  /// Inserts a server-confirmed post (POST /posts response) into
  /// the local feed, skipping it when the id is already there
  /// (prevents a double entry after an upload + feed refresh).
  Future<void> insertServerPost(LocalPost post) async {
    if (postById(post.id) != null) return;
    _posts.insert(0, post);
    _posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    notifyListeners();
    await _persist();
  }

  /// Like / unlike. Server-connected: the server count wins;
  /// demo: the tap itself is the real action, counted locally.
  Future<void> toggleLike(String id) async {
    final post = postById(id);
    if (post == null) return;
    final next = !post.liked;
    if (ApiConfig.isConfigured) {
      final r = await ApiService.likePost(id, next);
      if (r.isSuccess) {
        post.liked = next;
        if (r.data != null) post.likesCount = r.data!;
        notifyListeners();
        await _persist();
      }
      return;
    }
    post.liked = next;
    post.likesCount += next ? 1 : -1;
    if (post.likesCount < 0) post.likesCount = 0;
    notifyListeners();
    await _persist();
  }

  /// Adds a comment (author = current user). Batch 6: a photo
  /// can be attached — a comment may be image-only (empty text
  /// + image). Server-connected: the comment is confirmed by the
  /// server first (image upload rides with the comment payload).
  Future<bool> addComment(String id, String text, {String? imagePath}) async {
    final clean = text.trim();
    if (clean.isEmpty && (imagePath == null || imagePath.isEmpty)) return false;
    final post = postById(id);
    if (post == null) return false;
    if (ApiConfig.isConfigured) {
      final r = await ApiService.commentPost(id, clean, imagePath: imagePath);
      if (!r.isSuccess) return false;
      final d = r.data ?? const {};
      final count = (d['comments_count'] as num?)?.toInt();
      final rawComment = d['comment'];
      if (rawComment is Map) {
        post.comments.add(PostComment.fromJson(rawComment.cast<String, dynamic>()));
      } else {
        post.comments.add(PostComment(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          author: AppState.instance.userName,
          text: clean,
          imagePath: imagePath,
          createdAt: DateTime.now(),
        ));
      }
      post.commentsCount = count ?? post.comments.length;
      notifyListeners();
      await _persist();
      return true;
    }
    post.comments.add(PostComment(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      author: AppState.instance.userName,
      text: clean,
      imagePath: imagePath,
      createdAt: DateTime.now(),
    ));
    post.commentsCount = post.comments.length;
    notifyListeners();
    await _persist();
    return true;
  }

  Future<void> toggleSave(String id) async {
    final post = postById(id);
    if (post == null) return;
    final next = !post.saved;
    if (ApiConfig.isConfigured) {
      final r = await ApiService.savePost(id, next);
      if (!r.isSuccess) return;
    }
    post.saved = next;
    notifyListeners();
    await _persist();
  }

  /// The share link for a post — built from the admin-set base
  /// (Batch 6: mizolive.store/p/<id>). Reading the link counts
  /// NOTHING; only [recordShare] counts, and only when the user
  /// actually shares (share sheet action), never on tap.
  String? linkFor(String id) {
    final post = postById(id);
    if (post == null) return null;
    return AppConfig.postLink(post.id);
  }

  /// Records ONE real share (the user picked a destination in the
  /// share sheet and the share went out). Server-connected: the
  /// server count wins. Batch 6 fix: the old code counted every
  /// tap on the share button — the count grew per tap.
  Future<String?> recordShare(String id) async {
    final post = postById(id);
    if (post == null) return null;
    if (ApiConfig.isConfigured) {
      final r = await ApiService.sharePost(id);
      if (r.isSuccess && r.data != null) post.sharesCount = r.data!;
    } else {
      post.sharesCount += 1;
    }
    notifyListeners();
    await _persist();
    return AppConfig.postLink(post.id);
  }

  /// Follow / unfollow the post's author. Uses the same follow
  /// API as hosts (POST|DELETE /users/:id/follow). Following
  /// yourself is not possible.
  Future<void> toggleFollowAuthor(String id) async {
    final post = postById(id);
    if (post == null) return;
    if (post.authorId == AppState.instance.userId) return;
    final next = !post.followingAuthor;
    final r = await ApiService.toggleFollow(post.authorId, next);
    if (!r.isSuccess) return;
    post.followingAuthor = next;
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
