// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthRiderFrameParts on _AuthPageState {
  Widget _featureRiderFrame() => Scaffold(
    backgroundColor: RiderC.bg,
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(.1, -1),
          radius: 1.2,
          colors: [Color(0xFFE9DFFD), RiderC.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            // Scrolls on every screen, even when the content fits.
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: IntrinsicHeight(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: riderContent(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _featureRiderContent() {
    switch (widget.stage) {
      case 'login':
        return riderLogin();
      case 'create-account':
        return riderRegister();
      case 'forgot-password':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              back(next: passwordBack),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: badgeIcon(Icons.key_outlined, size: 64),
              ),
              const SizedBox(height: 24),
              headline(
                'Forgot password?',
                "Enter the email address linked to your rider account and we'll send you a reset link.",
              ),
              const SizedBox(height: 28),
              Form(
                key: form,
                child: input(
                  'Email address',
                  email,
                  icon: Icons.mail_outline,
                  inset: true,
                  validator: emailField,
                  keyboard: TextInputType.emailAddress,
                ),
              ),
              const SizedBox(height: 18),
              button('Send Reset Link', () => run(resetPassword)),
              const SizedBox(height: 16),
              footer(
                'Remember your password? ',
                'Sign in',
                    () => go('login'),
                size: 13.5,
              ),
            ],
          ),
        );
      case 'email-sent':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [back(), const SizedBox(height: 70), emailSent()],
          ),
        );
      case 'verify-phone':
        return phoneVerification();
      case 'link-company':
        return linkCompany();
      case 'company-linked':
        return linkedCompany();
      case 'connect-device':
        return connectPage();
      case 'device-connected':
        return connectedPage();
      default:
        return const SizedBox.shrink();
    }
  }
}
