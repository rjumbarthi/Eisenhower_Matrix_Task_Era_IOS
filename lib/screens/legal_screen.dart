import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/kaal_settings.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../widgets/add_back_button.dart';
import '../widgets/kaal_top_bar.dart';
import '../widgets/wallpaper_background.dart';

enum LegalTab { terms, privacy, copyright, support, deletion, dataInfo }

class LegalScreen extends ConsumerStatefulWidget {
  /// Which legal document to show.
  final LegalTab tab;
  const LegalScreen({super.key, this.tab = LegalTab.terms});

  @override
  ConsumerState<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends ConsumerState<LegalScreen> {
  @override
  Widget build(BuildContext context) {
    final colors    = KaalTheme.of(context).colors;
    final safeBot   = MediaQuery.of(context).padding.bottom;
    final wallpaper = ref.watch(kaalSettingsProvider).wallpaper;
    final tab = widget.tab;

    return Stack(children: [
      Positioned.fill(child: WallpaperBackground(wallpaper: wallpaper)),
      Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KaalTopBar(
            title: switch (tab) {
              LegalTab.terms     => 'Terms of Service',
              LegalTab.privacy   => 'Privacy Policy',
              LegalTab.copyright => 'Copyright & Licenses',
              LegalTab.support   => 'Support & Help',
              LegalTab.deletion  => 'Account & Data Deletion',
              LegalTab.dataInfo  => 'Data, Permissions & Ads',
            },
            leading: AddBackButton(onTap: () => Navigator.of(context).pop()),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, safeBot + 32),
              child: switch (tab) {
                LegalTab.terms     => _TermsContent(colors: colors),
                LegalTab.privacy   => _PrivacyContent(colors: colors),
                LegalTab.copyright => _CopyrightContent(colors: colors),
                LegalTab.support   => _SupportContent(colors: colors),
                LegalTab.deletion  => _DeletionContent(colors: colors),
                LegalTab.dataInfo  => _DataInfoContent(colors: colors),
              },
            ),
          ),
        ]),
      ),
    ]);
  }
}

// ── Shared text styles ─────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final String body;
  final KaalColors colors;
  const _Section({required this.title, required this.body, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                fontWeight: FontWeight.w700, color: colors.ink, height: 1.5)),
        const SizedBox(height: 4),
        Text(body,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                color: colors.ink2, height: 1.75)),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  final KaalColors colors;
  const _Header({required this.text, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 19,
                fontWeight: FontWeight.w700, color: colors.ink, height: 1.3)),
        const SizedBox(height: 4),
        Divider(color: colors.bdr, thickness: 0.5),
      ]),
    );
  }
}

// ── Terms of Service ──────────────────────────────────────────────────────────

