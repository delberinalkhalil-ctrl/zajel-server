import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'common.dart';

/// Local time at a place, worked out from its longitude (15° per hour). Good to about an hour,
/// which is all the "it is morning there" feeling needs; the label says "about".
DateTime approxLocalTime(LatLon at, [DateTime? nowUtc]) {
  final now = (nowUtc ?? DateTime.now()).toUtc();
  final hours = (at.lon / 15).round().clamp(-12, 14);
  return now.add(Duration(hours: hours));
}

/// The moment a pigeon lands: who wrote, from where, how far it flew and what time it is there.
/// Returns true when the person wants to read the letter now.
Future<bool> showArrival(BuildContext context, Pigeon p, LatLon me) async {
  HapticFeedback.heavyImpact();
  final r = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'arrival',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (_, __, ___) => _Arrival(p: p, me: me),
    transitionBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack);
      return FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(c), child: child));
    },
  );
  return r == true;
}

class _Arrival extends StatelessWidget {
  const _Arrival({required this.p, required this.me});
  final Pigeon p;
  final LatLon me;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final where = [p.fromCity, p.fromCountryName].where((e) => e.isNotEmpty).join(rtl ? '، ' : ', ');
    final km = p.km > 0 ? p.km : p.fromLoc.kmTo(me);
    final t = approxLocalTime(p.fromLoc);
    final hh = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final time = '$hh:${t.minute.toString().padLeft(2, '0')} ${context.t(t.hour < 12 ? 'time_am' : 'time_pm')}';
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 340,
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          decoration: BoxDecoration(
            color: kParchment,
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 14))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(alignment: Alignment.center, children: [
              Image.asset('assets/img/bird.png', width: 96),
              if (p.fromCountry.isNotEmpty) PositionedDirectional(end: 0, top: 0, child: Postmark(code: p.fromCountry)),
            ]),
            const SizedBox(height: 10),
            Text(context.t('arrival_title'), textAlign: TextAlign.center, style: const TextStyle(fontFamily: kTitleFont, fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
            const SizedBox(height: 6),
            Text(context.t('arrival_from', {'name': p.fromName, 'where': where}), textAlign: TextAlign.center, style: const TextStyle(color: kInk, fontSize: 15, height: 1.5)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _Fact(icon: Icons.flight_takeoff, value: '$km', label: context.t('km'))),
              const SizedBox(width: 10),
              Expanded(child: _Fact(icon: Icons.schedule, value: time, label: context.t('arrival_time_there'))),
            ]),
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: kRed, minimumSize: const Size.fromHeight(50)),
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.mail_outline),
              label: Text(context.t('arrival_read')),
            ),
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(context.t('later'))),
          ]),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kParchmentLine)),
        child: Column(children: [
          Icon(icon, size: 18, color: kRed),
          const SizedBox(height: 4),
          Text(value, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: kInk)),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: kInkSoft)),
        ]),
      );
}
