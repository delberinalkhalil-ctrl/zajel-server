import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../widgets/common.dart';

/// Web stand-in: someone is calling, but calls only work in the Android app.
class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({super.key, required this.call});
  final CallInfo call;
  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  bool _busy = false;

  Future<void> _decline() async {
    setState(() => _busy = true);
    try {
      await Api.call('answerCall', {'callId': widget.call.id, 'accept': false});
    } catch (_) {/* the call may have ended already */}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kNavy,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: FutureBuilder<Profile>(
              future: Api.profileOnce(widget.call.from),
              builder: (context, s) {
                final p = s.data ?? Profile(widget.call.from, const {});
                return Column(children: [
                  const Spacer(),
                  ProfileAvatar(p, size: 120),
                  const SizedBox(height: 16),
                  Text(p.name, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700)),
                  Text(context.t(widget.call.video ? 'incoming_video' : 'incoming_voice'), style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 24),
                  Text(context.t('web_calls'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: kRed, minimumSize: const Size(200, 52)),
                    onPressed: _busy ? null : _decline,
                    icon: const Icon(Icons.call_end),
                    label: Text(context.t('decline')),
                  ),
                  const SizedBox(height: 40),
                ]);
              },
            ),
          ),
        ),
      );
}

/// Never opened on the web (the chat screen stops before starting a call); kept so the code compiles the same.
class CallScreen extends StatelessWidget {
  const CallScreen({
    super.key, required this.callId, required this.channel, required this.token, required this.appId,
    required this.uid, required this.video, required this.other, required this.outgoing,
  });
  final String callId;
  final String channel;
  final String token;
  final String appId;
  final int uid;
  final bool video;
  final Profile other;
  final bool outgoing;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(context.t('web_calls'), textAlign: TextAlign.center))),
      );
}
