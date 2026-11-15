import 'package:flutter/foundation.dart';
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

  final List<AppNotification> _local = [];

  List<AppNotification> get local => List.unmodifiable(_local);

  int get unreadCount => _local.where((n) => n.unread).length;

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
    notifyListeners();
  }

  void clear() {
    _local.clear();
    notifyListeners();
  }
}
