import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import '../data/catalog.dart';

/// Local notification centre (video issue #25).
///
/// The app had no notifications at all — not even for its own
/// events. This service collects in-app events (live started,
/// gift sent, new follow, message sent, welcome) and shows them
/// in the Notifications screen. Real push (FCM) arrives with the
/// backend; until then every notification here is a REAL local
/// event that actually happened in this session — nothing is
/// invented.
class NotificationService extends ChangeNotifier {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _kLocal = 'pl_local_notifications';
  final List<AppNotification> _local = [];
  bool _loaded = false;

  List<AppNotification> get local => List.unmodifiable(_local);

  int get unreadCount => _local.where((n) => n.unread).length;

  /// Loads the persisted local events (Fix 4 — called from main()
  /// before the first frame, so the badge and the list agree from
  /// the start and survive a reload).
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kLocal);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _local
          ..clear()
          ..addAll(decoded.whereType<Map>().map((m) => AppNotification.fromLocal(m.cast<String, dynamic>())).whereType<AppNotification>());
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kLocal, jsonEncode(_local.map((n) => n.toJson()).toList()));
    } catch (_) {}
  }

  void add({
    required String title,
    required String body,
    IconData icon = Icons.notifications,
    Color color = const Color(0xFF0D9488),
  }) {
    _local.insert(
      0,
      AppNotification(
        title: title,
        body: body,
        when: 'Just now',
        icon: icon,
        color: color,
        unread: true,
      ),
    );
    // Keep the list bounded — newest 50 win.
    if (_local.length > 50) _local.removeRange(50, _local.length);
    _persist();
    notifyListeners();
  }

  /// Marks ONE notification read (Batch 6: the Home popup marks
  /// the notification it showed as read, so it never pops up
  /// again in this session).
  void markRead(AppNotification n) {
    final i = _local.indexWhere((e) => identical(e, n));
    if (i < 0) return;
    _local[i] = AppNotification(
      title: n.title,
      body: n.body,
      when: n.when,
      icon: n.icon,
      color: n.color,
    );
    _persist();
    notifyListeners();
  }

  void markAllRead() {
    if (_local.isEmpty) return;
    for (var i = 0; i < _local.length; i++) {
      final n = _local[i];
      if (n.unread) {
        _local[i] = AppNotification(
          title: n.title,
          body: n.body,
          when: n.when,
          icon: n.icon,
          color: n.color,
        );
      }
    }
    _persist();
    notifyListeners();
  }

  void clear() {
    _local.clear();
    _persist();
    notifyListeners();
  }
}
