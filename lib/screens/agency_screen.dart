import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Agency (video issue #23): the signed-in user's agency status
/// and joining. Agencies are managed by the admin; joining sends
/// a request that the agency reviews once the service is
/// connected. Nothing here invents membership.
class AgencyScreen extends StatefulWidget {
  const AgencyScreen({super.key});

  @override
  State<AgencyScreen> createState() => _AgencyScreenState();
}

class _AgencyScreenState extends State<AgencyScreen> {
  final _code = TextEditingController();
  bool _applied = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _apply() {
    final code = _code.text.trim();
    if (code.length < 3) {
      showAppSnack(context, 'Please enter the agency code or ID you were given.');
      return;
    }
    setState(() => _applied = true);
    showAppSnack(context, 'Request sent to agency "$code" — they will review it.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('My Agency', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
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
                              Text('You are not in an agency yet', style: ts(15.5, FontWeight.w900, AppColors.textPrimary)),
                              const SizedBox(height: 2),
                              Text('${s.userName} • ${s.userHandle}', style: ts(12, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('Agencies support their hosts with training, schedules and salary plans. Join with the code your agency gave you — never pay anyone to join an agency.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            // ---- Agencies (Batch 3 — video): the admin-managed
            // list, on top. Each agency shows its name, owner,
            // WhatsApp number and unique code; Apply joins with
            // that code. Empty = the admin has not listed any yet.
            const FadeSlideIn(index: 1, child: SectionHeader(title: 'Agencies')),
            const SizedBox(height: 10),
            if (AppConfig.agencies.isEmpty)
              FadeSlideIn(
                index: 2,
                child: SurfaceCard(
                  child: Text('No agencies listed yet — ask your agency for its code and join below.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                ),
              )
            else
              for (final a in AppConfig.agencies) ...[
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
                          label: _applied ? 'Request sent' : 'Apply to join ${a.name}',
                          icon: Icons.send_rounded,
                          height: 44,
                          onTap: _applied
                              ? null
                              : () {
                                  _code.text = a.code;
                                  _apply();
                                },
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
                      label: _applied ? 'Request sent' : 'Apply to join',
                      icon: Icons.send_rounded,
                      onTap: _applied ? null : _apply,
                    ),
                    if (_applied) ...[
                      const SizedBox(height: 10),
                      Text('Your request is saved on this device. The agency reviews it once the service is connected.', style: ts(11.5, FontWeight.w600, AppColors.textMuted, height: 1.4)),
                    ],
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Run your own agency: recruit hosts, set schedules and manage salaries from the admin panel.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                    const SizedBox(height: 12),
                    Pressable(
                      onTap: () => showAppSnack(context, 'Agency creation will be available when the service is connected.'),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(23), border: Border.all(color: AppColors.border)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_business_outlined, size: 19, color: AppColors.primaryText),
                            const SizedBox(width: 8),
                            Text('Create an agency', style: ts(13.5, FontWeight.w800, AppColors.primaryText)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
