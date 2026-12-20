import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import 'common.dart';

/// First-week gifts, by day: the same table as the server's WELCOME_DAYS (for the "this week" list).
const kWelcomeDays = {2: 2, 4: 3, 7: 5};

/// When the app opens, asks the server whether a gift is waiting (the welcome pack for a new account,
/// or a first-week day gift) and, if so, shows a gift box. Nothing is given until the box is tapped.
Future<void> runWelcomeCheckIn(BuildContext context) async {
  Map<String, dynamic> r;
  try {
    r = await Api.call('welcomeCheckIn');
  } catch (_) {
    return;
  }
  if (!context.mounted) return;
  if (((r['pigeons'] as num?)?.toInt() ?? 0) <= 0) return;
  HapticFeedback.mediumImpact();
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'gift',
    barrierColor: Colors.black.withOpacity(.72),
    transitionDuration: const Duration(milliseconds: 500),
    pageBuilder: (_, __, ___) => _GiftBox(pack: r['pack'] == true, day: (r['day'] as num?)?.toInt() ?? 1),
    transitionBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack);
      return FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(c), child: child));
    },
  );
}

class _GiftBox extends StatefulWidget {
  const _GiftBox({required this.pack, required this.day});
  final bool pack;
  final int day;
  @override
  State<_GiftBox> createState() => _GiftBoxState();
}

class _GiftBoxState extends State<_GiftBox> with TickerProviderStateMixin {
  late final _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final _reveal = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  final _bits = List.generate(46, (i) => _Bit(math.Random(i * 7919 + 13)));
  bool _tapped = false;
  Map<String, dynamic>? _got;
  String? _err;