class _TermsContent extends StatelessWidget {
  final KaalColors colors;
  const _TermsContent({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Header(text: 'TaskEra — Terms of Service', colors: colors),
      Text('Effective date: June 19, 2026  ·  Version 1.0',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
              color: colors.ink3, height: 1.5)),
      const SizedBox(height: 16),

      _Section(
        title: '1. Acceptance of Terms',
        body: 'By downloading, installing, or using the TaskEra application (the "App"), you agree to be bound by these Terms of Service ("Terms"). If you do not agree, do not use the App. These Terms constitute a legally binding agreement between you and TaskEra ("Company", "we", "us", or "our").',
        colors: colors,
      ),

      _Section(
        title: '2. Eligibility',
        body: 'You must be at least 13 years of age to use this App. By creating an account or using the App, you represent that you meet this requirement. If you are under 18, you represent that your parent or legal guardian has reviewed and agreed to these Terms on your behalf.',
        colors: colors,
      ),

      _Section(
        title: '3. Account Registration',
        body: 'You may create an account using your email address or third-party sign-in (Google, Apple, Microsoft). You are responsible for maintaining the confidentiality of your credentials and for all activity under your account. Notify us immediately of any unauthorized use at taskera_support@port443.llc.',
        colors: colors,
      ),

      _Section(
        title: '4. Subscriptions & In-App Purchases',
        body: 'TaskEra offers a free tier and a premium subscription ("TaskEra Pro"), billed through the Apple App Store or Google Play Store. Prices are displayed at checkout. Subscriptions automatically renew unless auto-renew is turned off at least 24 hours before the end of the current period; your account is charged within 24 hours prior to renewal. You can manage or cancel anytime in your device\'s App Store or Play Store account settings. No refunds are issued for unused portions of a period unless required by applicable law.',
        colors: colors,
      ),

      _Section(
        title: '5. Free Trial',
        body: 'Where offered, a free trial of TaskEra Pro automatically converts to a paid subscription at the end of the trial unless cancelled beforehand. You will not be charged during the trial period.',
        colors: colors,
      ),

      _Section(
        title: '6. Restore Purchase',
        body: 'To restore a previous TaskEra Pro purchase on a new device, go to Profile → Edit profile → Restore purchase. Restore is only available for purchases made through the same App Store or Play Store account.',
        colors: colors,
      ),

      _Section(
        title: '7. License',
        body: 'Subject to these Terms, we grant you a limited, non-exclusive, non-transferable, revocable license to use the App for your personal, non-commercial purposes. You may not copy, modify, distribute, sell, or lease any part of the App, nor reverse engineer or attempt to extract its source code.',
        colors: colors,
      ),

      _Section(
        title: '8. User Content',
        body: 'You retain ownership of all tasks, notes, goals, and other content you create ("User Content"). By using the App, you grant us a limited license to process and store your User Content solely to provide the App\'s features. We claim no ownership over your User Content.',
        colors: colors,
      ),

      _Section(
        title: '9. Prohibited Conduct',
        body: 'You agree not to:\n'
            '• Use the App for any unlawful purpose.\n'
            '• Attempt to gain unauthorized access to any portion of the App or its systems.\n'
            '• Transmit any viruses, malware, or other harmful code.\n'
            '• Impersonate any person or entity.\n'
            '• Use automated means to scrape or collect data from the App.\n'
            '• Violate any applicable local, state, national, or international law.',
        colors: colors,
      ),

      _Section(
        title: '10. Termination',
        body: 'We may suspend or terminate your access at any time, with or without notice, for conduct that we believe violates these Terms or harms other users, us, or third parties. You may delete your account at any time in Profile → Edit profile → Delete account.',
        colors: colors,
      ),

      _Section(
        title: '11. Disclaimer of Warranties',
        body: 'THE APP IS PROVIDED "AS IS" AND "AS AVAILABLE" WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO IMPLIED WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, AND NON-INFRINGEMENT. WE DO NOT WARRANT THAT THE APP WILL BE UNINTERRUPTED, ERROR-FREE, OR FREE OF VIRUSES.',
        colors: colors,
      ),

      _Section(
        title: '12. Limitation of Liability',
        body: 'TO THE MAXIMUM EXTENT PERMITTED BY APPLICABLE LAW, IN NO EVENT SHALL TASKERA OR ITS OFFICERS, DIRECTORS, EMPLOYEES, OR AGENTS BE LIABLE FOR ANY INDIRECT, INCIDENTAL, SPECIAL, CONSEQUENTIAL, OR PUNITIVE DAMAGES ARISING OUT OF OR RELATED TO YOUR USE OF THE APP, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGES. OUR TOTAL LIABILITY SHALL NOT EXCEED THE AMOUNT YOU PAID US IN THE 12 MONTHS PRECEDING THE CLAIM.',
        colors: colors,
      ),

      _Section(
        title: '13. Governing Law',
        body: 'These Terms are governed by the laws of the State of Maryland, USA, without regard to its conflict of law provisions. Any disputes shall be subject to the exclusive jurisdiction of the courts located in Maryland, USA.',
        colors: colors,
      ),

      _Section(
        title: '14. Changes to Terms',
        body: 'We may update these Terms from time to time and will notify you of material changes via in-app notification or email. Continued use of the App after changes constitutes acceptance of the new Terms.',
        colors: colors,
      ),

      _Section(
        title: 'Google Services (Calendar & Gmail)',
        body: 'TaskEra offers optional features that connect your Google account. With your permission, TaskEra uses read-only access to your Google Calendar (calendar.events.readonly) to display your events, and to your Gmail (gmail.readonly) so you can review unread emails and turn them into tasks or notes. TaskEra never creates, edits, deletes, sends, or labels your Calendar or Gmail data. TaskEra\'s AI features never access your Gmail or Calendar — email and calendar data are processed only on your device, never sent to any AI service. TaskEra\'s use of Google user data follows the Google API Services User Data Policy, including the Limited Use requirements. You can disconnect Google access at any time in Settings → Integrations. See our Privacy Policy for details.',
        colors: colors,
      ),

      _Section(
        title: '15. Contact',
        body: 'Questions about these Terms? Contact taskera_support@port443.llc.',
        colors: colors,
      ),
    ]);
  }
}

