import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/account/account.dart';
import '../../core/ai/ai_client.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_button.dart';
import 'settings_screen.dart' show kAppVersion;

/// A message to the app's owner, sent to the owner's server with the sender's Google email.
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;
  String _status = '';
  bool _statusOk = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() job) async {
    setState(() {
      _busy = true;
      _status = '';
    });
    try {
      _status = await job();
      _statusOk = true;
    } on AiException catch (e) {
      _status = e.message;
      _statusOk = false;
    } on StateError catch (e) {
      _status = e.message;
      _statusOk = false;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signIn() => _run(() async {
    final account = await ref.read(accountServiceProvider).signIn();
    return account == null ? 'Sign-in cancelled.' : '';
  });

  Future<void> _send() => _run(() async {
    final message = _text.text.trim();
    if (message.isEmpty) throw AiException('Write something first.');
    await ref
        .read(serverClientProvider)
        .sendFeedback(message, appVersion: kAppVersion, device: 'Android ${Platform.operatingSystemVersion}');
    _text.clear();
    if (mounted) showToast(context, 'Feedback sent. Thank you!');
    return 'Sent. Thank you!';
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final account = ref.watch(accountProvider).value;
    return AuraScaffold(
      body: ListView(
        padding: const EdgeInsets.only(top: AppSpace.s8, bottom: AppSpace.s48),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: BackLink(label: 'Settings', icon: AppIcon.caretLeft.regular),
          ),
          const SizedBox(height: AppSpace.s8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your', style: t.heroLight),
                    Text('feedback', style: t.heroBold),
                  ],
                ),
              ),
              const Illustration('speech_balloon', size: 72),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            'Tell the app\'s owner what works, what breaks, or what you need in class. Your message goes to the '
            'owner\'s server with your Google email, the app version and the Android version.',
            style: t.bodyMuted,
          ),
          const SizedBox(height: AppSpace.s24),
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: _focus.requestFocus,
                  behavior: HitTestBehavior.opaque,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c.inset, borderRadius: BorderRadius.circular(AppRadius.inner)),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.s16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 140),
                        child: Stack(
                          children: [
                            ValueListenableBuilder(
                              valueListenable: _text,
                              builder: (context, v, _) => v.text.isEmpty
                                  ? Text('What should the owner know?', style: t.body.copyWith(color: c.inkMuted))
                                  : const SizedBox.shrink(),
                            ),
                            Semantics(
                              label: 'Feedback message',
                              textField: true,
                              child: EditableText(
                                controller: _text,
                                focusNode: _focus,
                                maxLines: null,
                                keyboardType: TextInputType.multiline,
                                style: t.body.copyWith(color: c.ink),
                                cursorColor: c.ink,
                                backgroundCursorColor: c.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.s16),
                if (account == null) ...[
                  Text('Sign in once, so the owner can reply and spam stays out.', style: t.bodyMuted),
                  const SizedBox(height: AppSpace.s16),
                  PillButton(label: 'Sign in with Google to send', onPressed: _busy ? null : _signIn),
                ] else
                  PillButton(label: _busy ? 'Sending' : 'Send', onPressed: _busy ? null : _send),
                if (_status.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _statusOk ? AppIcon.checkCircle.regular : AppIcon.warning.regular,
                        size: 18,
                        color: _statusOk ? c.offlineReady : c.recording,
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(child: Text(_status, style: t.bodyMuted)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
