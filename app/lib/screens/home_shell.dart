import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/billing.dart';
import '../core/config.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/push.dart';
import '../core/session.dart';
import '../widgets/arrival_dialog.dart';
import '../widgets/common.dart';
import '../widgets/welcome_gift.dart';
import '../widgets/account_card.dart';
import 'calls.dart';
import 'chat_screen.dart';
import 'chats_screen.dart';
import 'inbox_screen.dart';
import 'settings_screen.dart';
import 'sky_screen.dart';
import 'store_screen.dart';
import 'support_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _arrivalOpen = false;
  late final Stream<List<Pigeon>> _inbox = Api.inbox();
  Set<String>? _seenLetters;
  int _supportUnread = 0;
  StreamSubscription<int>? _supportSub;

  /// A new letter landed while the app is open: a double tap of vibration and a short note (not on first load).
  void _onInbox(List<Pigeon>? list) {
    if (list == null) return;
    final ids = list.map((p) => p.id).toSet();
    final newIds = _seenLetters == null ? const <String>{} : ids.difference(_seenLetters!);
    _seenLetters = ids;
    if (newIds.isEmpty) return;
    final p = list.firstWhere((x) => newIds.contains(x.id));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 140));
      HapticFeedback.heavyImpact();
      if (!mounted || _tab == 1) return;
      // One arrival card at a time; more letters landing meanwhile wait in the inbox.
      if (_arrivalOpen) return showInfo(context, context.t('landed_toast'));
      final me = context.meNow;
      _arrivalOpen = true;
      final read = await showArrival(context, p, me.loc);
      _arrivalOpen = false;
      if (read && mounted) go(1);
    });
  }
  late final Stream<List<ChatInfo>> _chats = Api.chats();
  late final Stream<Profile> _myProfile = Api.profile(Api.uid);
  late final Stream<Map<String, dynamic>?> _announce = Api.announcement();
  String _hiddenAnnouncement = '';
  Object? _shownNotice;
  StreamSubscription<CallInfo?>? _calls;
  StreamSubscription<List<ChatInfo>>? _delivered;
  final _deliveredFor = <String, DateTime>{};
  String? _ringing;

  @override
  void initState() {
    super.initState();
    Push.start();
    if (Cfg.storeEnabled) context.read<Billing>().start();
    _listenCalls();
    _delivered = Api.chats().listen(_markDelivered, onError: (_) {});
    _supportSub = Api.supportUnread().listen((n) {
      if (mounted && n != _supportUnread) setState(() => _supportUnread = n);
    }, onError: (_) {});
    Push.pending.addListener(_onPush);
    // Lets the people I chat with see my local time.
    Api.call('updateProfile', {'tz': DateTime.now().timeZoneOffset.inMinutes}).ignore();
    // Welcome pack on the first day, and the first-week gifts when they are due.
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) runWelcomeCheckIn(context);
    });
  }

  @override
  void dispose() {
    _calls?.cancel();
    _delivered?.cancel();
    _supportSub?.cancel();
    Push.pending.removeListener(_onPush);
    super.dispose();
  }

  /// Double grey tick: the other person's new messages have reached this phone.
  void _markDelivered(List<ChatInfo> chats) {
    for (final c in chats) {
      final at = c.lastAt;
      if (at == null || c.lastFrom == Api.uid || c.unread(Api.uid) == 0) continue;
      final done = c.deliveredAt(Api.uid);
      if (done != null && !done.isBefore(at)) continue;
      if (_deliveredFor[c.id] == at) continue;
      _deliveredFor[c.id] = at;
      Api.call('markDelivered', {'chatId': c.id}).ignore();
    }
  }

  /// Listens for calls ringing for me, and listens again if the stream fails (a network drop, for example).
  void _listenCalls() {
    _calls?.cancel();
    _calls = Api.incomingCall().listen(_onCall, onError: (Object e) {
      debugPrint('incoming calls: $e');
      Future.delayed(const Duration(seconds: 10), () {
        if (mounted) _listenCalls();
      });
    });
  }

  void _onCall(CallInfo? c) {
    if (c == null || c.id == _ringing || !mounted) return;
    final created = c.createdAt;
    if (created != null && DateTime.now().difference(created).inSeconds > 90) return; // lenient: phone clocks drift
    _ringing = c.id;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => IncomingCallScreen(call: c)));
  }

  void _onPush() {
    final d = Push.pending.value;
    if (d == null || !mounted) return;
    Push.pending.value = null;
    switch (d['type']) {
      case 'chat':
        final id = d['chatId']?.toString();
        if (id != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(chatId: id)));
      case 'pigeon':
        setState(() => _tab = 1);
      case 'support':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportScreen()));
      default:
        break;
    }
  }

  static int get storeTab => Cfg.storeEnabled ? 3 : 0;
  static int get meTab => Cfg.storeEnabled ? 4 : 3;
  void go(int i) => setState(() => _tab = i);

  /// Shows a moderator's warning once, then tells the server it was seen.
  void _maybeShowNotice(Me me) {
    final n = me.notice;
    if (n == null || n['seen'] == true || identical(_shownNotice, n['at']) || _shownNotice == n['at']) return;
    _shownNotice = n['at'];
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final note = '${n['note'] ?? ''}';
      if (n['kind'] == 'gift') {
        int v(String k) => (n[k] as num?)?.toInt() ?? 0;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            icon: const Icon(Icons.card_giftcard, color: kGold, size: 44),
            title: Text(c.t('gift_title')),
            content: Text([
              if (v('pigeons') > 0) c.t('gift_pigeons', {'n': v('pigeons')}),
              if (v('vipDays') > 0) c.t('gift_vip', {'n': v('vipDays')}),
              if (v('points') > 0) c.t('gift_points', {'n': v('points')}),
              if (note.isNotEmpty) '«$note»',
            ].join('\n'), style: const TextStyle(height: 1.7)),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.t('ok')))],
          ),
        );
        Api.call('ackNotice').ignore();
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.gpp_maybe_outlined, color: kGold, size: 40),
          title: Text(c.t(n['kind'] == 'restrict' ? 'notice_restrict_t' : 'notice_warn_t')),
          content: Text([c.t('notice_body'), if (note.isNotEmpty) '«$note»'].join('\n\n')),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.t('ok')))],
        ),
      );
      Api.call('ackNotice').ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    _maybeShowNotice(me);
    final pages = [
      SkyScreen(onStore: () => go(storeTab)),
      const InboxScreen(),
      const ChatsScreen(),
      if (Cfg.storeEnabled) const StoreScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(children: [
          Image.asset('assets/img/bird.png', width: 44),
          const SizedBox(width: 6),
          Text(context.t('app_name'), style: const TextStyle(fontFamily: kTitleFont, fontWeight: FontWeight.w800, fontSize: 24, color: kParchment)),
        ]),
        actions: [
          if (Cfg.storeEnabled) ...[PointsChip(points: me.points, vip: me.vip, onTap: () => go(storeTab)), const SizedBox(width: 6)]
          else ...[PigeonsChip(me: me, onTap: () => showAccountSheet(context, me)), const SizedBox(width: 6)],
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () => go(meTab),
            child: StreamBuilder<Profile>(
              stream: _myProfile,
              builder: (_, s) => Avatar(name: me.name, url: s.data?.photoUrl ?? '', size: 38, seed: Api.uid),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(children: [
        StreamBuilder<Map<String, dynamic>?>(
          stream: _announce,
          builder: (_, s) {
            final d = s.data;
            if (d == null) return const SizedBox.shrink();
            final tr = d['tr'] is Map ? Map<String, dynamic>.from(d['tr'] as Map) : const <String, dynamic>{};
            final text = '${tr[context.lang] ?? d['text'] ?? ''}';
            if (text.isEmpty || text == _hiddenAnnouncement) return const SizedBox.shrink();
            return NoticeBanner(icon: Icons.campaign_outlined, text: text, onClose: () => setState(() => _hiddenAnnouncement = text));
          },
        ),
        if (me.restricted)
          NoticeBanner(icon: Icons.lock_clock_outlined, color: kRed, text: context.t('restricted_until', {'date': shortDate(context, me.restrictedUntil!)})),
        Expanded(child: IndexedStack(index: _tab, children: pages)),
      ]),
      bottomNavigationBar: StreamBuilder<List<Pigeon>>(
        stream: _inbox,
        builder: (_, inbox) => StreamBuilder<List<ChatInfo>>(
          stream: _chats,
          builder: (_, chats) {
            final nIn = inbox.data?.length ?? 0;
            _onInbox(inbox.data);
            final nCh = (chats.data ?? const <ChatInfo>[]).fold<int>(0, (a, c) => a + c.unread(Api.uid)) + _supportUnread;
            return FloatingNav(
              index: _tab,
              onTap: go,
              items: [
                FloatingNavItem(Icons.send_outlined, Icons.send, context.t('tab_send')),
                FloatingNavItem(Icons.mail_outline, Icons.mail, context.t('tab_inbox'), badge: nIn),
                FloatingNavItem(Icons.chat_bubble_outline, Icons.chat_bubble, context.t('tab_chats'), badge: nCh),
                if (Cfg.storeEnabled) FloatingNavItem(Icons.star_outline, Icons.star, context.t('tab_store')),
                FloatingNavItem(Icons.person_outline, Icons.person, context.t('tab_me')),
              ],
            );
          },
        ),
      ),
    );
  }
}