// ── Privacy Policy ────────────────────────────────────────────────────────────

class _PrivacyContent extends StatelessWidget {
  final KaalColors colors;
  const _PrivacyContent({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Header(text: 'TaskEra — Privacy Policy', colors: colors),
      Text('Effective date: June 19, 2026  ·  Version 1.0',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
              color: colors.ink3, height: 1.5)),
      const SizedBox(height: 16),

      _Section(
        title: '1. Introduction',
        body: 'TaskEra ("we", "us", or "our") is committed to protecting your privacy. This Privacy Policy explains how we collect, use, disclose, and safeguard your information when you use the TaskEra application (the "App"). Please read this policy carefully. If you disagree with its terms, please discontinue use of the App.',
        colors: colors,
      ),

      _Section(
        title: '2. Information We Collect',
        body: 'We collect the following categories of information:\n\n'
            'Account information. When you create an account, we collect your email address and display name. If you sign in with Google, Apple, or Microsoft, we receive the basic profile information you authorize.\n\n'
            'App data. Tasks, habits, goals, notes, calendar events, and other content you create in the App.\n\n'
            'Profile photo (optional). If you choose an avatar photo, it is selected through your device\'s system photo picker and stored on your device; it is uploaded only as part of your synced profile if sync is enabled.\n\n'
            'Usage & device data. Aggregated or anonymized information about how you interact with the App, plus device type, OS version, and crash logs, used to fix bugs and improve the App.\n\n'
            'Payment information. We do not collect or store your payment card details. All purchases are processed by the Apple App Store or Google Play Store under their respective privacy policies.',
        colors: colors,
      ),

      _Section(
        title: '3. Google User Data & Limited Use',
        body: 'If you choose to connect your Google account, TaskEra requests read-only access to:\n'
            '• your Google Calendar (calendar.events.readonly) so it can display your events alongside your plan; and\n'
            '• your Gmail (gmail.readonly) so you can review your unread emails inside TaskEra and turn important ones into tasks or notes.\n\n'
            'TaskEra does not create, edit, delete, send, or label any Google Calendar or Gmail data. Your Gmail messages are processed on your device to power the in-app inbox and are shown only to you; we do not store your email content on our servers — only the tasks or notes you choose to create are saved.\n\n'
            'TaskEra\'s AI features never access your Gmail or Google Calendar. Email and calendar data are processed only on your device using simple keyword rules — they are never sent to any AI or machine-learning service.\n\n'
            'TaskEra\'s use and transfer of information received from Google APIs to any other app will adhere to the Google API Services User Data Policy, including the Limited Use requirements. Specifically, Google user data is used only to provide and improve the features you requested; it is not sold, not used for advertising, and not used to train generalized AI/ML models. We do not transfer this data to third parties except as necessary to provide the App, for security, or to comply with applicable law. You can disconnect Google access at any time in the App, which revokes the stored token.',
        colors: colors,
      ),

      _Section(
        title: '4. How We Use Your Information',
        body: '• Provide, maintain, and improve the App.\n'
            '• Sync your data across your devices.\n'
            '• Send service-related notifications, such as reminders you set.\n'
            '• Respond to your support requests.\n'
            '• Detect and prevent fraud, abuse, and security issues.\n'
            '• Comply with legal obligations.\n\n'
            'We do not use your App data (tasks, notes, habits) or Google user data for advertising, and we do not sell it to third parties.',
        colors: colors,
      ),

      _Section(
        title: '5. Data Storage & Security',
        body: 'Your data is stored locally on your device and, when sync is enabled, on secured cloud servers (Supabase). We use industry-standard encryption (TLS in transit, encryption at rest). Access tokens for connected accounts are kept in your device\'s encrypted secure storage. No method of transmission over the internet is 100% secure, and we cannot guarantee absolute security.',
        colors: colors,
      ),

      _Section(
        title: '6. Third-Party Services',
        body: 'The App relies on the following third-party services, each with its own privacy policy:\n'
            '• Supabase — cloud database and authentication.\n'
            '• Google Sign-In / Google APIs — if you connect Google Calendar.\n'
            '• Apple Sign-In — if you sign in with Apple.\n'
            '• Microsoft Authentication — if you sign in with Microsoft.\n\n'
            'We encourage you to review the privacy policies of these services. We are not responsible for their data practices.',
        colors: colors,
      ),

      _Section(
        title: '7. Data Sharing',
        body: 'We do not sell, trade, or rent your personal information. We may share information with:\n'
            '• Service providers who help us operate the App (e.g., cloud hosting), bound by confidentiality obligations.\n'
            '• Law enforcement or government authorities when required by applicable law.\n'
            '• A successor entity in a merger, acquisition, or sale of assets, with prior notice to you.',
        colors: colors,
      ),

      _Section(
        title: '8. Your Rights & Choices',
        body: '• Access — request a copy of the data we hold about you.\n'
            '• Correction — request correction of inaccurate data.\n'
            '• Deletion — delete your account and associated data in Profile → Edit profile. Data is deleted or anonymized within 30 days.\n'
            '• Portability — request an export of your data.\n'
            '• Disconnect — revoke any connected account (e.g., Google) in the App at any time.\n\n'
            'To exercise these rights, contact taskera_support@port443.llc.',
        colors: colors,
      ),

      _Section(
        title: '9. GDPR (European Users)',
        body: 'If you are in the European Economic Area, our lawful bases for processing are contract performance (to provide the features you requested), legitimate interests (to improve the App and prevent fraud), and consent (for optional features such as analytics). You may lodge a complaint with your local data protection authority.',
        colors: colors,
      ),

      _Section(
        title: '10. CCPA (California Users)',
        body: 'California residents have the right to know what personal information we collect, to delete it, and to opt out of its sale. We do not sell personal information. To submit a request, contact taskera_support@port443.llc.',
        colors: colors,
      ),

      _Section(
        title: '11. Children\'s Privacy',
        body: 'The App is not directed at children under 13, and we do not knowingly collect personal information from them. If you believe a child under 13 has provided us information, contact taskera_support@port443.llc and we will delete it.',
        colors: colors,
      ),

      _Section(
        title: '12. Data Retention',
        body: 'We retain your data for as long as your account is active or as needed to provide the App. If you delete your account, we delete or anonymize your personal data within 30 days, except where retention is required for legal or compliance purposes.',
        colors: colors,
      ),

      _Section(
        title: '13. Changes to This Policy',
        body: 'We may update this Privacy Policy periodically and will notify you of material changes via in-app notification or email before they take effect. The "Effective date" above indicates when the policy was last revised.',
        colors: colors,
      ),

      _Section(
        title: '14. Contact Us',
        body: 'For questions, concerns, or requests regarding this Privacy Policy, contact:\n\ntaskera_support@port443.llc\n\nTaskEra · Maryland, USA',
        colors: colors,
      ),
    ]);
  }
}

