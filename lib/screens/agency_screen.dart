import 'dart:async';

import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Agency (2026-11-29 rewrite): the signed-in user's agency
/// status, joining and creating — all server-backed.
///
///  • My agency: GET /agencies/mine -> {agency, status}
///    (pending / active / rejected) or null.
///  • List: GET /agencies (server list wins; the /config
///    `agencies` list is the fallback when the call fails).
///  • Join: POST /agencies/:id/join (falls back to the deployed
///    POST /agencies/join {agency_id} when the contract route
///    404s) -> 201.
///  • Create: POST /agencies/request {name, description,
///    logo_url?} -> 201 {id, status: 'pending'}.
///
/// Nothing here is faked: a request that the server has not
/// accepted is shown as not sent, and "not in an agency yet"
/// only appears when the server actually said so (mine == null).
class AgencyScreen extends StatefulWidget {
  const AgencyScreen({super.key});

  @override
  State<AgencyScreen> createState() => _AgencyScreenState();
}

class _AgencyScreenState extends State<AgencyScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _logoUrl = TextEditingController();

  List<AgencyInfo> _agencies = List.of(AppConfig.agencies);
  Map<String, dynamic>? _mine;
  bool _mineChecked = false;
  bool _loading = true;
  bool _busyJoin = false;
  bool _busyCreate = false;
  String? _error;
  String? _requestedAgencyId;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _description.dispose();
    _logoUrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final mine = await ApiService.getMyAgency();
    final list = await ApiService.getAgencies();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (mine.isSuccess) {
        _mine = mine.data;
        _mineChecked = true;
      } else if (mine.isNotFound) {
        // The route is not deployed yet — do not claim the user
        // has no agency; the check itself is unavailable.
        _mineChecked = false;
      } else {
        _error = mine.message;
      }
      if (list.isSuccess && list.data != null && list.data!.isNotEmpty) {
        _agencies = list.data!;
      }
    });
  }

  String get _mineStatus {
    final s = '${_mine?['status'] ?? ''}'.trim().toLowerCase();
    return s;
  }

  String get _mineAgencyName {
    final a = _mine?['agency'];
    if (a is Map) return '${a['name'] ?? ''}';
    return '${_mine?['agency_name'] ?? ''}';
  }

  bool get _inAgency => _mine != null && (_mineStatus == 'active' || _mineStatus == 'approved');

  Future<void> _join(AgencyInfo agency) async {
    if (_busyJoin) return;
    setState(() => _busyJoin = true);
    final r = await ApiService.joinAgency(agency.id);
    if (!mounted) return;
    setState(() => _busyJoin = false);
    if (r.isError || r.isUnavailable) {
      showAppSnack(context, r.message);
      return;
    }
    final status = '${r.data?['status'] ?? ''}'.toLowerCase();
    setState(() => _requestedAgencyId = agency.id);
    if (status == 'pending') {
      showAppSnack(context, 'Join request sent to ${agency.name} — they will review it.');
    } else {
      showAppSnack(context, 'You joined ${agency.name}.');
    }
    unawaited(_load());
  }

  Future<void> _joinByCode() async {
    final code = _code.text.trim();
    if (code.length < 3) {
      showAppSnack(context, 'Please enter the agency code or ID you were given.');
      return;
    }
    final match = _agencies.where((a) => a.code.toUpperCase() == code.toUpperCase() || a.id == code).toList();
    if (match.isEmpty) {
      showAppSnack(context, 'No agency with code "$code" — check the code and try again.');
      return;
    }
    await _join(match.first);
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final description = _description.text.trim();
    if (name.length < 3) {
      showAppSnack(context, 'Please enter an agency name (at least 3 characters).');
      return;
    }
    if (description.length < 10) {
      showAppSnack(context, 'Please describe your agency (at least 10 characters).');
      return;
    }
    setState(() => _busyCreate = true);
    final r = await ApiService.requestAgency(name: name, description: description, logoUrl: _logoUrl.text.trim().isEmpty ? null : _logoUrl.text.trim());
    if (!mounted) return;
    setState(() => _busyCreate = false);
    if (r.isError || r.isUnavailable) {
      showAppSnack(context, r.message);
      return;
    }
    _name.clear();
    _description.clear();
    _logoUrl.clear();
    showAppSnack(context, 'Agency request sent — the admin will review it. Request ID: ${r.data?['id'] ?? ''}');
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('My Agency', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'Refresh', onPressed: _loading ? null : () => unawaited(_load())),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeSlideIn(
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.groups_outlined, size: 24, color: AppColors.premiumInk),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _loading
                                      ? 'Checking your agency…'
                                      : _inAgency
                                          ? 'You are in ${_mineAgencyName.isEmpty ? 'an agency' : _mineAgencyName}'
                                          : _mine != null && _mineStatus == 'pending'
                                              ? 'Agency request pending'
                                              : _mine != null && _mineStatus == 'rejected'
                                                  ? 'Agency request was not approved'
                                                  : !_mineChecked
                                                      ? 'Agency status is not available yet'
                                                      : 'You are not in an agency yet',
                                  style: ts(15.5, FontWeight.w900, AppColors.textPrimary),
                                ),
                                const SizedBox(height: 2),
                                Text('${s.userName} • ${s.userHandle}', style: ts(12, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          if (_mine != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: _inAgency
                                    ? const Color(0xFFE7F9EF)
                                    : _mineStatus == 'pending'
                                        ? AppColors.goldTint
                                        : AppColors.rose.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _mineStatus.toUpperCase(),
                                style: ts(10.5, FontWeight.w900, _inAgency ? const Color(0xFF16A34A) : _mineStatus == 'pending' ? AppColors.goldText : AppColors.rose),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        !_mineChecked
                            ? 'The server could not confirm your agency yet — pull down to refresh. You can still join or create below.'
                            : 'Agencies support their hosts with training, schedules and salary plans. Join with the code your agency gave you — never pay anyone to join an agency.',
                        style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(_error!, style: ts(12, FontWeight.w600, AppColors.rose, height: 1.4)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const FadeSlideIn(index: 1, child: SectionHeader(title: 'Agencies')),
              const SizedBox(height: 10),
              if (_loading && _agencies.isEmpty)
                const FadeSlideIn(index: 2, child: SurfaceCard(child: Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 12), child: CircularProgressIndicator()))))
              else if (_agencies.isEmpty)
                FadeSlideIn(
                  index: 2,
                  child: SurfaceCard(
                    child: Text('No agencies listed yet — ask your agency for its code and join below.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                  ),
                )
              else
                for (final a in _agencies) ...[
                  FadeSlideIn(
                    index: 2,
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
                                child: Icon(Icons.groups_rounded, size: 22, color: AppColors.primaryText),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(a.name, style: ts(14.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    if (a.owner.isNotEmpty) Text('Owner: ${a.owner}', style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(8)),
                                child: Text(a.code, style: ts(11, FontWeight.w900, AppColors.primaryText)),
                              ),
                            ],
                          ),
                          if (a.whatsapp.isNotEmpty) ...[
                            const SizedBox(height: 9),
                            Row(
                              children: [
                                Icon(Icons.chat_outlined, size: 15, color: AppColors.textMuted),
                                const SizedBox(width: 6),
                                Expanded(child: Text('WhatsApp: ${a.whatsapp}', style: ts(12, FontWeight.w600, AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ],
                          const SizedBox(height: 11),
                          GradientButton(
                            label: _requestedAgencyId == a.id
                                ? 'Request sent'
                                : _inAgency
                                    ? 'You are in an agency'
                                    : 'Apply to join ${a.name}',
                            icon: Icons.send_rounded,
                            height: 44,
                            loading: _busyJoin,
                            onTap: (_busyJoin || _requestedAgencyId == a.id || _inAgency) ? null : () => unawaited(_join(a)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 18),
              const FadeSlideIn(index: 1, child: SectionHeader(title: 'Join an agency')),
              const SizedBox(height: 10),
              FadeSlideIn(
                index: 2,
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _code,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Agency code or ID',
                          hintText: 'e.g. PK-2041',
                          prefixIcon: Icon(Icons.badge_outlined, size: 20),
                        ),
                      ),
                      const SizedBox(height: 14),
                      GradientButton(
                        label: 'Apply to join',
                        icon: Icons.send_rounded,
                        loading: _busyJoin,
                        onTap: _busyJoin ? null : _joinByCode,
                      ),
                      const SizedBox(height: 10),
                      Text('Your request goes to the server — the agency reviews it there, not on this device.', style: ts(11.5, FontWeight.w600, AppColors.textMuted, height: 1.4)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const FadeSlideIn(index: 3, child: SectionHeader(title: 'Create an agency')),
              const SizedBox(height: 10),
              FadeSlideIn(
                index: 4,
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Run your own agency: recruit hosts, set schedules and manage salaries from the admin panel. Your request goes to the admin for review.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Agency name', hintText: 'e.g. Star Hosts PK', prefixIcon: Icon(Icons.business_outlined, size: 20)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _description,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Description', hintText: 'What does your agency do for its hosts?', prefixIcon: Icon(Icons.description_outlined, size: 20)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _logoUrl,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(labelText: 'Logo URL (optional)', hintText: 'https://…', prefixIcon: Icon(Icons.image_outlined, size: 20)),
                      ),
                      const SizedBox(height: 16),
                      GradientButton(
                        label: 'Create an agency',
                        icon: Icons.add_business_outlined,
                        loading: _busyCreate,
                        onTap: _busyCreate ? null : _create,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
