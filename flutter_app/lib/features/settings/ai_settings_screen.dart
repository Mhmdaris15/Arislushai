import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ai/ai_settings.dart';
import '../../core/account/account.dart';
import '../../core/ai/ai_client.dart';
import '../../core/ai/server_client.dart';
import '../../core/ai/summary_prompt.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/bento_card.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/pill_button.dart';
import '../../core/theme/pill_chip.dart';

/// Provider (Gemini or NVIDIA), its key and model, summary language and automatic summaries.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final _key = TextEditingController();
  bool _showKey = false;
  bool _busy = false;
  String _status = '';
  bool _statusOk = false;
  List<String>? _models;

  @override
  void dispose() {
    _key.dispose();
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
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _saveKey() => _run(() async {
    final key = _key.text.trim();
    if (key.isEmpty) throw AiException('Paste the key first.');
    final ai = await ref.read(aiSettingsProvider.future);
    await ref.read(aiClientOf(ai.provider)).test(apiKey: key, model: ai.model);
    await ref.read(aiSettingsProvider.notifier).setApiKey(key);
    _key.clear();
    return 'Key saved. ${ai.model} answered, so summaries are ready.';
  });

  Future<void> _test() => _run(() async {
    final ai = await ref.read(aiSettingsProvider.future);
    await ref.read(aiClientOf(ai.provider)).test(apiKey: ai.apiKey, model: ai.model);
    return '${ai.model} answered. Summaries work.';
  });

  Future<void> _loadModels() => _run(() async {
    final ai = await ref.read(aiSettingsProvider.future);
    final list = await ref.read(aiClientOf(ai.provider)).listModels(ai.apiKey);
    return switch (ai.provider) {
      AiProvider.gemini => () {
        setState(
          () => _models = [
            for (final m in list)
              if (m.startsWith('gemini')) m,
          ],
        );
        return 'Your key can use ${_models!.length} Gemini models. Flash-Lite models are free and fast; Pro models '
            'write better summaries but need a key with billing turned on.';
      }(),
      AiProvider.nvidia => () {
        setState(() => _models = list);
        return 'NVIDIA lists ${list.length} chat models. Those marked Free Endpoint on build.nvidia.com cost nothing; '
            'big reasoning models write more slowly.';
      }(),
      AiProvider.server => '',
    };
  });

  Future<void> _switchTo(AiProvider p) async {
    await ref.read(aiSettingsProvider.notifier).setProvider(p);
    _key.clear();
    setState(() {
      _status = '';
      _models = null;
    });
  }

  Future<void> _removeKey() async {
    final ok = await confirm(
      context,
      title: 'Remove the ${ref.read(aiSettingsProvider).value?.provider.label ?? ''} key?',
      body: 'Summaries stop until you add a key again. Saved summaries stay.',
      confirmLabel: 'Remove',
    );
    if (!ok) return;
    await ref.read(aiSettingsProvider.notifier).setApiKey('');
    setState(() {
      _status = '';
      _models = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final ai = ref.watch(aiSettingsProvider).value ?? const AiSettings();
    final n = ref.read(aiSettingsProvider.notifier);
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
                    Text('AI', style: t.heroLight),
                    Text('summaries', style: t.heroBold),
                  ],
                ),
              ),
              const Illustration('key', size: 72),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            'An AI model writes a title and a short summary of each lecture: through the app owner\'s server with a '
            'Google sign-in, or with your own free key. Only the transcript text is sent, never audio, and only when '
            'you tap Summary or a recording stops.',
            style: t.bodyMuted,
          ),
          const SizedBox(height: AppSpace.s24),
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Who writes summaries', style: t.body.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpace.s16),
                Wrap(
                  spacing: AppSpace.s8,
                  children: [
                    for (final p in AiProvider.values)
                      PillChip(
                        label: switch (p) {
                          AiProvider.server => ai.signedIn ? '${p.label}, signed in' : p.label,
                          _ => ai.keyFor(p).isEmpty ? p.label : '${p.label}, key saved',
                        },
                        selected: ai.provider == p,
                        onTap: () => _switchTo(p),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.s16),
                Text(switch (ai.provider) {
                  AiProvider.gemini =>
                    "Google's Gemini Flash-Lite: free, fast and tested with Russian lectures. Google blocks some "
                        'countries, Russia among them: there the phone itself needs a VPN.',
                  AiProvider.nvidia =>
                    'Open models such as Qwen, Kimi and GLM on NVIDIA\'s free endpoints, about 40 requests a minute. '
                        'Sign-up needs a phone number, and NVIDIA may also limit Russia: keep a VPN on the phone handy.',
                  AiProvider.server =>
                    "The app owner's server in Germany writes summaries with Gemini, using the owner's key: you need "
                        'no key, only a Google sign-in. Your transcripts pass through that server; audio never leaves '
                        'the phone. If the server is not reachable, a VPN on the phone helps.',
                }, style: t.bodyMuted),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),
          if (ai.provider.needsKey) ...[
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        ai.ready ? AppIcon.checkCircle.fill : AppIcon.key.regular,
                        color: ai.ready ? c.offlineReady : c.ink,
                        size: 22,
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(
                        child: Text(
                          ai.ready ? '${ai.provider.label} key saved' : 'Add your ${ai.provider.label} key',
                          style: t.body.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s8),
                  if (!ai.ready) ...[
                    Text(switch (ai.provider) {
                      AiProvider.gemini =>
                        'Create a free key in Google AI Studio (sign in with your Google account, then Create API key) '
                            'and paste it here. It is stored encrypted on this phone.',
                      AiProvider.nvidia =>
                        'Create a free key on build.nvidia.com (sign in or join the NVIDIA Developer Program, then '
                            'Generate API Key; it starts with nvapi-) and paste it here. It is stored encrypted on this '
                            'phone.',
                      AiProvider.server => '',
                    }, style: t.bodyMuted),
                    const SizedBox(height: AppSpace.s16),
                    PillChip(
                      label: 'Open ${ai.provider.keySite}',
                      leading: Icon(AppIcon.external.regular, size: 16),
                      onTap: () => launchUrl(Uri.parse(ai.provider.keyPage), mode: LaunchMode.externalApplication),
                    ),
                    const SizedBox(height: AppSpace.s16),
                    _KeyField(
                      provider: ai.provider,
                      controller: _key,
                      visible: _showKey,
                      onToggle: () => setState(() => _showKey = !_showKey),
                    ),
                    const SizedBox(height: AppSpace.s16),
                    PillButton(label: _busy ? 'Checking the key' : 'Save key', onPressed: _busy ? null : _saveKey),
                  ] else
                    Wrap(
                      spacing: AppSpace.s8,
                      runSpacing: AppSpace.s8,
                      children: [
                        PillChip(
                          label: 'Test',
                          leading: Icon(AppIcon.checkCircle.regular, size: 16),
                          onTap: _busy ? null : _test,
                        ),
                        PillChip(
                          label: 'Remove key',
                          leading: Icon(AppIcon.trash.regular, size: 16),
                          onTap: _removeKey,
                        ),
                      ],
                    ),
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
            const SizedBox(height: AppSpace.s16),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Model', style: t.body.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(ai.model, style: t.metricSmall),
                  const SizedBox(height: AppSpace.s16),
                  Wrap(
                    spacing: AppSpace.s8,
                    runSpacing: AppSpace.s8,
                    children: [
                      if (ai.model != ai.provider.defaultModel)
                        PillChip(label: 'Use the free default', onTap: () => n.setModel(ai.provider.defaultModel)),
                      PillChip(
                        label: _models == null ? 'Choose another model' : 'Refresh list',
                        leading: Icon(AppIcon.list.regular, size: 16),
                        onTap: ai.ready && !_busy ? _loadModels : null,
                      ),
                    ],
                  ),
                  if (!ai.ready) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(
                      'Save a key first: ${ai.provider.company} lists models only for a valid key.',
                      style: t.bodyMuted,
                    ),
                  ],
                  if (_models != null) ...[
                    const SizedBox(height: AppSpace.s16),
                    Wrap(
                      spacing: AppSpace.s8,
                      runSpacing: AppSpace.s8,
                      children: [
                        for (final m in _models!)
                          PillChip(label: m, selected: m == ai.model, onTap: () => n.setModel(m)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ] else
            const _ServerCard(),
          const SizedBox(height: AppSpace.s16),
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Summary language', style: t.body.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpace.s16),
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s8,
                  children: [
                    for (final l in kSummaryLanguages)
                      PillChip(label: l, selected: ai.language == l, onTap: () => n.setLanguage(l)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('When a recording stops', style: t.body.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  'Summarize it and give it a title in History. Needs the internet at that moment.',
                  style: t.bodyMuted,
                ),
                const SizedBox(height: AppSpace.s16),
                Wrap(
                  spacing: AppSpace.s8,
                  children: [
                    PillChip(label: 'Summarize', selected: ai.autoSummary, onTap: () => n.setAutoSummary(true)),
                    PillChip(label: 'Only when I ask', selected: !ai.autoSummary, onTap: () => n.setAutoSummary(false)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Google sign-in for the owner's server, with today's usage and any notice the owner has set.
class _ServerCard extends ConsumerStatefulWidget {
  const _ServerCard();

  @override
  ConsumerState<_ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends ConsumerState<_ServerCard> {
  bool _busy = false;
  String _status = '';
  bool _statusOk = false;
  ServerUsage? _usage;
  ServerConfig? _config;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// Usage and the owner's notice; quietly skipped when the server cannot be reached.
  Future<void> _refresh() async {
    final server = ref.read(serverClientProvider);
    try {
      final config = await server.config();
      if (mounted) setState(() => _config = config);
      if (ref.read(accountProvider).value != null) {
        final usage = await server.me();
        if (mounted) setState(() => _usage = usage);
      }
    } on AiException {
      // Shown when the student taps Test or summarizes.
    }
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
    } catch (e) {
      _status = e is StateError ? e.message : 'Sign-in failed: $e';
      _statusOk = false;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signIn() => _run(() async {
    final account = await ref.read(accountServiceProvider).signIn();
    if (account == null) return 'Sign-in cancelled.';
    await _refresh();
    return 'Signed in. Server summaries are ready.';
  });

  Future<void> _test() => _run(() async {
    final usage = await ref.read(serverClientProvider).me();
    setState(() => _usage = usage);
    return 'The server answered. Summaries work.';
  });

  Future<void> _signOut() async {
    await ref.read(accountServiceProvider).signOut();
    setState(() {
      _usage = null;
      _status = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final c = context.colors;
    final account = ref.watch(accountProvider).value;
    final notice = _config?.notice ?? '';
    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                account != null ? AppIcon.checkCircle.fill : AppIcon.user.regular,
                color: account != null ? c.offlineReady : c.ink,
                size: 22,
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  account != null ? 'Signed in as ${account.email}' : 'Sign in to use the server',
                  style: t.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          if (account == null) ...[
            Text(
              'Sign-in tells the server who is asking, so each person gets a fair share of summaries. Captions never '
              'need an account.',
              style: t.bodyMuted,
            ),
            const SizedBox(height: AppSpace.s16),
            PillButton(label: _busy ? 'Signing in' : 'Sign in with Google', onPressed: _busy ? null : _signIn),
          ] else ...[
            if (_usage != null)
              Text('${_usage!.usedToday} of ${_usage!.dailyLimit} summaries used today.', style: t.bodyMuted),
            const SizedBox(height: AppSpace.s16),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: [
                PillChip(
                  label: 'Test',
                  leading: Icon(AppIcon.checkCircle.regular, size: 16),
                  onTap: _busy ? null : _test,
                ),
                PillChip(label: 'Sign out', leading: Icon(AppIcon.signOut.regular, size: 16), onTap: _signOut),
              ],
            ),
          ],
          if (notice.isNotEmpty || _config?.serverSummaries == false) ...[
            const SizedBox(height: AppSpace.s16),
            Text(
              notice.isNotEmpty ? notice : 'Server summaries are paused for now. Use your own key meanwhile.',
              style: t.bodyMuted.copyWith(color: c.ink),
            ),
          ],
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
    );
  }
}

class _KeyField extends StatefulWidget {
  const _KeyField({required this.provider, required this.controller, required this.visible, required this.onToggle});

  final AiProvider provider;
  final TextEditingController controller;
  final bool visible;
  final VoidCallback onToggle;

  @override
  State<_KeyField> createState() => _KeyFieldState();
}

/// A plain text field with a Paste button: keys are long, so pasting is the normal way in.
class _KeyFieldState extends State<_KeyField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (mounted) showToast(context, 'The clipboard is empty. Copy the key on ${widget.provider.keySite} first.');
      return;
    }
    widget.controller.text = text;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = context.type.metricSmall.copyWith(color: c.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: c.inset, borderRadius: BorderRadius.circular(AppRadius.inner)),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _focus.requestFocus,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: AppSpace.s16),
                    child: Stack(
                      children: [
                        ValueListenableBuilder(
                          valueListenable: widget.controller,
                          builder: (context, v, _) => v.text.isEmpty
                              ? Text('Your ${widget.provider.label} API key', style: style.copyWith(color: c.inkMuted))
                              : const SizedBox.shrink(),
                        ),
                        Semantics(
                          label: '${widget.provider.label} API key',
                          textField: true,
                          child: EditableText(
                            controller: widget.controller,
                            focusNode: _focus,
                            obscureText: !widget.visible,
                            autocorrect: false,
                            enableSuggestions: false,
                            style: style,
                            cursorColor: c.ink,
                            backgroundCursorColor: c.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: widget.visible ? 'Hide key' : 'Show key',
                child: GestureDetector(
                  onTap: widget.onToggle,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s16),
                    child: Icon(
                      widget.visible ? AppIcon.eyeSlash.regular : AppIcon.eye.regular,
                      size: 20,
                      color: c.inkMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        PillChip(label: 'Paste', leading: Icon(AppIcon.clipboard.regular, size: 16), onTap: _paste),
      ],
    );
  }
}