  @override
  void dispose() {
    _idle.dispose();
    _open.dispose();
    _reveal.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    if (_tapped) return;
    setState(() => _tapped = true);
    HapticFeedback.heavyImpact();
    final call = Api.call('openGift');
    await _open.forward();
    try {
      final r = await call;
      if (!mounted) return;
      setState(() => _got = r);
      HapticFeedback.mediumImpact();
      _reveal.forward();
    } catch (e) {
      if (mounted) setState(() => _err = errText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final title = widget.pack ? context.t('gift_box_welcome') : context.t('gift_box_day', {'day': widget.day});
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Center(
          child: SizedBox(
            width: math.min(size.width, 420),
            child: AnimatedBuilder(
              animation: Listenable.merge([_idle, _open, _reveal]),
              builder: (context, _) {
                final o = _open.value;
                return Column(mainAxisSize: MainAxisSize.min, children: [
                  Opacity(
                    opacity: 1 - _interval(o, 0, .3),
                    child: Text(title, textAlign: TextAlign.center, style: const TextStyle(fontFamily: kTitleFont, fontSize: 28, fontWeight: FontWeight.w800, color: kParchment)),
                  ),
                  SizedBox(
                    height: 330,
                    child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                      // Light rays behind the box once it opens.
                      if (o > 0)
                        Transform.rotate(
                          angle: _idle.value * 2 * math.pi / 6,
                          child: Opacity(opacity: _interval(o, .3, .7) * .9, child: CustomPaint(size: const Size(420, 420), painter: _Rays())),
                        ),
                      // The box itself, which wobbles until tapped, shakes, then sinks away as the gifts come out.
                      Transform.translate(
                        offset: Offset(0, 40 * _interval(o, .55, 1)),
                        child: Opacity(
                          opacity: 1 - _interval(o, .6, 1),
                          child: Transform.rotate(angle: _wobble(o), child: GestureDetector(onTap: _tap, child: _box(o))),
                        ),
                      ),
                      // Confetti and stars bursting out.
                      if (o > .25) IgnorePointer(child: CustomPaint(size: const Size(420, 420), painter: _Burst(_bits, _interval(o, .25, 1)))),
                      if (_got != null) _gifts(context),
                    ]),
                  ),
                  if (!_tapped)
                    Opacity(
                      opacity: .55 + .45 * (0.5 + 0.5 * math.sin(_idle.value * 2 * math.pi)),
                      child: Text(context.t('gift_box_tap'), style: const TextStyle(color: kGoldLight, fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  if (_err != null) ...[
                    Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: kParchment)),
                    const SizedBox(height: 12),
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t('ok'))),
                  ],
                  if (_got != null)
                    Opacity(
                      opacity: _interval(_reveal.value, .7, 1),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: kRed, minimumSize: const Size.fromHeight(52)),
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(context.t('welcome_ok'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Gentle sway while waiting; a hard shake just after the tap.
  double _wobble(double o) {
    final t = _idle.value * 2 * math.pi;
    if (!_tapped) return .06 * math.sin(t * 2) * (0.5 + 0.5 * math.sin(t));
    final s = 1 - _interval(o, 0, .3);
    return .14 * s * math.sin(o * 90);
  }

  Widget _box(double o) {
    final lid = _interval(o, .25, .65);
    final glow = .5 + .5 * math.sin(_idle.value * 2 * math.pi);
    return SizedBox(
      width: 220,
      height: 230,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
        // Body
        Container(
          width: 180,
          height: 140,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFE0434F), kRed, kRedDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: kGold.withOpacity(.35 + .35 * glow), blurRadius: 28 + 14 * glow, spreadRadius: 2)],
          ),
          child: Center(child: Container(width: 30, color: kGold)),
        ),
        // Lid, which flies up and spins off
        Positioned(
          bottom: 132 + 230 * lid,
          child: Transform.rotate(
            angle: -.9 * lid,
            child: Opacity(
              opacity: 1 - _interval(o, .45, .75),
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Container(
                  width: 200,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFEA5662), kRed], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 4))],
                  ),
                  child: Center(child: Container(width: 30, color: kGold)),
                ),
                const Positioned(top: -46, child: Text('🎀', style: TextStyle(fontSize: 58))),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  /// What came out of the box, one line after another.
  Widget _gifts(BuildContext context) {
    final g = _got!;
    final n = (g['pigeons'] as num?)?.toInt() ?? 0;
    final lines = <(String, String)>[
      ('🕊️', context.t('gift_today_pigeons', {'n': n})),
      if (g['gold'] == true) ('✨', context.t('welcome_gold', {'days': (g['goldDays'] as num?)?.toInt() ?? 7})),
      if (g['pack'] == true) ('🏅', context.t('welcome_stamp')),
      if (g['postman'] == true) ('📮', context.t('gift_today_postman')),
      if (g['nextDay'] != null) ('📅', context.t('gift_next', {'day': (g['nextDay'] as num).toInt(), 'n': (g['nextPigeons'] as num?)?.toInt() ?? 0})),
    ];
    final r = _reveal.value;
    final shown = (n * _interval(r, 0, .5)).round();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 22),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      decoration: BoxDecoration(
        color: kParchment,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 30, offset: Offset(0, 12))],
      ),
      child: Transform.scale(
        scale: .8 + .2 * Curves.easeOutBack.transform(_interval(r, 0, .35)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('+$shown', textDirection: TextDirection.ltr, style: const TextStyle(fontFamily: kTitleFont, fontSize: 46, fontWeight: FontWeight.w800, color: kRed, height: 1)),
          const SizedBox(height: 8),
          for (var i = 0; i < lines.length; i++)
            Opacity(
              opacity: _interval(r, .2 + i * .12, .45 + i * .12),
              child: Transform.translate(
                offset: Offset(0, 14 * (1 - _interval(r, .2 + i * .12, .45 + i * .12))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Text(lines[i].$1, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(lines[i].$2, style: const TextStyle(color: kInk, fontSize: 15, height: 1.35))),
                  ]),
                ),
              ),
            ),
          if (g['pack'] == true)
            Opacity(
              opacity: _interval(r, .75, 1),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  [for (final e in kWelcomeDays.entries) context.t(e.key == 7 ? 'welcome_day_postman' : 'welcome_day', {'day': e.key, 'n': e.value})].join('\n'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kInkSoft, fontSize: 13, height: 1.5),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

double _interval(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

/// One piece of confetti: a direction, a speed, a colour and a shape.
class _Bit {
  _Bit(math.Random r)
      : angle = -math.pi / 2 + (r.nextDouble() - .5) * math.pi * 1.6,
        speed = 150 + r.nextDouble() * 190,
        spin = (r.nextDouble() - .5) * 12,
        size = 5 + r.nextDouble() * 7,
        star = r.nextDouble() < .35,
        color = const [kGold, kGoldLight, kRed, Color(0xFF4F7BE8), Colors.white][r.nextInt(5)];
  final double angle, speed, spin, size;
  final bool star;
  final Color color;
}

class _Burst extends CustomPainter {
  _Burst(this.bits, this.t);
  final List<_Bit> bits;
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2 + 30);
    final fade = 1 - _interval(t, .6, 1);
    for (final b in bits) {
      final d = b.speed * Curves.easeOut.transform(t);
      final p = c + Offset(math.cos(b.angle) * d, math.sin(b.angle) * d + 160 * t * t);
      final paint = Paint()..color = b.color.withOpacity(fade);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(b.spin * t);
      if (b.star) {
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final r = i.isEven ? b.size : b.size * .45;
          final a = i * math.pi / 5 - math.pi / 2;
          i == 0 ? path.moveTo(r * math.cos(a), r * math.sin(a)) : path.lineTo(r * math.cos(a), r * math.sin(a));
        }
        canvas.drawPath(path..close(), paint);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * .55), const Radius.circular(2)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.t != t;
}

class _Rays extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final paint = Paint()
      ..shader = RadialGradient(colors: [kGoldLight.withOpacity(.55), kGold.withOpacity(0)]).createShader(Rect.fromCircle(center: c, radius: s.width / 2));
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - .12) * s.width / 2, c.dy + math.sin(a - .12) * s.width / 2)
        ..lineTo(c.dx + math.cos(a + .12) * s.width / 2, c.dy + math.sin(a + .12) * s.width / 2)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => false;
}
