import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import 'common.dart';

/// Gift pigeons a new account gets at sign-up (the server gives them; this is only for the text).
const kWelcomeGift = 10;
const kWelcomeGoldDays = 7;
/// First-week rewards, by day: the same table as the server's WELCOME_DAYS.
const kWelcomeDays = {2: 2, 4: 3, 7: 5};

/// Asks the server for first-week rewards when the app opens, then shows the welcome card on the
/// first day (once per phone) or a "today's gift" card when a reward was just given.
Future<void> runWelcomeCheckIn(BuildContext context) async {
  Map<String, dynamic> r;
  try {
    r = await Api.call('welcomeCheckIn');
  } catch (_) {
    return;
  }
  if (!context.mounted) return;
  final day = (r['day'] as num?)?.toInt() ?? 0;
  final pigeons = (r['pigeons'] as num?)?.toInt() ?? 0;
  if (pigeons > 0) {
    await _show(context, _DailyGift(pigeons: pigeons, postman: r['postman'] == true,
        nextDay: (r['nextDay'] as num?)?.toInt(), nextPigeons: (r['nextPigeons'] as num?)?.toInt()));
    return;
  }
  if (day == 1) {
    final prefs = await SharedPreferences.getInstance();
    final key = 'welcome_shown_${Api.uid}';
    if (prefs.getBool(key) == true || !context.mounted) return;
    await prefs.setBool(key, true);
    if (context.mounted) await _show(context, const _Welcome());
  }
}

Future<void> _show(BuildContext context, Widget card) {
  HapticFeedback.mediumImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'gift',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (_, __, ___) => Center(child: Material(color: Colors.transparent, child: card)),
    transitionBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack);
      return FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(c), child: child));
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.children, required this.button});
  final String title;
  final List<Widget> children;
  final String button;

  @override
  Widget build(BuildContext context) => Container(
        width: 350,
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        decoration: BoxDecoration(
          color: kParchment,
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 14))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('🎁', style: TextStyle(fontSize: 54)),
          const SizedBox(height: 6),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontFamily: kTitleFont, fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
          const SizedBox(height: 12),
          ...children,
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRed, minimumSize: const Size.fromHeight(50)),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(button),
          ),
        ]),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, {this.color = kInk});
  final IconData icon;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Icon(icon, color: kRed, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 15, height: 1.4))),
        ]),
      );
}

/// Shown once on the sign-up day: everything in the welcome pack and what the first week brings.
class _Welcome extends StatelessWidget {
  const _Welcome();
  @override
  Widget build(BuildContext context) => _Card(
        title: context.t('welcome_title'),
        button: context.t('welcome_ok'),
        children: [
          _Line(Icons.flutter_dash, context.t('welcome_pigeons', {'n': kWelcomeGift})),
          _Line(Icons.auto_awesome, context.t('welcome_gold', {'days': kWelcomeGoldDays})),
          _Line(Icons.card_giftcard, context.t('welcome_stamp')),
          const Divider(height: 22, color: kParchmentLine),
          Text(context.t('welcome_week'), style: const TextStyle(color: kInkSoft, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final e in kWelcomeDays.entries)
            _Line(Icons.event_available, context.t(e.key == 7 ? 'welcome_day_postman' : 'welcome_day', {'day': e.key, 'n': e.value}), color: kInkSoft),
        ],
      );
}

/// A first-week reward was just added.
class _DailyGift extends StatelessWidget {
  const _DailyGift({required this.pigeons, required this.postman, this.nextDay, this.nextPigeons});
  final int pigeons;
  final bool postman;
  final int? nextDay, nextPigeons;
  @override
  Widget build(BuildContext context) => _Card(
        title: context.t('gift_today_title'),
        button: context.t('welcome_ok'),
        children: [
          _Line(Icons.flutter_dash, context.t('gift_today_pigeons', {'n': pigeons})),
          if (postman) _Line(Icons.local_post_office_outlined, context.t('gift_today_postman')),
          if (nextDay != null && nextPigeons != null)
            _Line(Icons.event_available, context.t('gift_next', {'day': nextDay!, 'n': nextPigeons!}), color: kInkSoft),
        ],
      );
}
