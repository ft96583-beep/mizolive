import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../widgets/common.dart';

/// Notifications (video issue #25): local in-app events from
/// NotificationService (live started, gift sent, new follow,
/// message sent — real events from this session) shown above
/// server notifications from ApiService. Loading → list / error
/// / empty. No FCM yet — that arrives with the backend.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final r = await ApiService.getNotifications();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.isSuccess) {
        _items = r.data ?? [];
      } else {
        _failed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Notifications', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        actions: [
          AnimatedBuilder(
            animation: NotificationService.instance,
            builder: (context, _) {
              if (NotificationService.instance.unreadCount == 0) return const SizedBox.shrink();
              return TextButton(
                onPressed: () async {
                  // Server rows first (so the unread dot never
                  // comes back after a reload), then the local
                  // in-app events. A failed server call still
                  // marks the local list read.
                  if (ApiConfig.isConfigured) {
                    await ApiService.markNotificationsRead();
                  }
                  NotificationService.instance.markAllRead();
                },
                child: Text('Mark all read', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
              );
            },
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: NotificationService.instance,
        builder: (context, _) {
          // Local events first (newest), then server items.
          final all = [...NotificationService.instance.local, ..._items];
          if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          if (_failed && all.isEmpty) {
            return EmptyStateView(icon: Icons.wifi_off_rounded, title: 'Could not load notifications', subtitle: 'Something went wrong. Please try again.', actionLabel: 'Retry', onAction: _load);
          }
          if (all.isEmpty) {
            return const EmptyStateView(
              icon: Icons.notifications_none_rounded,
              title: 'No notifications yet',
              subtitle: 'Live alerts, new followers and gift updates will appear here.',
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _load,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
              itemCount: all.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final n = all[i];
                          return FadeSlideIn(
                            index: i,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: n.unread ? AppColors.primary.withValues(alpha: 0.35) : AppColors.border),
                                boxShadow: AppShadows.card,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(color: n.color.withValues(alpha: 0.12), shape: BoxShape.circle),
                                    child: Icon(n.icon, size: 21, color: n.color),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(child: Text(n.title, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                            Text(n.when, style: ts(11, FontWeight.w600, AppColors.textMuted)),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(n.body, style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
                                      ],
                                    ),
                                  ),
                                  if (n.unread) ...[
                                    const SizedBox(width: 8),
                                    Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 5), decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.primary)),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    );
          },
        ),
    );
  }
}
