// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthArtworkParts on _AuthPageState {
  Widget _featureSourceAuth() {
    final values = <String, String?>{};
    final overlays = <Widget>[];
    final actions = <SceneAction>[];
    final textWidths = <String, double>{};
    final fitTexts = <String>{};
    void action(
        String label,
        double x,
        double y,
        double w,
        double h,
        VoidCallback callback,
        ) => actions.add(
      SceneAction(label, Rect.fromLTWH(x, y, w, h), busy ? null : callback),
    );
    void field(
        TextEditingController controller,
        String value,
        Rect rect, {
          required String label,
          String? hint,
          bool secret = false,
          bool inset = false,
          bool bold = false,
          TextInputType? keyboard,
          String? Function(String?)? validator,
          double? textLeft,
          double? topPadding,
          double? fontSize,
        }) {
      values[value] = null;
      overlays.add(
        sourceInput(
          controller,
          rect,
          label: label,
          hint: hint,
          secret: secret,
          inset: inset,
          bold: bold,
          keyboard: keyboard,
          validator: validator,
          textLeft: textLeft,
          topPadding: topPadding,
          fontSize: fontSize,
        ),
      );
    }

    void backAction({double y = 44, String next = 'login'}) =>
        action('Back', 20, y, 44, 44, () => go(next));
    if (!manager) {
      switch (widget.stage) {
        case 'welcome':
          action(
            'Create Account',
            22,
            698,
            346,
            54,
                () => go('create-account'),
          );
          action('Sign In', 22, 764, 346, 52, () => go('login'));
          break;
        case 'splash':
          break;
        case 'login':
          field(
            email,
            'Rider ID or phone number',
            const Rect.fromLTWH(40, 352, 310, 54),
            label: 'Rider ID or phone number',
            hint: 'Rider ID or phone number',
            validator: requiredField,
            textLeft: 50,
          );
          field(
            password,
            'Password',
            const Rect.fromLTWH(40, 418, 310, 54),
            label: 'Password',
            hint: 'Password',
            secret: true,
            validator: passwordField,
            textLeft: 50,
          );
          action('Show password', 310, 420, 40, 48, () => reveal(password));
          action(
            'Forgot password?',
            226,
            482,
            132,
            44,
                () => go('forgot-password'),
          );
          action('Sign in', 40, 528, 310, 56, () => run(signIn));
          action(
            'Create account',
            215,
            685,
            125,
            44,
                () => go('create-account'),
          );
          break;
        case 'create-account':
          backAction(next: 'welcome');
          final rows = [
            (name, 'Ahmed Al-Harbi', 'Full name'),
            (national, '1XXXXXXXXX', 'National ID / Iqama number'),
            (license, 'XXXXXXXXXX', 'Driving license number'),
            (phone, '+966 5XXXXXXXX', 'Mobile number'),
            (email, 'ahmed@example.com', 'Email address'),
            (password, '••••••••••', 'Password'),
            (confirm, '••••••••••', 'Confirm password'),
          ];
          for (var i = 0; i < rows.length; i++) {
            final item = rows[i];
            field(
              item.$1,
              item.$2,
              Rect.fromLTWH(22, 172 + i * 54, 346, 48),
              label: item.$3,
              inset: true,
              bold: true,
              secret: i >= 5,
              keyboard: i == 4
                  ? TextInputType.emailAddress
                  : i == 3
                  ? TextInputType.phone
                  : TextInputType.text,
              validator: i == 0 || i == 3
                  ? requiredField
                  : i == 4
                  ? emailField
                  : i == 5
                  ? riderRegistrationPassword
                  : i == 6
                  ? (value) =>
              value == password.text ? null : 'Passwords do not match'
                  : null,
            );
          }
          action('Show password', 320, 442, 40, 48, () => reveal(password));
          action(
            'Show confirm password',
            320,
            496,
            40,
            48,
                () => reveal(confirm),
          );
          action(
            'I agree to the Terms of Use and Privacy Policy',
            20,
            640,
            28,
            40,
                () => _applyViewUpdate(() => agreed = !agreed),
          );
          action(
            'Terms of Use',
            137,
            640,
            88,
            40,
                () => unavailable('The terms document has not been provided.'),
          );
          action(
            'Privacy Policy',
            250,
            640,
            102,
            40,
                () => unavailable('The privacy policy has not been provided.'),
          );
          if (!agreed) {
            overlays.add(
              Positioned(
                left: 22,
                top: 648,
                width: 22,
                height: 22,
                child: Container(
                  decoration: BoxDecoration(
                    color: RiderC.bg,
                    border: Border.all(color: C.purple),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            );
          }
          if (!fixture) {
            final met = [
              password.text.length >= 8,
              RegExp('[A-Z]').hasMatch(password.text),
              RegExp('[0-9]').hasMatch(password.text),
            ];
            for (var i = 0; i < 3; i++) {
              if (!met[i]) {
                overlays.add(
                  Positioned(
                    left: 36,
                    top: 570 + i * 22,
                    width: 16,
                    height: 16,
                    child: Container(
                      color: RiderC.pale,
                      child: const Icon(
                        Icons.circle_outlined,
                        size: 16,
                        color: RiderC.muted,
                      ),
                    ),
                  ),
                );
              }
            }
          }
          action('Create account', 22, 690, 346, 56, () => run(register));
          action('Sign in', 250, 758, 70, 44, () => go('login'));
          break;
        case 'forgot-password':
          backAction(next: passwordBack);
          field(
            email,
            'ahmed@example.com',
            const Rect.fromLTWH(22, 323, 346, 55),
            label: 'Email address',
            inset: true,
            bold: true,
            validator: emailField,
            keyboard: TextInputType.emailAddress,
            topPadding: 24,
          );
          action('Send Reset Link', 22, 404, 346, 56, () => run(resetPassword));
          action('Sign in', 250, 474, 70, 44, () => go('login'));
          break;
        case 'email-sent':
          backAction();
          values['ahmed@example.com'] = fixture
              ? 'ahmed@example.com'
              : email.text;
          action('Back to Sign in', 22, 474, 346, 56, () => go('login'));
          action(
            'Resend',
            244,
            539,
            72,
            44,
                () => unavailable('Password recovery is not connected.'),
          );
          break;
        case 'verify-phone':
          backAction(y: 46, next: 'create-account');
          for (var i = 0; i < 6; i++) {
            final x = [26.0, 84.0, 142.0, 200.0, 258.0, 314.0][i];
            field(
              otp[i],
              '482719'[i],
              Rect.fromLTWH(x, 470, 48, 60),
              label: 'Verification digit ${i + 1}',
              bold: true,
              keyboard: TextInputType.number,
              textLeft: 16,
              topPadding: 14,
              fontSize: 24,
            );
          }
          if (!fixture) values['+966 5XXXXXXXX'] = widget.state.phone;
          action(
            'Resend (00:52)',
            218,
            550,
            130,
            44,
                () => unavailable('SMS verification is not connected.'),
          );
          action(
            'Change phone number',
            108,
            585,
            180,
            44,
                () => go('create-account'),
          );
          action(
            'Verify',
            22,
            766,
            346,
            56,
                () => fixture
                ? go('link-company')
                : unavailable('SMS verification is not connected.'),
          );
          break;
        case 'link-company':
          backAction(
            y: 46,
            next: fromMyCompanies ? 'my-companies' : 'create-account',
          );
          field(
            code,
            'HS001',
            const Rect.fromLTWH(22, 484, 346, 58),
            label: 'Company code',
            bold: true,
            textLeft: 22,
            topPadding: 20,
            fontSize: 18,
            validator: requiredField,
          );

          if (error != null) {
            overlays.add(
              Positioned(
                left: 22,
                top: 544,
                width: 346,
                child: Text(
                  error!,
                  style: type(12, color: C.red),
                ),
              ),
            );
          }

          action(
            'Verify & Add',
            22,
            766,
            346,
            56,
                () => run(() async {
              if (fixture) {
                go('company-linked');
                return;
              }
              if (!form.currentState!.validate()) {
                unavailable(error ?? 'Enter the company code.');
                return;
              }
              final draft = widget.state.riderRegistrationDraft;

              if (widget.state.token.isEmpty && draft.isNotEmpty) {
                await widget.state.authenticate(
                  role: 'rider',
                  name: draft['name']!,
                  email: draft['email']!,
                  password: draft['password']!,
                  phone: draft['phone']!,
                  nationalId: draft['national'],
                  drivingLicense: draft['license'],
                  companyCode: code.text.trim(),
                );

                widget.state.riderRegistrationDraft.clear();

                widget.state.selectedEntity = {
                  ...widget.state.companyRecords.single,
                  'code': code.text.trim().toUpperCase(),
                };

                if (mounted) go('company-linked');
                return;
              }
              final company = await widget.state.api(
                '/companies/link',
                method: 'POST',
                body: {'code': code.text},
              );
              await widget.state.refreshWorkspace();
              widget.state.selectedEntity = {
                ...Map<String, dynamic>.from(company),
                'code': code.text.trim(),
              };
              if (mounted) go('company-linked');
            }),
          );
          break;
        case 'company-linked':
          if (!fixture) {
            final company = widget.state.selectedEntity;
            final companyName = company?['name']?.toString() ?? '';
            values['HungerStation'] = companyName;
            values['HS001'] = company?['code']?.toString() ?? '';
            values['H'] = companyName.isEmpty
                ? ''
                : companyName.substring(0, 1);
          }
          action(
            'Add Another Company',
            22,
            662,
            346,
            56,
                () => go('link-company'),
          );
          action('Continue', 22, 734, 346, 56,
                  () => go(fromMyCompanies ? 'my-companies' : 'connect-device'));
          break;
        case 'connect-device':
          values['Turn on your device'] = 'Turn on your motorcycle';
          action('Back', 20, 44, 44, 44, leaveConnectDevice);
          if (!fixture) {
            final device = devices.isEmpty ? null : devices.first;
            values['MERSAD-ESP32'] =
                device?['name']?.toString() ??
                    (busy ? 'Searching…' : 'No MERSAD device found');
            values['MAC: DC:A6:32:9F:B1:4C'] = device == null
                ? ''
                : 'ID: ${device['id']}';
          }
          action('Refresh devices', 332, 362, 44, 44, scanDevices);
          action('Select device', 22, 410, 346, 76, () {
            if (devices.isNotEmpty) {
              _applyViewUpdate(() => chosenDevice = devices.first['id']);
            }
          });
          action('Connect', 22, 750, 346, 56, () => run(connectDevice));
          break;
        case 'device-connected':
          backAction(y: 56, next: 'connect-device');
          if (!fixture) {
            final demo = widget.state.demoDevice;
            if (demo != null) values['MERSAD-ESP32'] = demo['name'];
            values['MAC: DC:A6:32:9F:B1:4C'] = demo != null
                ? 'ID: ${demo['device']}'
                : 'ID: ${widget.state.pairedDeviceId ?? ''}';
          }
          // Device name and ID stop before the "Connected" pill.
          textWidths['MERSAD-ESP32'] = 160;
          textWidths['MAC: DC:A6:32:9F:B1:4C'] = 160;
          fitTexts.add('MERSAD-ESP32');
          action('Continue', 22, 722, 346, 56, () => go('home'));
          break;
      }
    } else {
      switch (widget.stage) {
        case 'login':
          field(
            email,
            'name@company.com',
            const Rect.fromLTWH(910, 390, 360, 48),
            label: 'Work email',
            hint: 'name@company.com',
            validator: emailField,
            keyboard: TextInputType.emailAddress,
            textLeft: 46,
          );
          field(
            password,
            'Enter your password',
            const Rect.fromLTWH(910, 470, 360, 48),
            label: 'Password',
            hint: 'Enter your password',
            secret: true,
            validator: passwordField,
            textLeft: 46,
          );
          action('Show password', 1224, 470, 46, 48, () => reveal(password));
          action(
            'Remember me',
            906,
            536,
            150,
            44,
                () => _applyViewUpdate(() => remember = !remember),
          );
          if (remember) {
            overlays.add(
              const Positioned(
                left: 910,
                top: 548,
                width: 20,
                height: 20,
                child: Icon(Icons.check, color: C.purple, size: 18),
              ),
            );
          }
          action(
            'Forgot password?',
            1144,
            536,
            135,
            44,
                () => go('forgot-password'),
          );
          action('Sign In', 910, 594, 360, 52, () => run(signIn));
          action(
            'Create account',
            1090,
            660,
            135,
            44,
                () => go('create-account'),
          );
          break;
        case 'create-account':
          field(
            name,
            'e.g. HungerStation',
            const Rect.fromLTWH(870, 252, 212, 48),
            label: 'Company name',
            hint: 'e.g. HungerStation',
            validator: requiredField,
            textLeft: 46,
          );
          field(
            registration,
            '10XXXXXXXX',
            const Rect.fromLTWH(1098, 252, 212, 48),
            label: 'Commercial registration no.',
            hint: '10XXXXXXXX',
            textLeft: 46,
            keyboard: TextInputType.number,
          );
          field(
            managerName,
            'Full name',
            const Rect.fromLTWH(870, 332, 212, 48),
            label: 'Manager full name',
            hint: 'Full name',
            validator: requiredField,
            textLeft: 46,
          );
          field(
            phone,
            '+966 5X XXX XXXX',
            const Rect.fromLTWH(1098, 332, 212, 48),
            label: 'Phone number',
            hint: '+966 5X XXX XXXX',
            validator: requiredField,
            textLeft: 46,
            keyboard: TextInputType.phone,
          );
          field(
            email,
            'name@company.com',
            const Rect.fromLTWH(870, 412, 440, 48),
            label: 'Work email',
            hint: 'name@company.com',
            validator: emailField,
            textLeft: 46,
            keyboard: TextInputType.emailAddress,
          );
          field(
            password,
            'Min. 8 characters',
            const Rect.fromLTWH(870, 492, 212, 48),
            label: 'Password',
            hint: 'Min. 8 characters',
            secret: true,
            validator: passwordField,
            textLeft: 46,
          );
          field(
            confirm,
            'Repeat password',
            const Rect.fromLTWH(1098, 492, 212, 48),
            label: 'Confirm password',
            hint: 'Repeat password',
            secret: true,
            validator: (value) =>
            value == password.text ? null : 'Passwords do not match',
            textLeft: 46,
          );
          action('Show password', 1038, 492, 44, 48, () => reveal(password));
          action(
            'Show confirm password',
            1266,
            492,
            44,
            48,
                () => reveal(confirm),
          );
          action(
            'I agree to the Terms and Privacy Policy',
            866,
            558,
            32,
            44,
                () => _applyViewUpdate(() => agreed = !agreed),
          );
          action(
            'Terms',
            982,
            558,
            45,
            44,
                () => unavailable('The terms document has not been provided.'),
          );
          action(
            'Privacy Policy',
            1050,
            558,
            110,
            44,
                () => unavailable('The privacy policy has not been provided.'),
          );
          if (!agreed) {
            overlays.add(
              Positioned(
                left: 870,
                top: 570,
                width: 20,
                height: 20,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: C.purple),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            );
          }
          action('Create Account', 870, 678, 440, 52, () => run(register));
          action('Sign in', 1148, 736, 70, 44, () => go('login'));
          break;
        case 'forgot-password':
          field(
            email,
            'name@company.com',
            const Rect.fromLTWH(896, 460, 388, 48),
            label: 'Work email',
            hint: 'name@company.com',
            validator: emailField,
            textLeft: 46,
            keyboard: TextInputType.emailAddress,
          );
          action(
            'Send Reset Link',
            896,
            540,
            388,
            50,
                () => run(resetPassword),
          );
          action('Back to Sign in', 1012, 612, 155, 44, () => go('login'));
          break;
        case 'email-sent':
          if (!fixture) values['name@company.com'] = email.text;
          action('Back to Sign in', 896, 532, 388, 50, () => go('login'));
          action(
            'Resend',
            1142,
            595,
            75,
            44,
                () => unavailable('Password recovery is not connected.'),
          );
          break;
        case 'under-review':
          if (!fixture) {
            values['usually takes 1–2 business days.'] =
            'Approval requires an administrator review.';
            values["We'll email you at name@company.com"] =
            'Approval status updates here.';
            final created = DateTime.tryParse(
              widget.state.accountCreatedAt ?? '',
            )?.toLocal();
            values['Today, 8:15 PM'] = created == null
                ? ''
                : '${created.year}-${created.month.toString().padLeft(2, '0')}-${created.day.toString().padLeft(2, '0')} ${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}';
          }
          action(
            'Back to Sign in',
            892,
            666,
            396,
            48,
                () => run(() async {
              if (!fixture) await widget.state.logout();
              if (mounted) go('login');
            }),
          );
          break;
        case 'company-code':
          if (!fixture) {
            values['MRS–JED–4821'] = widget.state.companyCode;
            values['MRS-JED-4821'] = widget.state.companyCode;
          }
          action(
            'Copy',
            1168,
            404,
            96,
            36,
                () => Clipboard.setData(
              ClipboardData(
                text: fixture ? 'MRS–JED–4821' : widget.state.companyCode,
              ),
            ),
          );
          action('Go to Dashboard', 892, 622, 396, 50, () => go('dashboard'));
          break;
      }
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: !manager && ['splash', 'welcome'].contains(widget.stage)
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: manager ? C.bg : RiderC.bg,
        body: Form(
          key: form,
          child: RiderScene(
            scene: 'auth-${widget.role}-${widget.stage}',
            maxWidth: manager ? double.infinity : 460,
            values: values,
            overlays: overlays,
            actions: actions,
            textWidths: textWidths,
            fitTexts: fitTexts,
          ),
        ),
      ),
    );
  }
}
