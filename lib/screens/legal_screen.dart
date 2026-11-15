import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Pak Live ke kanooni pages — Privacy Policy, Terms & Conditions
/// aur FAQ. Har page asal content ke saath app ke andar hi khulta
/// hai; koi bahari link nahi.
enum LegalKind { privacy, terms, faq }

class LegalScreen extends StatelessWidget {
  final LegalKind kind;
  const LegalScreen({super.key, required this.kind});

  String get _title => switch (kind) {
        LegalKind.privacy => 'Privacy Policy',
        LegalKind.terms => 'Terms & Conditions',
        LegalKind.faq => 'FAQ',
      };

  List<(String, String)> get _sections => switch (kind) {
        LegalKind.privacy => _privacy,
        LegalKind.terms => _terms,
        LegalKind.faq => _faq,
      };

  @override
  Widget build(BuildContext context) {
    var i = 0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(_title, style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
        children: [
          for (final (head, body) in _sections)
            FadeSlideIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(head, style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 7),
                      Text(body, style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.55)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _privacy = <(String, String)>[
  ('What we collect', 'We collect the account details you give us (name, username, mobile number or email), the content you create in the app (rooms, messages, gifts) and basic device information needed to run the service safely.'),
  ('How we use it', 'Your information is used only to run your account, show your content to the people you share it with, process payments you request, prevent abuse and improve the app. We do not sell your personal information.'),
  ('Payments', 'Payments are processed by licensed payment providers (for example JazzCash and EasyPaisa). We never see or store your card numbers, bank credentials or payment PINs.'),
  ('Your choices', 'You can edit your profile, change notification and privacy settings, or sign out at any time from Settings. To ask for your account data or its deletion, contact support from inside the app.'),
  ('Children', 'Pak Live is not for children under 13. Accounts found to belong to under-13 users are removed.'),
  ('Changes', 'If this policy changes in an important way, we will tell you inside the app before the change takes effect.'),
];

const _terms = <(String, String)>[
  ('Your account', 'You are responsible for your account, your password and everything done through your account. Give true information when you register and keep your password secret. One person may not run accounts on behalf of someone else without their permission.'),
  ('Live content rules', 'You may not stream or share illegal, hateful, harassing, sexually explicit or violent content, and you may not use Pak Live for fraud, spam or gambling. Accounts that break these rules can be limited or removed without notice.'),
  ('Coins, gifts and Premium', 'Coins and gifts are digital items inside Pak Live with no value outside the app. Purchases confirmed by the payment provider are final except where the law requires a refund. Premium benefits last for the plan period shown at purchase.'),
  ('Service availability', 'We work hard to keep Pak Live running, but the service is provided "as is" and may be interrupted, changed or discontinued. Streams and recordings are not guaranteed to be stored.'),
  ('Liability', 'To the maximum extent allowed by law, Pak Live, its operators and its developers are not responsible for any loss — including loss of data, money, earnings or business — arising from the use of, or the inability to use, this app, or from the actions of other users. Whatever happens — a data leak or any other damage — the developer is not liable for it.'),
  ('Ending your use', 'You may stop using Pak Live at any time. We may suspend accounts that violate these terms. The rules that by their nature should survive (payments due, liability) stay in force after an account ends.'),
];

const _faq = <(String, String)>[
  ('What is Pak Live?', 'Pak Live is Pakistan\'s live-streaming stage: watch live shows, join audio rooms, chat with hosts, send gifts and go live yourself — video or voice-only.'),
  ('How do I sign in?', 'Use your username, mobile number or email — any one of them — together with your password. You can also sign in with a one-time code sent to your phone or email.'),
  ('How do I go live without a camera?', 'Open Go Live and choose Audio — it is already selected by default. An audio room needs no camera at all: your voice, your title, your audience.'),
  ('Why does recharge say "not available yet"?', 'Payments switch on only when the payment service is fully connected, so real money is never taken by mistake. Until then the app honestly shows the service as unavailable instead of pretending a payment happened.'),
  ('How do coins and diamonds work?', 'You buy coins to send gifts in live rooms. Hosts receive diamonds for the gifts they get, and diamonds can be paid out through the wallet when payouts are active.'),
  ('What is Premium?', 'Premium is a paid membership with a badge, priority entry and extra privileges. It activates only after your payment is confirmed by the provider — never before.'),
  ('I forgot my password. What now?', 'Use the one-time code sign-in with your phone or email, then set a new password from your account settings once you are in.'),
];
