import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_ui/shared_ui.dart';

import 'register_form.dart';
import 'sign_in_form.dart';

/// Shared entry page for residents and officials: hero on the left (wide
/// screens), and a card with "Sign In" / "Register" tabs on the right.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  int _tab = 0; // 0 = Sign In, 1 = Register
  String? _successMessage;
  String? _prefillUsername;

  void _onRegistered(String fullName) => setState(() {
        _tab = 0;
        _prefillUsername = fullName;
        _successMessage =
            'Account created. Sign in with your full name and password.';
      });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      body: Row(children: [
        if (wide) const Expanded(child: _Hero()),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(KbSpace.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KbSpace.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!wide) ...[
                          const KbLogo(light: false, size: 40),
                          const SizedBox(height: KbSpace.lg),
                        ],
                        Text('Welcome to KaBarangay',
                            style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: KbSpace.xs),
                        const Text('Barangay San Andres, Panaon, Misamis Occidental',
                            style: TextStyle(color: KbColors.textMuted)),
                        const SizedBox(height: KbSpace.lg),
                        _Tabs(
                          selected: _tab,
                          onChanged: (i) => setState(() {
                            _tab = i;
                            _successMessage = null;
                          }),
                        ),
                        const SizedBox(height: KbSpace.lg),
                        if (_tab == 0)
                          SignInForm(
                            key: ValueKey(_prefillUsername),
                            initialUsername: _prefillUsername,
                            successMessage: _successMessage,
                          )
                        else
                          RegisterForm(onRegistered: _onRegistered),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onChanged});
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: KbColors.background,
          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
        ),
        child: Row(children: [
          for (final (i, icon, label) in const [
            (0, Icons.login, 'Sign In'),
            (1, Icons.person_add_alt, 'Register'),
          ])
            Expanded(
              child: Semantics(
                selected: selected == i,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: selected == i ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: selected == i
                          ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6)]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon,
                            size: 18,
                            color: selected == i ? KbColors.text : KbColors.textMuted),
                        const SizedBox(width: 6),
                        Text(label,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: selected == i ? KbColors.text : KbColors.textMuted,
                            )),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class _Hero extends StatelessWidget {
  const _Hero();

  static const _points = [
    (Icons.report_outlined, 'Report concerns without going to the barangay hall'),
    (Icons.description_outlined, 'Request documents and know when they are ready'),
    (Icons.campaign_outlined, 'Get barangay announcements on time'),
    (Icons.sms_outlined, 'No internet? Use SMS Mode by text message'),
  ];

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(gradient: KbColors.heroGradient),
        padding: const EdgeInsets.all(64),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const KbLogo(),
            const SizedBox(height: 48),
            const Text('Serbisyo sa barangay,\nmas duol sa katawhan.',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    height: 1.15,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: KbSpace.md),
            const Text(
                'Concerns, document requests and announcements for Barangay San Andres in one place.',
                style: TextStyle(color: Colors.white70, fontSize: 17)),
            const SizedBox(height: KbSpace.xl),
            for (final (icon, text) in _points)
              Padding(
                padding: const EdgeInsets.only(bottom: KbSpace.md),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, color: KbColors.teal500, size: 20),
                  ),
                  const SizedBox(width: KbSpace.md),
                  Flexible(
                    child: Text(text,
                        style: const TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                ]),
              ),
          ],
        ),
      );
}
