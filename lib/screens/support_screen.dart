import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/security.dart';
import '../services/support_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Support (Batch 12+13 build, 2026-11-29 — Boss, 2026-11-29):
/// the user contacts support from inside the app and the ticket
/// shows up in the admin panel's Support Queue.
///
///   • "New ticket" — category + subject + message -> the server
///     (POST /support/tickets). Success shows the ticket id.
///   • "My tickets" — the user's own tickets (GET
///     /support/tickets/mine), tap one to read the full message.
///   • "Email support" — opens the mail app to the admin's support
///     address (AppConfig.supportEmail, fallback
///     support@mizolive.store).
///
/// Tickets are LIVE (backend audit 2026-11-29: POST
/// /support/tickets -> 201, GET /support/tickets/mine -> 200,
/// admin reply/assign/close verified end-to-end). A failed send
/// shows the server's own error — never a fake "ticket sent".
/// Email support works regardless, once the mailbox is live.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  static Future<void> show(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const SupportScreen()),
    );
  }

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _category = SupportService.categories.first;
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;
  String? _formError;
  bool _sentOk = false;
  String? _sentTicketId;

  bool _ticketsLoading = false;
  bool _ticketsLoaded = false;
  String? _ticketsError;
  List<SupportTicket> _tickets = const [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (_tabs.index == 1 && !_ticketsLoaded && !_ticketsLoading) _loadTickets();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _ticketsLoading = true;
      _ticketsError = null;
    });
    final res = await SupportService.getMyTickets();
    if (!mounted) return;
    setState(() {
      _ticketsLoading = false;
      _ticketsLoaded = true;
      if (res.ok) {
        _tickets = res.tickets;
      } else {
        _ticketsError = res.error ?? 'Could not load your tickets.';
      }
    });
  }

  Future<void> _sendTicket() async {
    if (_sending) return;
    final subject = _subject.text.trim();
    final message = _message.text.trim();
    if (subject.isEmpty || message.isEmpty) {
      setState(() => _formError = 'Please write a subject and a message.');
      return;
    }
    setState(() {
      _sending = true;
      _formError = null;
      _sentOk = false;
      _sentTicketId = null;
    });
    final res = await SupportService.createTicket(
      category: _category,
      subject: subject,
      message: message,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!res.ok) {
      setState(() => _formError = res.error ?? 'Could not send the ticket. Please try again.');
      return;
    }
    setState(() {
      _sentOk = true;
      _sentTicketId = res.ticketId;
      _subject.clear();
      _message.clear();
      _ticketsLoaded = false; // list refreshes next time it opens
    });
  }

  /// Email support — same mailto guard as Settings' Report a
  /// Problem: never launch a malformed address, and say so
  /// honestly when the mail app cannot open.
  Future<void> _emailSupport() async {
    final email = AppConfig.supportEmail.trim().isNotEmpty
        ? AppConfig.supportEmail.trim()
        : SupportService.fallbackSupportEmail;
    final uri = Uri.parse('mailto:$email?subject=Mizo%20Live%20—%20Support');
    if (!SafeLinks.isValidMailto(uri.toString())) {
      if (mounted) showAppSnack(context, 'The support email looks wrong — please tell the admin.');
      return;
    }
    if (!await launchUrl(uri)) {
      if (mounted) showAppSnack(context, 'Could not open the mail app — the support email is $email.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Support', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.textPrimary,
          unselectedLabelColor: AppColors.textMuted,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(text: 'New ticket'),
            Tab(text: 'My tickets'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildFormTab(),
          _buildTicketsTab(),
        ],
      ),
    );
  }

  Widget _buildFormTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!ApiConfig.isConfigured)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'Tickets need the live server — it is not connected yet. Email support below still works.',
                style: ts(13, FontWeight.w600, AppColors.textSecondary, height: 1.45),
              ),
            ),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Tell us what happened', style: ts(15.5, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  'The admin sees your ticket in the Support Queue and replies there.',
                  style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: SupportService.categories
                      .map((c) => DropdownMenuItem<String>(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _subject,
                  decoration: const InputDecoration(labelText: 'Subject', hintText: 'e.g. Coins did not arrive'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _message,
                  maxLines: 5,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Message',
                    hintText: 'Describe the problem — what happened, and when?',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_formError != null) ...[
                  const SizedBox(height: 8),
                  Text(_formError!, style: ts(13, FontWeight.w700, AppColors.rose, height: 1.4)),
                ],
                if (_sentOk) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.pakGreen.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _sentTicketId != null
                          ? 'Ticket sent. Your ticket id is $_sentTicketId — the admin will reply in My tickets.'
                          : 'Ticket sent. The admin will reply in My tickets.',
                      style: ts(13, FontWeight.w700, AppColors.textPrimary, height: 1.45),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                GradientButton(
                  label: 'Send ticket',
                  icon: Icons.send_rounded,
                  loading: _sending,
                  onTap: _sending ? null : _sendTicket,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Pressable(
            onTap: _emailSupport,
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.mail_outline_rounded, size: 19, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text('Email support', style: ts(15, FontWeight.w800, AppColors.textPrimary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTicketsTab() {
    if (_ticketsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_ticketsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_ticketsError!, textAlign: TextAlign.center, style: ts(14, FontWeight.w600, AppColors.textSecondary, height: 1.5)),
              const SizedBox(height: 14),
              GradientButton(label: 'Try again', onTap: _loadTickets),
            ],
          ),
        ),
      );
    }
    if (_tickets.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No tickets yet. Send one from the New ticket tab and it will show up here.',
            textAlign: TextAlign.center,
            style: ts(14, FontWeight.w600, AppColors.textSecondary, height: 1.5),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadTickets,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: _tickets.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final t = _tickets[i];
          return Pressable(
            onTap: () => _showTicketDetail(t),
            child: SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.subject.isEmpty ? '(No subject)' : t.subject,
                          style: ts(14.5, FontWeight.w800, AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _statusChip(t.status),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${t.category}${t.createdAt != null ? ' · ${_formatDate(t.createdAt!)}' : ''}',
                    style: ts(12.5, FontWeight.w600, AppColors.textMuted),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _statusChip(String status) {
    final s = status.toLowerCase();
    final Color color;
    if (s == 'answered' || s == 'resolved') {
      color = AppColors.pakGreen;
    } else if (s == 'closed') {
      color = AppColors.textMuted;
    } else {
      color = AppColors.goldText;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(status, style: ts(11.5, FontWeight.w800, color)),
    );
  }

  String _formatDate(DateTime d) {
    final l = d.toLocal();
    final day = l.day.toString().padLeft(2, '0');
    final month = l.month.toString().padLeft(2, '0');
    return '$day/$month/${l.year}';
  }

  void _showTicketDetail(SupportTicket t) {
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(t.subject.isEmpty ? '(No subject)' : t.subject, style: ts(16, FontWeight.w800, AppColors.textPrimary)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _statusChip(t.status),
              const SizedBox(height: 10),
              Text('${t.category}${t.createdAt != null ? ' · ${_formatDate(t.createdAt!)}' : ''}',
                  style: ts(12.5, FontWeight.w600, AppColors.textMuted)),
              const SizedBox(height: 10),
              Text(t.message.isEmpty ? '(No message)' : t.message,
                  style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(),
            child: Text('Close', style: ts(13.5, FontWeight.w800, AppColors.primary)),
          ),
        ],
      ),
    );
  }
}
