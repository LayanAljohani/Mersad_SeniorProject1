// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthLoginParts on _AuthPageState {
  Future<void> _featureSignIn() async {
    if (fixture) {
      go(manager ? 'dashboard' : 'connect-device?from=login');
      return;
    }
    if (!manager) {
      _applyViewUpdate(() {
        loginSubmitted = true;
        loginError = null;
      });
      if (!(form.currentState?.validate() ?? false)) return;
      try {
        await widget.state.authenticate(
          role: widget.role,
          email: loginIdentifier(email.text),
          password: password.text,
          remember: true,
        );
      } catch (e) {
        if (mounted) _applyViewUpdate(() => loginError = readableError(e));
        return;
      }
      if (mounted && widget.state.lastError.startsWith('Biometric')) {
        unavailable(widget.state.lastError);
      }
      if (mounted) go('connect-device?from=login');
      return;
    }
    if (!form.currentState!.validate()) {
      unavailable(error ?? 'Check the highlighted account details.');
      return;
    }
    await widget.state.authenticate(
      role: widget.role,
      email: email.text.trim(),
      password: password.text,
      remember: manager ? remember : true,
    );
    if (mounted && widget.state.lastError.startsWith('Biometric')) {
      unavailable(widget.state.lastError);
    }
    if (mounted) {
      go(
        manager
            ? (widget.state.companyPending ? 'under-review' : 'dashboard')
            : 'connect-device?from=login',
      );
    }
  }

  Widget _featureRiderLogin() => Stack(
    children: [
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: SvgPicture.asset(
          'assets/artwork/login-footer.svg',
          width: 390,
          height: 143,
          fit: BoxFit.fill,
        ),
      ),
      Column(
        children: [
          const SizedBox(height: 18),
          Image.asset(logoAsset, width: 108, height: 102, fit: BoxFit.fill),
          const SizedBox(height: 14),
          Text('MERSAD', style: type(28, weight: FontWeight.w700, height: 1.2)),
          const SizedBox(height: 4),
          Text(
            'Rider Safety & Behavior Monitoring',
            style: type(13, color: RiderC.muted),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: SizedBox.shrink(),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: headline(
                        'Welcome back',
                        'Sign in to your account',
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 14),
                    input(
                      'Rider ID or phone number',
                      email,
                      icon: Icons.person_outline,
                      hint: 'Rider ID or phone number',
                      validator: requiredField,
                      gap: 12,
                    ),
                    input(
                      'Password',
                      password,
                      icon: Icons.lock_outline,
                      hint: 'Password',
                      secret: true,
                      validator: passwordField,
                      gap: 4,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: link(
                        'Forgot password?',
                            () => go('forgot-password'),
                        size: 13.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    button(busy ? 'Signing in…' : 'Sign in', () => run(signIn)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          footer(
            'Don’t have an account? ',
            'Create account',
                () => go('create-account'),
          ),
          const SizedBox(height: 70),
        ],
      ),
    ],
  );

  Widget _featureRiderSignIn() => Stack(
    children: [
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: SvgPicture.asset(
          'assets/artwork/login-footer.svg',
          height: 143,
          fit: BoxFit.fill,
        ),
      ),
      Column(
        children: [
          const SizedBox(height: 18),
          Image.asset(logoAsset, width: 108, height: 102, fit: BoxFit.fill),
          const SizedBox(height: 14),
          Text('MERSAD', style: type(28, weight: FontWeight.w700, height: 1.2)),
          const SizedBox(height: 4),
          Text(
            'Rider Safety & Behavior Monitoring',
            style: type(13, color: RiderC.muted),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Form(
                key: form,
                autovalidateMode: loginSubmitted
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: headline(
                        'Welcome back',
                        'Sign in to your account',
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 14),
                    registrationField(
                      'Email, Rider ID or phone number',
                      email,
                      icon: Icons.person_outline,
                      hint: 'Email, Rider ID or phone number',
                      validator: loginIdentifierField,
                      keyboard: TextInputType.emailAddress,
                      hintOnly: true,
                      radius: 18,
                    ),
                    registrationField(
                      'Password',
                      password,
                      icon: Icons.lock_outline,
                      hint: 'Password',
                      validator: loginPasswordField,
                      secret: true,
                      last: true,
                      hintOnly: true,
                      radius: 18,
                    ),
                    if (loginError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                        child: Text(
                          loginError!,
                          style: type(12, color: C.red),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: link(
                        'Forgot password?',
                            () => go('forgot-password'),
                        size: 13.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    button(busy ? 'Signing in…' : 'Sign in', () => run(signIn)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          footer(
            'Don’t have an account? ',
            'Create account',
                () => go('create-account'),
          ),
          const SizedBox(height: 150),
        ],
      ),
    ],
  );
}