// ── Copyright & Licenses ──────────────────────────────────────────────────────

class _CopyrightContent extends StatelessWidget {
  final KaalColors colors;
  const _CopyrightContent({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Header(text: 'TaskEra — Copyright & Licenses', colors: colors),
      Text('Effective date: June 19, 2026  ·  Version 1.0',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
              color: colors.ink3, height: 1.5)),
      const SizedBox(height: 16),

      _Section(
        title: '1. Copyright',
        body: '© 2026 Port443 LLC. All rights reserved.\n\n'
            'The TaskEra application, including its source code, design, user interface, graphics, '
            'layout, text, and all other content (collectively, the "Materials"), is the '
            'exclusive property of Port443 LLC and is protected by copyright, trade dress, and '
            'other intellectual property laws of India and other jurisdictions.',
        colors: colors,
      ),

      _Section(
        title: '2. Trademarks',
        body: 'TaskEra™, the TaskEra logo, and "Execution OS for high performers" are trademarks of '
            'Port443 LLC. You may not use these marks without our prior written permission. All '
            'other product and company names mentioned in the App may be trademarks of their '
            'respective owners.',
        colors: colors,
      ),

      _Section(
        title: '3. Restrictions',
        body: 'Except as expressly permitted by these terms or by applicable law, you may not '
            'copy, reproduce, modify, adapt, translate, distribute, publicly display, sell, '
            'lease, reverse engineer, decompile, or create derivative works from any part of the '
            'Materials without the prior written consent of Port443 LLC.',
        colors: colors,
      ),

      _Section(
        title: '4. Open-Source Software',
        body: 'TaskEra is built with the Flutter framework and incorporates open-source software '
            'components, each provided under its own license. We gratefully acknowledge their '
            'authors. Key components include:\n\n'
            '• Flutter & Dart SDK — © Google LLC, BSD-3-Clause License.\n'
            '• Riverpod, go_router — MIT License.\n'
            '• Drift (SQLite ORM) — MIT License.\n'
            '• supabase_flutter — MIT License.\n'
            '• shared_preferences, url_launcher, image_picker, flutter_local_notifications, '
            'home_widget, in_app_purchase, window_manager — BSD-3-Clause / MIT Licenses.\n\n'
            'Copies of these licenses are available from each project\'s repository. A complete, '
            'machine-generated list of bundled packages and their licenses is available via the '
            'system "Licenses" page (Settings → About on supported platforms).',
        colors: colors,
      ),

      _Section(
        title: '5. Fonts',
        body: 'TaskEra uses the following typefaces under the SIL Open Font License, Version 1.1:\n\n'
            '• Inter — © The Inter Project Authors (Rasmus Andersson).\n'
            '• Fraunces — © The Fraunces Project Authors (Undercase Type).\n\n'
            'The SIL Open Font License permits use, study, modification, and redistribution of '
            'these fonts. The full license text is available at https://openfontlicense.org.',
        colors: colors,
      ),

      _Section(
        title: '6. Third-Party Notices',
        body: 'Wallpaper imagery bundled with the App is either originally created by Port443 LLC '
            'or licensed for redistribution. AI features are powered by third-party providers '
            '(Anthropic, OpenAI) under their respective terms; content you submit to those '
            'features is processed by the selected provider.',
        colors: colors,
      ),

      _Section(
        title: '7. DMCA & Infringement',
        body: 'We respect the intellectual property rights of others. If you believe that '
            'material available in the App infringes your copyright, please send a notice with '
            'sufficient detail to identify the work and the alleged infringement to '
            'taskera_support@port443.llc, and we will respond promptly.',
        colors: colors,
      ),

      _Section(
        title: '8. Contact',
        body: 'For copyright, licensing, or permission requests, contact:\n\n'
            'taskera_support@port443.llc\n\n'
            'TaskEra — a product of Port443 LLC\nMaryland, USA',
        colors: colors,
      ),
    ]);
  }
}

