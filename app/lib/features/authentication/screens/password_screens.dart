// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthPasswordParts on _AuthPageState {
  Future<void> _featureChangePassword() async {
    _applyViewUpdate(() {
      changePasswordSubmitted = true;
      changePasswordError = null;
    });
    if (!(form.currentState?.validate() ?? false)) return;
    _applyViewUpdate(() => busy = true);
    try {
      await widget.state.changePassword(currentPassword.text, password.text);
      if (!mounted) return;
      toast(context, 'Password updated. Other devices were signed out.');
      go(passwordBack);
    } catch (e) {
      if (mounted) _applyViewUpdate(() => changePasswordError = readableError(e));
    } finally {
      if (mounted) _applyViewUpdate(() => busy = false);
    }
  }

  Widget _featureChangePasswordPage() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Form(
      key: form,
      autovalidateMode: changePasswordSubmitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          back(next: passwordBack),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: badgeIcon(Icons.lock_outline, size: 64),
          ),
          const SizedBox(height: 24),
          headline(
            'Change password',
            'Enter your current password, then choose a new one. '
                'Other devices signed in to your account will be signed out.',
          ),
          const SizedBox(height: 28),
          registrationField(
            'Current password',
            currentPassword,
            icon: Icons.lock_outline,
            hint: 'Enter current password',
            secret: true,
            validator: (v) => (v ?? '').isEmpty
                ? 'Please enter your current password'
                : null,
          ),
          registrationField(
            'New password',
            password,
            icon: Icons.lock_reset_outlined,
            hint: 'Enter new password',
            secret: true,
            validator: (v) =>
                riderRegistrationPassword(v) ??
                (v == currentPassword.text
                    ? 'Choose a different new password'
                    : null),
          ),
          registrationField(
            'Confirm new password',
            confirm,
            icon: Icons.lock_reset_outlined,
            hint: 'Re-enter new password',
            secret: true,
            last: true,
            validator: (v) => (v ?? '').isEmpty
                ? 'Please confirm your new password'
                : v != password.text
                ? 'Passwords do not match'
                : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              'At least 8 characters, with an uppercase letter and a number.',
              style: type(12, color: RiderC.muted, height: 1.4),
            ),
          ),
          if (changePasswordError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                changePasswordError!,
                style: type(12.5, color: C.red),
              ),
            ),
          const SizedBox(height: 10),
          // Same purple pill as the Forgot password page's button.
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: busy ? null : changePassword,
              style: FilledButton.styleFrom(
                backgroundColor: C.purple,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              child: Text(
                busy ? 'Please wait…' : 'Update Password',
                style: type(16, weight: FontWeight.w700, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    ),
  );

  Future<void> _featureResetPassword() async {
    if (!form.currentState!.validate()) {
      unavailable(error ?? 'Check the highlighted account details.');
      return;
    }
    if (fixture) {
      go('email-sent');
      return;
    }
    unavailable(
      'Password recovery is not connected. Contact your company administrator.',
    );
  }

  Widget _featureEmailSent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Center(
        child: Container(
          width: manager ? 88 : 108,
          height: manager ? 88 : 108,
          padding: EdgeInsets.all(manager ? 13 : 16),
          decoration: const BoxDecoration(
            color: C.pale,
            shape: BoxShape.circle,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: C.purple,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.mail_outline,
              color: Colors.white,
              size: manager ? 30 : 34,
            ),
          ),
        ),
      ),
      SizedBox(height: manager ? 12 : 24),
      Text(
        'Check your email',
        textAlign: TextAlign.center,
        style: type(manager ? 28 : 26, weight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Text(
        manager
            ? 'We have sent a password reset link to'
            : "We've sent a password reset link to",
        textAlign: TextAlign.center,
        style: type(14, color: manager ? C.muted : RiderC.muted),
      ),
      Text(
        fixture
            ? (manager ? 'name@company.com' : 'ahmed@example.com')
            : email.text,
        textAlign: TextAlign.center,
        style: type(14, weight: FontWeight.w700),
      ),
      const SizedBox(height: 28),
      notice(
        'The link is valid for 30 minutes.',
        icon: Icons.schedule_outlined,
      ),
      const SizedBox(height: 30),
      button('Back to Sign in', () => go('login')),
      const SizedBox(height: 18),
      footer(
        manager ? 'Did not receive the email? ' : "Didn't receive the email? ",
        'Resend',
            () => unavailable('Password recovery is not connected.'),
        size: 13.5,
      ),
    ],
  );
}
