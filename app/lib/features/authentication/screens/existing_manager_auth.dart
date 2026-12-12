// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthManagerParts on _AuthPageState {
  Widget _featureManagerFrame() => Scaffold(
    backgroundColor: C.bg,
    body: LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 1100;
        final cardWidth = widget.stage == 'create-account'
            ? 520.0
            : widget.stage == 'login'
            ? 440.0
            : 460.0;
        final card = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cardWidth),
          child: Container(
            padding: EdgeInsets.all(
              widget.stage == 'login' || widget.stage == 'create-account'
                  ? 40
                  : 36,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
            ),
            child: managerContent(),
          ),
        );
        return Stack(
          children: [
            Positioned(
              right: -160,
              top: -200,
              child: Container(
                width: 480,
                height: 480,
                decoration: const BoxDecoration(
                  color: Color(0xFFF0EAFB),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              left: c.maxWidth * .4,
              bottom: -220,
              child: Container(
                width: 440,
                height: 440,
                decoration: const BoxDecoration(
                  color: Color(0xFFF1ECFC),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            if (wide)
              Positioned(
                left: 40,
                top: 40,
                bottom: 40,
                width: c.maxWidth / 2 - 20,
                child: managerHero(),
              ),
            Positioned.fill(
              left: wide ? c.maxWidth / 2 + 20 : 0,
              child: SafeArea(
                child: SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight:
                      c.maxHeight - MediaQuery.paddingOf(context).vertical,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 20 : 22,
                        vertical: wide ? 40 : 24,
                      ),
                      child: Center(child: card),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _featureManagerContent() {
    switch (widget.stage) {
      case 'login':
        return Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: badgeIcon(Icons.apartment_outlined),
              ),
              const SizedBox(height: 14),
              headline('Welcome back', 'Sign in to your company dashboard.'),
              const SizedBox(height: 28),
              input(
                'Work email',
                email,
                icon: Icons.mail_outline,
                hint: 'name@company.com',
                outside: true,
                validator: emailField,
                keyboard: TextInputType.emailAddress,
              ),
              input(
                'Password',
                password,
                icon: Icons.lock_outline,
                hint: 'Enter your password',
                outside: true,
                secret: true,
                validator: passwordField,
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 44,
                        child: Checkbox(
                          value: remember,
                          onChanged: (v) =>
                              _applyViewUpdate(() => remember = v ?? false),
                          side: const BorderSide(color: RiderC.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Remember me',
                        style: type(
                          13.5,
                          weight: FontWeight.w700,
                          color: C.muted,
                        ),
                      ),
                    ],
                  ),
                  link(
                    'Forgot password?',
                        () => go('forgot-password'),
                    size: 13.5,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              button(busy ? 'Signing in…' : 'Sign In', () => run(signIn)),
              const SizedBox(height: 16),
              footer(
                'New to MERSAD? ',
                'Create account',
                    () => go('create-account'),
              ),
            ],
          ),
        );
      case 'create-account':
        return managerRegister();
      case 'forgot-password':
        return Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: badgeIcon(Icons.key_outlined),
              ),
              const SizedBox(height: 18),
              headline(
                'Forgot password?',
                'Enter the work email registered with your MERSAD account and we will send you a link to reset your password.',
              ),
              const SizedBox(height: 20),
              input(
                'Work email',
                email,
                icon: Icons.mail_outline,
                hint: 'name@company.com',
                outside: true,
                validator: emailField,
                keyboard: TextInputType.emailAddress,
              ),
              const SizedBox(height: 24),
              button('Send Reset Link', () => run(resetPassword)),
              const SizedBox(height: 22),
              link('‹  Back to Sign in', () => go('login')),
            ],
          ),
        );
      case 'email-sent':
        return emailSent();
      case 'under-review':
        return reviewAccount();
      case 'company-code':
        return companyCode();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _featureManagerRegister() => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        headline(
          'Create your account',
          'Register your delivery company on MERSAD.',
          size: 28,
        ),
        const SizedBox(height: 26),
        LayoutBuilder(
          builder: (context, c) {
            Widget pair(Widget a, Widget b) => c.maxWidth >= 400
                ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: a),
                const SizedBox(width: 16),
                Expanded(child: b),
              ],
            )
                : Column(children: [a, b]);
            return Column(
              children: [
                pair(
                  input(
                    'Company name',
                    name,
                    hint: 'e.g. HungerStation',
                    icon: Icons.apartment_outlined,
                    outside: true,
                    validator: requiredField,
                  ),
                  input(
                    'Commercial registration no.',
                    registration,
                    hint: '10XXXXXXXX',
                    icon: Icons.badge_outlined,
                    outside: true,
                    keyboard: TextInputType.number,
                  ),
                ),
                pair(
                  input(
                    'Manager full name',
                    managerName,
                    hint: 'Full name',
                    icon: Icons.person_outline,
                    outside: true,
                    validator: requiredField,
                  ),
                  input(
                    'Phone number',
                    phone,
                    hint: '+966 5X XXX XXXX',
                    icon: Icons.phone_outlined,
                    outside: true,
                    validator: requiredField,
                    keyboard: TextInputType.phone,
                  ),
                ),
                input(
                  'Work email',
                  email,
                  hint: 'name@company.com',
                  icon: Icons.mail_outline,
                  outside: true,
                  validator: emailField,
                  keyboard: TextInputType.emailAddress,
                ),
                pair(
                  input(
                    'Password',
                    password,
                    hint: 'Min. 8 characters',
                    icon: Icons.lock_outline,
                    outside: true,
                    secret: true,
                    validator: passwordField,
                  ),
                  input(
                    'Confirm password',
                    confirm,
                    hint: 'Repeat password',
                    icon: Icons.lock_outline,
                    outside: true,
                    secret: true,
                    validator: (v) =>
                    v == password.text ? null : 'Passwords do not match',
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        terms(),
        const SizedBox(height: 12),
        notice('Your Company Code is issued after we verify your account.'),
        const SizedBox(height: 20),
        button(
          busy ? 'Creating account…' : 'Create Account',
              () => run(register),
        ),
        const SizedBox(height: 10),
        footer('Already have an account? ', 'Sign in', () => go('login')),
      ],
    ),
  );

  Widget _featureManagerHero() => ClipRRect(
    borderRadius: BorderRadius.circular(32),
    child: LayoutBuilder(
      builder: (context, c) => Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: -123 * c.maxWidth / 700,
            top: 0,
            width: 1012.7 * c.maxWidth / 700,
            height: c.maxHeight,
            child: Image.asset(districtMapAsset, fit: BoxFit.fill),
          ),
          if (widget.stage == 'login' || widget.stage == 'create-account')
            CustomPaint(painter: _HeroRoutes()),
          Positioned(
            left: 32,
            top: 32,
            child: Container(
              width: 170,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: const Brand(size: 16, markWidth: 52, markHeight: 32),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 180,
              padding: const EdgeInsets.fromLTRB(36, 45, 36, 22),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00FFFFFF), Colors.white],
                ),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Monitor rider safety\n',
                      style: tx(44, weight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: 'in real time.',
                      style: tx(44, weight: FontWeight.w700, color: C.purple),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _featureReviewAccount() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Center(child: badgeIcon(Icons.schedule_outlined, size: 84)),
      const SizedBox(height: 12),
      Text(
        'Account under review',
        textAlign: TextAlign.center,
        style: type(26, weight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Text(
        fixture
            ? 'We’re verifying your company details. This\nusually takes 1–2 business days.'
            : 'We’re verifying your company details.\nApproval requires an administrator review.',
        textAlign: TextAlign.center,
        style: type(13.5, color: C.muted, height: 1.5),
      ),
      const SizedBox(height: 30),
      for (final entry in [
        (
        'Account created',
        fixture ? 'Today, 8:15 PM' : (widget.state.accountCreatedAt ?? ''),
        ),
        ('Verifying company details', 'In progress'),
        ('Company Code issued', 'After verification'),
      ])
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            entry.$1 == 'Account created'
                ? Icons.check_circle
                : Icons.radio_button_checked,
            color: entry.$1 == 'Account created' ? C.green : C.purple,
          ),
          title: Text(entry.$1, style: type(14, weight: FontWeight.w700)),
          subtitle: Text(entry.$2, style: type(12.5, color: C.muted)),
        ),
      const SizedBox(height: 30),
      notice(
        fixture
            ? "We'll email you at name@company.com"
            : 'Approval status updates here.',
        icon: Icons.mail_outline,
      ),
      const SizedBox(height: 16),
      button(
        'Back to Sign in',
            () => run(() async {
          if (!fixture) await widget.state.logout();
          if (mounted) go('login');
        }),
        outlined: true,
      ),
    ],
  );

  Widget _featureCompanyCode() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      celebration(),
      Text(
        'Your company is verified',
        textAlign: TextAlign.center,
        style: type(26, weight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      Text(
        'Welcome to MERSAD. Here is your Company Code.',
        textAlign: TextAlign.center,
        style: type(13.5, color: C.muted),
      ),
      const SizedBox(height: 34),
      Text(
        'COMPANY CODE',
        style: type(11, weight: FontWeight.w700, color: C.muted),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: C.bg,
          border: Border.all(color: C.purple),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: SelectableText(
                fixture ? 'MRS-JED-4821' : widget.state.companyCode,
                style: type(25, weight: FontWeight.w700),
              ),
            ),
            FilledButton.icon(
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(
                    text: fixture ? 'MRS-JED-4821' : widget.state.companyCode,
                  ),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      notice(
        'How riders use it\n\n1   Share this code with your riders.\n2   They enter it in the MERSAD Rider App.\n3   Each rider is then linked to your company.',
      ),
      const SizedBox(height: 24),
      button('Go to Dashboard', () => go('dashboard')),
      const SizedBox(height: 18),
      Text(
        'You can find this code anytime in Settings.',
        textAlign: TextAlign.center,
        style: type(12.5, color: C.muted),
      ),
    ],
  );
}