// ── Support & Help ────────────────────────────────────────────────────────────

class _SupportContent extends StatelessWidget {
  final KaalColors colors;
  const _SupportContent({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Header(text: 'Support & Help', colors: colors),
      Text('Questions, bugs, feature requests or account help — we\'re glad to help.',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
              color: colors.ink3, height: 1.5)),
      const SizedBox(height: 16),

      _Section(
        title: 'Contact',
        body: 'Email taskera_support@port443.llc. We aim to reply within 2–3 business days. '
            'You can also report a bug or request a feature from inside the app: '
            'Settings → About & Legal → Report a bug · Request a feature.',
        colors: colors,
      ),

      _Section(
        title: 'Do I need an account?',
        body: 'No. TaskEra works fully offline on your device. Sign in only if you want your '
            'data to sync securely across your devices.',
        colors: colors,
      ),

      _Section(
        title: 'How do I connect Google Calendar?',
        body: 'In the Calendar tab, choose Connections → Google Calendar and sign in with '
            'Google. TaskEra uses a read-only scope — it can display your events but never '
            'creates, edits or deletes them.',
        colors: colors,
      ),

      _Section(
        title: 'How do I restore a purchase?',
        body: 'Go to Profile → Edit profile → Restore purchase. Purchases restore only for the '
            'same App Store or Google Play account they were made on.',
        colors: colors,
      ),

      _Section(
        title: 'How do I delete my account and data?',
        body: 'In the app: Profile → Edit profile → Delete account. You can also request '
            'deletion by email — see "Account & Data Deletion".',
        colors: colors,
      ),

      _Section(
        title: 'Notifications, reminders & alarms aren\'t firing',
        body: 'Make sure notifications are allowed for TaskEra in your device settings, and '
            'that "Alarms & reminders" (exact alarms) is permitted on Android 13+. '
            'Battery-saver or "restricted" app settings can also delay scheduled alarms.',
        colors: colors,
      ),

      _Section(
        title: 'See also',
        body: 'The Privacy Policy and Terms of Service, under Settings → About & Legal.',
        colors: colors,
      ),
    ]);
  }
}

