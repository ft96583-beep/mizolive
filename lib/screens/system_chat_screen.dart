import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../widgets/common.dart';

/// The pinned Mizo Live Team conversation: the welcome message and
/// the how-to-use instructions every new account receives. It is
/// an official one-way channel — read-only by design.
class SystemChatScreen extends StatelessWidget {
  const SystemChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        titleSpacing: 0,
        title: Row(
          children: [
            const AvatarCircle(host: teamHost, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(teamHost.name, style: ts(15.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 5),
                      const VerifiedTick(size: 15),
                    ],
                  ),
                  Text('Official • Welcome & instructions', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              itemCount: welcomeMessages.length,
              itemBuilder: (context, i) => FadeSlideIn(
                index: i,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 9),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                        bottomLeft: Radius.circular(5),
                        bottomRight: Radius.circular(18),
                      ),
                      border: Border.all(color: AppColors.border),
                      boxShadow: AppShadows.card,
                    ),
                    child: Text(welcomeMessages[i], style: ts(13.5, FontWeight.w500, AppColors.textPrimary, height: 1.45)),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
            decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
            child: SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Official Mizo Live channel — announcements only, replies are off.',
                      style: ts(11.5, FontWeight.w600, AppColors.textMuted),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
