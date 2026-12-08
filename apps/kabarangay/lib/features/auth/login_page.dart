import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_ui/shared_ui.dart';

import 'forgot_password_form.dart';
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
  bool _forgot = false;
  String? _successMessage;
  String? _prefillUsername;

  void _onRegistered(String fullName) => setState(() {
        _tab = 0;
        _prefillUsername = fullName;
        _successMessage =
            'Account created. Sign in with your full name and password.';
      });

  Widget _formCard(BuildContext context, {required bool wide}) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(KbSpace.radiusLg),
          border: Border.all(color: KbColors.border),
          boxShadow: KbShadows.raised,
        ),
        padding: EdgeInsets.all(wide ? 36 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
                _forgot
                    ? 'Reset your password'
                    : _tab == 0
                        ? 'Welcome back'
                        : 'Create your account',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: KbSpace.xs),
            Text(
                _forgot
                    ? 'For residents: get a code by SMS on your registered number.'
                    : _tab == 0
                        ? 'Sign in to continue to KaBarangay.'
                        : 'For residents of Barangay San Andres, Panaon.',
                style: const TextStyle(color: KbColors.textMuted, fontSize: 15)),
            const SizedBox(height: KbSpace.lg),
            if (_forgot)
              ForgotPasswordForm(
                onCancel: () => setState(() => _forgot = false),
                onDone: (mobile, message) => setState(() {
                  _forgot = false;
                  _tab = 0;
                  _prefillUsername = mobile;
                  _successMessage = message;
                }),
              )
            else ...[
            _Tabs(
              selected: _tab,
              onChanged: (i) => setState(() {
                _tab = i;
                _successMessage = null;
              }),
            ),
            const SizedBox(height: KbSpace.lg),
            AnimatedSwitcher(
              duration: KbMotion.normal,
              switchInCurve: KbMotion.curve,
              child: _tab == 0
                  ? SignInForm(
                      key: ValueKey('in-$_prefillUsername'),
                      initialUsername: _prefillUsername,
                      successMessage: _successMessage,
                      onForgotPassword: () => setState(() {
                        _forgot = true;
                        _successMessage = null;
                      }),
                    )
                  : RegisterForm(key: const ValueKey('reg'), onRegistered: _onRegistered),
            ),
            ],
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      return Scaffold(
        body: Row(children: [
          const Expanded(flex: 11, child: _Hero()),
          Expanded(
            flex: 10,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(KbSpace.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: _formCard(context, wide: true),
                ),
              ),
            ),
          ),
        ]),
      );
    }
    // Phones: branded header with the form card overlapping it.
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: KbColors.heroGradient),
            padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 32, 24, 72),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const KbLogo(size: 44),
              const SizedBox(height: 22),
              const Text('Serbisyo sa barangay,\nmas duol sa katawhan.',
                  style: TextStyle(
                      color: Colors.white, fontSize: 24, height: 1.2,
                      fontWeight: FontWeight.w800, letterSpacing: -0.3)),
              const SizedBox(height: 8),
              Text('Report concerns, request documents and get announcements.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 14.5)),
            ]),
          ),
          Transform.translate(
            offset: const Offset(0, -44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: _formCard(context, wide: false),
              ),
            ),
          ),
        ]),
      ),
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
    (Icons.sms_outlined, 'No internet? You can still text your barangay'),
  ];

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(gradient: KbColors.heroGradient),
        child: Stack(children: [
          Positioned(
            right: -120,
            top: -120,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: KbColors.teal500.withValues(alpha: 0.08)),
            ),
          ),
          Positioned(
            left: -80,
            bottom: -140,
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.06), width: 40)),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const KbLogo(size: 52),
                    const SizedBox(height: 56),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: KbColors.teal500.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text('BARANGAY E-SERVICES',
                          style: TextStyle(
                              color: KbColors.teal500, fontSize: 12, letterSpacing: 1.4,
                              fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 18),
                    const Text('Serbisyo sa barangay,\nmas duol sa katawhan.',
                        style: TextStyle(
                            color: Colors.white, fontSize: 44, height: 1.12,
                            letterSpacing: -1, fontWeight: FontWeight.w800)),
                    const SizedBox(height: KbSpace.md),
                    Text(
                        'Concerns, document requests and announcements for Barangay San Andres, '
                        'Panaon, in one place.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 17, height: 1.5)),
                    const SizedBox(height: 40),
                    for (final (icon, text) in _points)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                        ),
                        child: Row(children: [
                          KbIconTile(icon, color: KbColors.teal500, size: 36),
                          const SizedBox(width: 14),
                          Flexible(
                            child: Text(text,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
                          ),
                        ]),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ]),
      );
}