// ── Account & Data Deletion ───────────────────────────────────────────────────

class _DeletionContent extends StatelessWidget {
  final KaalColors colors;
  const _DeletionContent({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Header(text: 'Account & Data Deletion', colors: colors),
      Text('Developer: TaskEra · App: TaskEra — Focus & Task Planner',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
              color: colors.ink3, height: 1.5)),
      const SizedBox(height: 16),
      Text('You can delete your TaskEra account and all associated data at any time, either '
              'inside the app or by request.',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
              color: colors.ink2, height: 1.75)),
      const SizedBox(height: 16),

      _Section(
        title: 'Option 1 — Delete in the app (instant)',
        body: 'Open TaskEra and go to Profile → Edit profile → Delete account. This '
            'permanently removes your account and your synced data.',
        colors: colors,
      ),

      _Section(
        title: 'Option 2 — Request by email',
        body: 'If you can\'t access the app, email taskera_support@port443.llc from the '
            'address associated with your account, with the subject "Delete my account". '
            'We verify ownership and complete the deletion within 30 days.',
        colors: colors,
      ),

      _Section(
        title: 'Using the app without an account',
        body: 'TaskEra can be used fully offline with no account. If you never signed in, no '
            'data leaves your device — uninstalling the app removes everything locally.',
        colors: colors,
      ),

      _Section(
        title: 'What gets deleted',
        body: '• Your account and profile (email, display name).\n'
            '• All synced content: tasks, habits, goals, notes, calendar entries and focus '
            'history.\n'
            '• Connected-account tokens (e.g. Google) and app preferences.',
        colors: colors,
      ),

      _Section(
        title: 'What may be retained',
        body: '• Local device data is removed when you uninstall the app or delete your '
            'account in-app.\n'
            '• We do not store your payment details — purchases are handled by Apple App '
            'Store / Google Play.\n'
            '• Limited records may be kept only where required by law (e.g. tax/transaction '
            'records), and anonymized backups are purged on our normal rotation. All personal '
            'data is deleted or anonymized within 30 days.',
        colors: colors,
      ),

      _Section(
        title: 'Questions',
        body: 'For more detail see the Privacy Policy. Questions? Visit Support, or contact:\n\n'
            'taskera_support@port443.llc\n\n'
            'TaskEra · Maryland, USA',
        colors: colors,
      ),
    ]);
  }
}

// ── Data, Permissions & Ads (plain-language summary) ──────────────────────────

