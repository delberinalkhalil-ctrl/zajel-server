import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'common.dart';

/// Everything the account holds: today's pigeons, gift pigeons, points, VIP and gold pigeon, with
/// the dates they run until and the VIP perks. Shown in the Me tab and from the top-bar chip.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.me});
  final Me me;

  @override
  Widget build(BuildContext context) {
    String date(DateTime d) => MaterialLocalizations.of(context).formatMediumDate(d.toLocal());
    final max = Cfg.storeEnabled ? Cfg.freePerDay : Cfg.freeModeDailyPigeons;
    final goldOnly = me.gold && !me.vip;
    final invites = (me.d['invites'] as num?)?.toInt() ?? 0;
    Widget row(String emoji, String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            SizedBox(width: 32, child: Text(emoji, style: const TextStyle(fontSize: 20))),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
            Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
          ]),
        );
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: me.vip ? const BorderSide(color: kGold, width: 1.5) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(context.t('acc_title'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (me.vip) ...[const SizedBox(width: 8), const VipBadge()],
          ]),
          const SizedBox(height: 6),
          row('🕊️', context.t('acc_today'), me.vip ? context.t('acc_unlimited') : context.t('acc_of', {'n': me.freeToday, 'max': max})),
          row('🎁', context.t('acc_gift'), '${me.giftPigeons}', color: me.giftPigeons > 0 ? kGold : null),
          row('⭐', context.t('acc_points'), '${me.points}'),
          row('👑', 'VIP', me.vip ? context.t('acc_until', {'date': date(me.vipUntil!)}) : context.t('acc_none'), color: me.vip ? kGold : null),
          if (goldOnly) row('✨', context.t('acc_gold'), context.t('acc_until', {'date': date(me.goldUntil!)}), color: kGold),
          if (invites > 0) row('💌', context.t('acc_invites'), '$invites'),
          if (me.vip) ...[
            const Divider(height: 18),
            Text(context.t('acc_perks'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            for (final k in ['vip_b1', 'vip_b2', 'vip_b3', 'vip_b4', 'vip_b5'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  const Icon(Icons.check_circle, color: kGold, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(context.t(k), style: const TextStyle(fontSize: 14))),
                ]),
              ),
          ] else if (me.giftPigeons > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(context.t('acc_gift_note'), style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
            ),
        ]),
      ),
    );
  }
}

/// The account card in a bottom sheet, opened from the top-bar pigeons chip.
Future<void> showAccountSheet(BuildContext context, Me me) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: AccountCard(me: me))),
    );

/// Top-bar chip: pigeons left today plus gift pigeons (∞ with VIP).
class PigeonsChip extends StatelessWidget {
  const PigeonsChip({super.key, required this.me, this.onTap});
  final Me me;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ActionChip(
        onPressed: onTap,
        avatar: const Text('🕊️', style: TextStyle(fontSize: 16)),
        label: Text(me.vip ? '∞' : '${me.freeToday + me.giftPigeons}', style: const TextStyle(fontWeight: FontWeight.w700)),
        shape: const StadiumBorder(),
        side: me.vip ? const BorderSide(color: kGold, width: 1.5) : null,
      );
}
