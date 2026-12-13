import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import 'common.dart';

/// "Invite friends": my code, a share button, how many joined, and (in my first week) a box for a friend's code.
Future<void> showInviteSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: kParchment,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _InviteSheet(),
    );

/// Link that opens the Zajel website with the code shown, from where people get the app.
String inviteLink(String code) => 'https://bawer-kalash.com/zajel/?i=$code';

class _InviteSheet extends StatefulWidget {
  const _InviteSheet();
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  Map<String, dynamic>? _info;
  String? _err;
  final _code = TextEditingController();
  bool _busy = false;
  bool _redeemed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.call('myInvite');
      if (mounted) setState(() => _info = r);
    } catch (e) {
      if (mounted) setState(() => _err = errText(context, e));
    }
  }

  Future<void> _share() async {
    final code = '${_info?['code'] ?? ''}';
    if (code.isEmpty) return;
    await Share.share(context.t('invite_share_text', {'code': code, 'n': '${_info?['gift'] ?? 5}', 'link': inviteLink(code)}));
  }

  Future<void> _redeem() async {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Api.call('redeemInvite', {'code': code});
      if (!mounted) return;
      setState(() => _redeemed = true);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) setState(() => _err = errText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final code = '${info?['code'] ?? ''}';
    final gift = '${info?['gift'] ?? 5}';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: kInkSoft.withOpacity(.3), borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 16),
        const Text('🕊️✉️', textAlign: TextAlign.center, style: TextStyle(fontSize: 40)),
        const SizedBox(height: 8),
        Text(context.t('invite_title'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
        const SizedBox(height: 6),
        Text(context.t('invite_body', {'n': gift}), textAlign: TextAlign.center, style: const TextStyle(color: kInkSoft, height: 1.5)),
        const SizedBox(height: 18),
        if (info == null && _err == null) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
        if (code.isNotEmpty) ...[
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Clipboard.setData(ClipboardData(text: code));
              showInfo(context, context.t('copied'));
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(border: Border.all(color: kRed, width: 2), borderRadius: BorderRadius.circular(16), color: Colors.white),
              child: Column(children: [
                Text(context.t('invite_your_code'), style: const TextStyle(color: kInkSoft, fontSize: 12)),
                const SizedBox(height: 4),
                Text(code, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 6, color: kInk)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share),
            label: Text(context.t('invite_share')),
            style: FilledButton.styleFrom(backgroundColor: kRed, minimumSize: const Size(48, 52)),
          ),
          const SizedBox(height: 8),
          Text(context.t('invite_count', {'n': '${info?['invites'] ?? 0}'}), textAlign: TextAlign.center, style: const TextStyle(color: kInkSoft)),
        ],
        if (info?['canRedeem'] == true && !_redeemed) ...[
          const Divider(height: 32),
          Text(context.t('invite_have_code'), style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(hintText: 'ABC123', isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _busy ? null : _redeem, child: Text(context.t('invite_redeem'))),
          ]),
        ],
        if (_redeemed) Padding(padding: const EdgeInsets.only(top: 16), child: Text(context.t('invite_redeemed', {'n': gift}), textAlign: TextAlign.center, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w700))),
        if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: kRed))),
      ]),
    );
  }
}