class _DataInfoContent extends StatelessWidget {
  final KaalColors colors;
  const _DataInfoContent({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Header(text: 'Data, Permissions & Ads', colors: colors),
      Text('A plain-language summary. The full detail is in the Privacy Policy.',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
              color: colors.ink3, height: 1.5)),
      const SizedBox(height: 16),

      _Section(
        title: 'What data we collect',
        body: '• Email address — to create and secure your account.\n'
            '• Your content — tasks, habits, goals, notes, and calendar events you create '
            '(synced to your account when you\'re signed in).\n'
            '• Purchase status — whether you have TaskEra Pro, to unlock paid features.\n'
            '• Usage analytics — install and app opens, which screens you visit, actions such as '
            'finishing setup, creating a task or habit, opening a notification or starting a '
            'purchase, your app settings choices, your device platform, model and OS version and your approximate '
            'location (country and city, from your IP address). Never the text of your tasks, '
            'notes or other content. Before sign-in this uses a random per-install ID; once you '
            'sign in it is linked to your account ID (not your name or email). Processed by '
            'PostHog, to improve the app. You can turn it off in '
            'Settings → About & Legal → "Share usage analytics".\n'
            '• Sign-in security — for each device and network you use while signed in: IP '
            'address, country, device model, OS version, mobile carrier (Android), Wi-Fi or mobile data, a random '
            'install ID and times. Kept up to 12 months to detect fraud and abuse.\n\n'
            'We do not sell your data. Your content is never used for advertising.',
        colors: colors,
      ),

      _Section(
        title: 'Permissions we use & why',
        body: '• Notifications — to deliver the reminders and alarms you set.\n'
            '• Exact alarms (Android) — so time-critical task/habit reminders fire at the '
            'precise minute you chose.\n'
            '• Full-screen alarm (Android) — to show alarm-style reminders you explicitly set.\n'
            '• Run after restart — to re-arm your scheduled reminders after the device reboots.\n'
            '• Photos / camera (optional) — only if you choose a profile photo.\n\n'
            'Each permission is used only for the feature described and nothing else.',
        colors: colors,
      ),

      _Section(
        title: 'AI features',
        body: 'When you use an AI feature (Brain Dump, summaries, insights), the relevant text '
            'you submit is sent to the AI provider that powers it — Anthropic or OpenAI, or your '
            'own provider if you connect your own key in Settings → Integrations — solely to '
            'generate your result. If you never use AI features, no content is sent to any AI '
            'provider.',
        colors: colors,
      ),

      _Section(
        title: 'Connected AI apps (optional)',
        body: 'If you connect an AI app (for example Claude or ChatGPT), it can read, add and '
            'edit your tasks, habits, goals, notes and calendar events. It can also read habit '
            'history and focus sessions, and receives your quadrant names and time zone. What it '
            'reads is sent to that provider and handled under its privacy policy. It cannot '
            'delete data. Nothing is shared until you agree and tap Allow, and you can '
            'disconnect at any time.',
        colors: colors,
      ),

      _Section(
        title: 'Ads (free plan only)',
        body: 'The free plan shows ads delivered by Google AdMob. Ads may use a device '
            'advertising identifier to limit repetition and, where you allow it, to show more '
            'relevant ads. You can reset or limit this identifier in your device settings, and '
            'where required we ask for your consent first (you can reopen those choices in '
            'Settings → About & Legal → Ad privacy choices). Ads appear only at natural breaks, '
            'such as after a focus session ends, never during one.\n\n'
            'TaskEra Basic and TaskEra Pro are completely ad-free. Upgrading to either removes all ads.',
        colors: colors,
      ),

      _Section(
        title: 'Your choices',
        body: '• Turn off usage analytics in Settings → About & Legal.\n'
            '• Limit ad personalization in your device privacy settings.\n'
            '• Upgrade to TaskEra Basic or Pro to remove ads entirely.\n'
            '• Delete your account and data anytime (see "Account & Data Deletion").',
        colors: colors,
      ),

      _Section(
        title: 'Learn more',
        body: 'Full details are in the Privacy Policy. Questions? '
            'taskera_support@port443.llc\n\nTaskEra — a product of Port443 LLC',
        colors: colors,
      ),
    ]);
  }
}
