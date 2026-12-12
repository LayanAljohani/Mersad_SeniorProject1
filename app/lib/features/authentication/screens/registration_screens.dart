// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthRegistrationParts on _AuthPageState {
  Future<void> _featureRegister() async {
    if (fixture) {
      go(manager ? 'under-review' : 'verify-phone');
      return;
    }

    if (!manager) {
      _applyViewUpdate(() => registrationSubmitted = true);

      final valid = form.currentState?.validate() ?? false;

      if (!valid) {
        showFirstError([
          (name, fullNameField),
          (national, nationalIdField),
          (license, drivingLicenseField),
          (phone, saudiMobileField),
          (email, emailField),
          (password, registrationPasswordField),
          (confirm, (v) => v == null || v.isEmpty || v != password.text ? '' : null),
        ]);
        return;
      }
      if (!agreed) return;
    } else if (!form.currentState!.validate()) {
      unavailable(error ?? 'Check the highlighted account details.');
      return;
    }

    if (!agreed) {
      unavailable('Please agree to the terms before continuing.');
      return;
    }

    if (!manager) {
      widget.state.riderRegistrationDraft = {
        'name': name.text.trim(),
        'national': national.text.trim(),
        'license': license.text.trim(),
        'phone': saudiMobile(phone.text),
        'email': email.text.trim(),
        'password': password.text,
        'confirm': confirm.text,
      };

      go('link-company');
      return;
    }

    await widget.state.authenticate(
      role: widget.role,
      email: email.text.trim(),
      password: password.text,
      name: manager ? managerName.text.trim() : name.text.trim(),
      phone: phone.text.trim(),
      companyName: manager ? name.text.trim() : null,
      nationalId: manager ? null : national.text.trim(),
      drivingLicense: manager ? null : license.text.trim(),
      commercialRegistration:
      manager ? registration.text.trim() : null,
    );

    if (mounted) {
      go(
        manager
            ? (widget.state.companyPending
            ? 'under-review'
            : 'company-code')
            : 'link-company',
      );
    }
  }

  Widget _featureRiderRegister() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      back(next: 'welcome'),
      const SizedBox(height: 16),
      headline('Create account', 'Create your rider account to get started with MERSAD.'),
      const SizedBox(height: 24),
      Form(key: form, autovalidateMode: registrationSubmitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Personal information', style: type(15, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          registrationField('Full name', name, icon: Icons.person_outline, hint: 'Enter your full name', validator: fullNameField),
          registrationField('National ID / Iqama', national, icon: Icons.badge_outlined, hint: '10 digits', validator: nationalIdField, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)]),
          registrationField('Driving license number', license, icon: Icons.credit_card_outlined, hint: '10 digits', validator: drivingLicenseField, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)]),
          registrationField('Mobile number', phone, icon: Icons.phone_outlined, hint: '5XXXXXXXX', validator: saudiMobileField, keyboard: TextInputType.phone, mobile: true, formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)]),
          const SizedBox(height: 8),
          Text('Account security', style: type(15, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          registrationField('Email address', email, icon: Icons.mail_outline, hint: 'name@example.com', validator: emailField, keyboard: TextInputType.emailAddress),
          registrationField('Password', password, icon: Icons.lock_outline, hint: 'Enter password', validator: registrationPasswordField, secret: true),
          if (password.text.isNotEmpty && registrationPasswordField(password.text) != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: RiderC.pale, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                passwordRule('8 to 128 characters', password.text.length >= 8 && password.text.length <= 128),
                passwordRule('One uppercase letter', RegExp('[A-Z]').hasMatch(password.text)),
                passwordRule('One lowercase letter', RegExp('[a-z]').hasMatch(password.text)),
                passwordRule('One special character', hasPasswordSymbol(password.text)),
                passwordRule('One number', RegExp('[0-9]').hasMatch(password.text)),
              ]),
            )),
          registrationField('Confirm password', confirm, icon: Icons.lock_outline, hint: 'Re-enter password', secret: true, last: true,
              validator: (v) => v == null || v.isEmpty ? 'Please confirm your password' : v != password.text ? 'Passwords do not match' : null),
          const SizedBox(height: 8),
          terms(),
          if (registrationSubmitted && !agreed) Text('Please agree to the terms before continuing.', style: type(12, color: C.red)),
          const SizedBox(height: 20),
          button(busy ? 'Creating account…' : 'Create account', () => run(register), height: 54),
          const SizedBox(height: 16),
          footer('Already have an account? ', 'Sign in', () => go('login')),
        ]),
      ),
    ]),
  );

  Widget _featurePhoneVerification() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        back(next: 'create-account'),
        const SizedBox(height: 22),
        headline(
          'Verify your phone',
          'We’ve sent a 6-digit verification code to',
        ),
        Text(
          fixture ? '+966 5XXXXXXXX' : widget.state.phone,
          style: type(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 32),
        const SizedBox(
          height: 220,
          child: Center(
            child: Icon(Icons.sms_outlined, size: 120, color: C.purple),
          ),
        ),
        const SizedBox(height: 30),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 6; i++)
              SizedBox(
                width: 46,
                height: 60,
                child: TextField(
                  controller: otp[i],
                  maxLength: 1,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: type(24, weight: FontWeight.w700),
                  decoration: const InputDecoration(
                    counterText: '',
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        footer(
          'Didn’t receive the code? ',
          'Resend (00:52)',
              () => unavailable('SMS verification is not connected.'),
        ),
        Center(child: link('Change phone number', () => go('create-account'))),
        const Spacer(),
        button(
          'Verify',
              () => fixture
              ? go('link-company')
              : unavailable('SMS verification is not connected.'),
        ),
        const SizedBox(height: 22),
      ],
    ),
  );
}
