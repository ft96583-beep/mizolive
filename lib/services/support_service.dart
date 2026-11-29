import '../data/app_config.dart';
import 'api_service.dart';

/// One support ticket, as returned by GET /support/tickets/mine.
/// Parsing is defensive on purpose: any field may be missing or
/// differently shaped — the screen must never crash on a ticket
/// it cannot parse. The endpoints are LIVE (backend audit
/// 2026-11-29: POST /support/tickets -> 201, GET /mine -> 200).
class SupportTicket {
  final String id;
  final String category;
  final String subject;
  final String message;
  final String status; // e.g. 'open' | 'answered' | 'closed'
  final DateTime? createdAt;

  const SupportTicket({
    required this.id,
    required this.category,
    required this.subject,
    required this.message,
    required this.status,
    this.createdAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> j) {
    final createdRaw = j['created_at'] ?? j['createdAt'];
    DateTime? created;
    if (createdRaw is String) created = DateTime.tryParse(createdRaw);
    if (createdRaw is num) {
      created = DateTime.fromMillisecondsSinceEpoch(createdRaw.toInt() * 1000, isUtc: true);
    }
    return SupportTicket(
      id: '${j['id'] ?? j['ticket_id'] ?? ''}',
      category: '${j['category'] ?? 'Other'}',
      subject: '${j['subject'] ?? j['title'] ?? ''}',
      message: '${j['message'] ?? j['body'] ?? ''}',
      status: '${j['status'] ?? 'open'}',
      createdAt: created,
    );
  }
}

/// Thin wrapper over the ApiService support calls, so the screen
/// never touches transport details. Returns records:
/// (ok, ticketId, error) for create; (ok, tickets, error) for list.
class SupportService {
  /// Categories the user picks from when filing a ticket. These
  /// are the app's labels — the backend stores them as-is. When
  /// the admin sends `support_categories` via /config, those
  /// win; until then (the backend does not send that key yet)
  /// the five agreed labels below are used.
  static List<String> get categories =>
      AppConfig.supportCategories.isNotEmpty ? AppConfig.supportCategories : const ['Account', 'Payment', 'Live/PK', 'Gifts', 'Other'];

  /// The address the "Email support" button writes to lives in
  /// AppConfig.supportEmail (set by the admin via /config); when
  /// it is not set yet the screen falls back to the live mailbox
  /// support@mizolive.store (Boss, 2026-11-29 — mailbox created).
  static const String fallbackSupportEmail = 'support@mizolive.store';

  static Future<({bool ok, String? ticketId, String? error})> createTicket({
    required String category,
    required String subject,
    required String message,
  }) async {
    final r = await ApiService.createSupportTicket(
      category: category,
      subject: subject,
      message: message,
    );
    if (!r.isSuccess) return (ok: false, ticketId: null, error: r.message);
    final data = r.data ?? const {};
    final id = '${data['id'] ?? data['ticket_id'] ?? ''}';
    return (ok: true, ticketId: id.isEmpty ? null : id, error: null);
  }

  static Future<({bool ok, List<SupportTicket> tickets, String? error})> getMyTickets() async {
    final r = await ApiService.getMySupportTickets();
    if (!r.isSuccess) return (ok: false, tickets: const <SupportTicket>[], error: r.message);
    final tickets = (r.data ?? const []).map(SupportTicket.fromJson).toList();
    return (ok: true, tickets: tickets, error: null);
  }
}
