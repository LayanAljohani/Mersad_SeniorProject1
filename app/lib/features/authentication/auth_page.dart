import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../state/app_state.dart';
import '../../core/ui.dart';
import '../../core/widgets/rider_scene.dart';
import 'screens/splash_screen.dart';
import '../../core/widgets/success_check.dart';

part 'screens/password_screens.dart';
part '../device/screens/device_onboarding.dart';
part 'screens/login_screens.dart';
part 'screens/registration_screens.dart';
part 'screens/shared_artwork_flow.dart';
part 'screens/existing_manager_auth.dart';
part 'screens/rider_auth_frame.dart';
part '../company/screens/company_onboarding.dart';
part 'screens/onboarding_screens.dart';
part 'screens/manager_hero_painter.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    required this.state,
    required this.role,
    required this.stage,
  });
  final AppState state;
  final String role, stage;
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  void _applyViewUpdate(VoidCallback update) => setState(update);
  final form = GlobalKey<FormState>();
  final registrationScroll = ScrollController();
  bool registrationSubmitted = false;
  // Login uses the same verification pattern as Create Account: fields are
  // checked after the first submit, errors show under each field, and the
  // server's answer (e.g. wrong password) shows on the form, not in a toast.
  bool loginSubmitted = false;
  String? loginError;
  final fieldKeys = <TextEditingController, GlobalKey>{};

  /// Scrolls to the first field whose validator fails, so the rider sees it.
  void showFirstError(List<(TextEditingController, String? Function(String?))> fields) {
    for (final (controller, validator) in fields) {
      if (validator(controller.text) == null) continue;
      final target = fieldKeys[controller]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: .1,
          duration: const Duration(milliseconds: 300),
        );
      }
      return;
    }
  }
  final name = TextEditingController(),
      managerName = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      confirm = TextEditingController(),
      phone = TextEditingController(),
      code = TextEditingController(),
      national = TextEditingController(),
      license = TextEditingController(),
      registration = TextEditingController(),
      currentPassword = TextEditingController();
  final otp = List.generate(6, (_) => TextEditingController());
  bool remember = false, busy = false, agreed = true;
  String? error, chosenDevice;
  List<Map<String, dynamic>> devices = [];
  Timer? _splashTimer, _reviewTimer, _connectStepTimer;

  /// How many Connect Device steps are lit: 1 = turn on the device,
  /// 2 = enable Bluetooth, 3 = select a device (the list is shown).
  int connectStep = 1;
  bool get manager => widget.role == 'manager';
  bool get fixture => widget.state.previewMode;
  void go(String screen) {
    if (!manager && (screen == 'home' || screen == 'login')) {
      widget.state.riderRegistrationDraft.clear();
    }

    final keepSource = fromMyCompanies &&
        (screen == 'link-company' || screen == 'company-linked');
    // Connect Device and Device Connected remember the page that opened
    // them, so Back can return there.
    final source = GoRouterState.of(context).uri.queryParameters['from'];
    final keepDeviceSource = source != null &&
        !screen.contains('?') &&
        (screen == 'connect-device' || screen == 'device-connected');

    context.go(
      '/${widget.role}/$screen${keepSource ? '?from=my-companies' : keepDeviceSource ? '?from=$source' : ''}',
    );
  }
  bool get fromMyCompanies =>
      GoRouterState.of(context).uri.queryParameters['from'] == 'my-companies';
  // Change Password in the rider's settings opens the forgot-password page;
  // Back must return there, not to the login page.
  String get passwordBack {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    if (const {'profile', 'edit-profile'}.contains(from)) return from!;
    return widget.stage == 'change-password' ? 'profile' : 'login';
  }

  String? changePasswordError;
  bool changePasswordSubmitted = false;

  Future<void> changePassword() => _AuthPasswordParts(this)._featureChangePassword();

  Widget changePasswordPage() => _AuthPasswordParts(this)._featureChangePasswordPage();
  bool get fromLogin =>
      GoRouterState.of(context).uri.queryParameters['from'] == 'login';
  // Connect Device is reached after sign-up (from Company Linked), after
  // login, from My Device, or from a trip that needs the device.
  void leaveConnectDevice() => _AuthDeviceParts(this)._featureLeaveConnectDevice();
  TextStyle type(
      double size, {
        FontWeight weight = FontWeight.w400,
        Color? color,
        double? height,
      }) => (manager ? tx : txRider)(
    size,
    weight: weight,
    color: color ?? (manager ? C.ink : RiderC.ink),
  ).copyWith(height: height);
  @override
  void initState() {
    super.initState();
    agreed = fixture;
    if (!fixture &&
        !manager &&
        widget.stage == 'create-account' &&
        widget.state.riderRegistrationDraft.isNotEmpty) {

      final draft = widget.state.riderRegistrationDraft;

      name.text = draft['name'] ?? '';
      national.text = draft['national'] ?? '';
      license.text = draft['license'] ?? '';
      phone.text = (draft['phone'] ?? '')
          .replaceFirst(RegExp(r'^\+966'), '');
      email.text = draft['email'] ?? '';
      password.text = draft['password'] ?? '';
      confirm.text = draft['confirm'] ?? '';

      agreed = draft.isNotEmpty;
    }
    _scheduleSplash();
    if (!fixture && manager && widget.stage == 'under-review') {
      _reviewTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
        try {
          await widget.state.refreshCompanyStatus();
          if (mounted && !widget.state.companyPending) go('company-code');
        } catch (_) {
          /* Keep pending status on an unavailable network. */
        }
      });
    }
    password.addListener(() {
      if (mounted) setState(() {});
    });
    if (fixture) {
      if (!manager && widget.stage == 'create-account') {
        name.text = 'Ahmed Al-Harbi';
        national.text = '1XXXXXXXXX';
        license.text = 'XXXXXXXXXX';
        phone.text = '+966 5XXXXXXXX';
        email.text = 'ahmed@example.com';
        password.text = 'Demo123456';
        confirm.text = password.text;
      }
      if (widget.stage == 'forgot-password') {
        email.text = manager ? 'name@company.com' : 'ahmed@example.com';
      }
      if (widget.stage == 'link-company') code.text = 'HS001';
      if (widget.stage == 'verify-phone') {
        for (var i = 0; i < 6; i++) {
          otp[i].text = '482719'[i];
        }
      }
      if (widget.stage == 'connect-device') {
        devices = [
          {'id': 'DC:A6:32:9F:B1:4C', 'name': 'MERSAD-ESP32'},
        ];
        chosenDevice = devices.first['id'];
        connectStep = 3;
      }
    } else if (widget.stage == 'connect-device') {
      devices = [...AppState.demoMotorcycles];
      // Step 1: the rider turns on the motorcycle, which takes a few
      // seconds; only then does Bluetooth (step 2) and the device list
      // (step 3) follow.
      _connectStepTimer = Timer(const Duration(seconds: 5), () {
        if (!mounted) return;
        setState(() => connectStep = 2);
        _connectStepTimer = Timer(const Duration(milliseconds: 1200), () {
          if (mounted) setState(() => connectStep = 3);
        });
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scanDevices();
      });
    }
  }

  void _scheduleSplash() {
    _splashTimer?.cancel();
  }

  @override
  void didUpdateWidget(covariant AuthPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage || oldWidget.role != widget.role) {
      _scheduleSplash();
      // A fresh screen starts without the previous screen's error state.
      loginSubmitted = false;
      loginError = null;
      registrationSubmitted = false;
    }
  }

  @override
  void dispose() {
    registrationScroll.dispose();
    _splashTimer?.cancel();
    _reviewTimer?.cancel();
    _connectStepTimer?.cancel();
    for (final c in [
      currentPassword,
      name,
      managerName,
      email,
      password,
      confirm,
      phone,
      code,
      national,
      license,
      registration,
      ...otp,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      if (!manager && ['link-company', 'connect-device'].contains(widget.stage)) {
        error = null;
      }
    });    try {
      await action();
    } catch (e) {
      if (mounted) {
        if (!manager && ['link-company', 'connect-device'].contains(widget.stage)) {
          setState(() => error = readableError(e));
        } else {
          toast(context, readableError(e));
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void unavailable(String message) => toast(context, message);
  String? riderRegistrationPassword(String? value) {
    final basic = passwordField(value);
    if (basic != null) return basic;
    if (!RegExp('[A-Z]').hasMatch(value ?? '') ||
        !RegExp('[0-9]').hasMatch(value ?? '')) {
      return 'Include an uppercase letter and a number.';
    }
    return null;
  }

  Future<void> signIn() => _AuthLoginParts(this)._featureSignIn();

  Future<void> register() => _AuthRegistrationParts(this)._featureRegister();

  Future<void> resetPassword() => _AuthPasswordParts(this)._featureResetPassword();

  Future<void> scanDevices() => _AuthDeviceParts(this)._featureScanDevices();

  bool isDemoDevice(String? id) =>
      AppState.demoMotorcycles.any((d) => d['id'] == id);

  Future<void> connectDevice() => _AuthDeviceParts(this)._featureConnectDevice();

  Widget link(String label, VoidCallback action, {double size = 14}) =>
      TextButton(
        onPressed: busy ? null : action,
        style: TextButton.styleFrom(
          foregroundColor: C.purple,
          textStyle: type(size, weight: FontWeight.w700),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: const Size(44, 40),
        ),
        child: Text(label),
      );
  Widget footer(
      String prefix,
      String label,
      VoidCallback action, {
        double size = 14,
      }) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(prefix, style: type(size, color: manager ? C.muted : RiderC.muted)),
      link(label, action, size: size),
    ],
  );
  Widget back({String next = 'login'}) => Align(
    alignment: Alignment.centerLeft,
    child: SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        tooltip: 'Back',
        onPressed: () => go(next),
        style: IconButton.styleFrom(backgroundColor: Colors.white),
        icon: const Icon(Icons.chevron_left, size: 27, color: RiderC.ink),
      ),
    ),
  );
  Widget badgeIcon(IconData icon, {double size = 52}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: C.pale,
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(icon, color: C.purple, size: size * .45),
  );
  Widget headline(String title, String subtitle, {double? size}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: type(
          size ?? (manager ? 30 : 26),
          weight: FontWeight.w700,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        style: type(
          manager ? 14.5 : 13,
          color: manager ? C.muted : RiderC.muted,
          height: 1.45,
        ),
      ),
    ],
  );

  Widget input(
      String label,
      TextEditingController controller, {
        IconData? icon,
        String? hint,
        bool secret = false,
        bool inset = false,
        bool outside = false,
        String? Function(String?)? validator,
        TextInputType? keyboard,
        List<TextInputFormatter>? inputFormatters,
        String? prefixText,
        double gap = 8,
      }) => Field(
    label: label,
    controller: controller,
    icon: icon,
    hint: hint,
    password: secret,
    rider: !manager,
    insetLabel: inset,
    externalLabel: outside,
    showLabel: inset || outside,
    bottomGap: gap,
    validator: validator,
    keyboardType: keyboard,
    inputFormatters: inputFormatters,
    prefixText: prefixText,
  );

  Widget button(
      String label,
      VoidCallback action, {
        bool outlined = false,
        double? height,
      }) => PrimaryButton(
    label,
    onPressed: busy ? null : action,
    outlined: outlined,
    rider: !manager,
    height: height,
  );
  Widget notice(String message, {IconData icon = Icons.info_outline}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: C.pale,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: C.purple),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: type(
                  manager ? 13 : 12.5,
                  weight: FontWeight.w600,
                  color: C.purple,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      );
  Widget terms() => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      SizedBox(
        width: 22,
        height: 28,
        child: Checkbox(
          value: agreed,
          onChanged: (v) => setState(() => agreed = v ?? false),
          activeColor: C.purple,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          side: const BorderSide(color: RiderC.border),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'I agree to the ',
              style: type(
                13,
                color: manager ? C.muted : const Color(0xFF5A5670),
              ),
            ),
            _inline(
              manager ? 'Terms' : 'Terms of Use',
                  () => unavailable('The terms document has not been provided.'),
            ),
            Text(
              ' and ',
              style: type(
                13,
                color: manager ? C.muted : const Color(0xFF5A5670),
              ),
            ),
            _inline(
              'Privacy Policy',
                  () => unavailable('The privacy policy has not been provided.'),
            ),
          ],
        ),
      ),
    ],
  );
  Widget _inline(String text, VoidCallback action) => InkWell(
    onTap: action,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: type(13, weight: FontWeight.w700, color: C.purple),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (!manager && !fixture && widget.stage == 'splash') {
      return SplashScreen(
        onFinished: () {
          if (mounted) {
            go(
              widget.state.token.isNotEmpty &&
                  widget.state.role == 'rider'
                  ? 'home'
                  : 'welcome',
            );
          }
        },
      );
    }
    if (!manager &&
        !fixture &&
        (widget.stage == 'create-account' || widget.stage == 'login')) {
      return Scaffold(
        resizeToAvoidBottomInset: true,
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
            // Login keeps its footer art flush with the bottom edge.
            bottom: widget.stage != 'login',
            child: Scrollbar(
              controller: registrationScroll,
              thumbVisibility: widget.stage != 'login',
              interactive: true,
              child: ListView(
                controller: registrationScroll,
                primary: false,
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.only(bottom: widget.stage == 'login' ? 0 : 24),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: widget.stage == 'login'
                          ? riderSignIn()
                          : riderRegister(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Change Password has no artwork frame; it is built from the same parts
    // as the Forgot password page.
    if (!manager && widget.stage == 'change-password') {
      return Scaffold(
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
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: changePasswordPage(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    // Use native controls for live Bluetooth discovery, not static artwork.
    if (!manager && !fixture && widget.stage == 'connect-device') {
      return riderFrame();
    }
    if (!manager || MediaQuery.sizeOf(context).width >= 1100) {
      return sourceAuth();
    }

    if (!manager && widget.stage == 'welcome') return welcome();
    if (!manager && widget.stage == 'splash') return splash();

    return manager ? managerFrame() : riderFrame();
  }

  final Set<TextEditingController> revealed = {};
  Widget sourceInput(
      TextEditingController controller,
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
      }) => Positioned(
    left: rect.left,
    top: rect.top,
    width: rect.width,
    height: rect.height,
    child: Semantics(
      label: label,
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: secret && !revealed.contains(controller),
        autocorrect: !secret,
        enableSuggestions: !secret,
        textAlignVertical: TextAlignVertical.top,
        validator: (value) {
          final message = fixture ? null : validator?.call(value);
          if (message != null) error = message;
          return message;
        },
        errorBuilder: (_, _) => const SizedBox.shrink(),
        style: type(
          fontSize ?? (manager ? 14 : 15),
          weight: bold ? FontWeight.w700 : FontWeight.w400,
          height: 1,
        ),
        decoration: InputDecoration(
          isDense: true,
          isCollapsed: true,
          filled: false,
          fillColor: Colors.transparent,
          labelText: null,
          hintText: hint,
          hintStyle: type(
            fontSize ?? (manager ? 14 : 15),
            color: manager ? const Color(0xFFA19BB8) : RiderC.muted,
            height: 1,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          contentPadding: EdgeInsets.fromLTRB(
            textLeft ?? 48,
            topPadding ??
                (inset
                    ? 23
                    : manager
                    ? 16
                    : 18),
            secret ? 42 : 12,
            0,
          ),
        ),
      ),
    ),
  );
  void reveal(TextEditingController controller) => setState(() {
    if (!revealed.remove(controller)) revealed.add(controller);
  });
  Widget sourceAuth() => _AuthArtworkParts(this)._featureSourceAuth();

  Widget managerFrame() => _AuthManagerParts(this)._featureManagerFrame();
  Widget managerContent() => _AuthManagerParts(this)._featureManagerContent();

  Widget managerRegister() => _AuthManagerParts(this)._featureManagerRegister();
  Widget managerHero() => _AuthManagerParts(this)._featureManagerHero();
  Widget riderFrame() => _AuthRiderFrameParts(this)._featureRiderFrame();
  Widget riderContent() => _AuthRiderFrameParts(this)._featureRiderContent();

  Widget riderLogin() => _AuthLoginParts(this)._featureRiderLogin();


  Widget registrationField(
      String label,
      TextEditingController controller, {
        required IconData icon,
        required String hint,
        required String? Function(String?) validator,
        TextInputType? keyboard,
        List<TextInputFormatter>? formatters,
        bool secret = false,
        bool last = false,
        bool mobile = false,
        bool hintOnly = false,
        double radius = 14,
      }) {
    final hidden = secret && !revealed.contains(controller);

    return Padding(
      key: fieldKeys.putIfAbsent(controller, GlobalKey.new),
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        validator: validator,
        keyboardType: keyboard,
        inputFormatters: formatters,
        obscureText: hidden,
        autocorrect: !secret,
        enableSuggestions: !secret,
        textInputAction:
        last ? TextInputAction.done : TextInputAction.next,
        style: type(15),
        decoration: InputDecoration(
          labelText: hintOnly ? null : label,
          hintText: hint,
          floatingLabelBehavior: FloatingLabelBehavior.auto,
          labelStyle: type(13, color: RiderC.muted),
          hintStyle: type(hintOnly ? 15 : 13, color: RiderC.muted),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 17,
          ),
          prefixIcon: mobile
              ? Padding(
            padding:
            const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: RiderC.muted,
                ),
                const SizedBox(width: 8),
                Text(
                  '+966',
                  style: type(14, weight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 1,
                  height: 22,
                  color: RiderC.border,
                ),
              ],
            ),
          )
              : Icon(icon, size: 20, color: RiderC.muted),
          suffixIcon: secret
              ? IconButton(
            tooltip:
            hidden ? 'Show password' : 'Hide password',
            onPressed: () => setState(() {
              if (hidden) {
                revealed.add(controller);
              } else {
                revealed.remove(controller);
              }
            }),
            icon: Icon(
              hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
            ),
          )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
            borderSide: const BorderSide(color: RiderC.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
            borderSide: const BorderSide(
              color: C.purple,
              width: 1.5,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
            borderSide: const BorderSide(color: C.red),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
            borderSide: const BorderSide(
              color: C.red,
              width: 1.5,
            ),
          ),
          errorMaxLines: 4,
        ),
      ),
    );
  }

  // Old login look (logo + white card), with Create Account's verification:
  // small red error text under each field, red border, server errors on the form.
  Widget riderSignIn() => _AuthLoginParts(this)._featureRiderSignIn();

  Widget riderRegister() => _AuthRegistrationParts(this)._featureRiderRegister();


  Widget passwordRule(String label, bool valid) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(
          valid ? Icons.check_circle : Icons.circle_outlined,
          size: 16,
          color: valid
              ? const Color(0xFF15904D)
              : RiderC.muted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: type(12.5, color: const Color(0xFF5A5670)),
          ),
        ),
      ],
    ),
  );

  Widget emailSent() => _AuthPasswordParts(this)._featureEmailSent();
  Widget phoneVerification() => _AuthRegistrationParts(this)._featurePhoneVerification();
  Widget linkCompany() => _AuthCompanyParts(this)._featureLinkCompany();
  Widget celebration() => const SizedBox(
    height: 182,
    child: Center(child: SuccessCheck(size: 128)),
  );
  Widget linkedCompany() => _AuthCompanyParts(this)._featureLinkedCompany();
  Widget connectPage() => _AuthDeviceParts(this)._featureConnectPage();
  Widget connectedPage() => _AuthDeviceParts(this)._featureConnectedPage();
  Widget reviewAccount() => _AuthManagerParts(this)._featureReviewAccount();
  Widget companyCode() => _AuthManagerParts(this)._featureCompanyCode();
  Widget welcome() => _AuthOnboardingParts(this)._featureWelcome();
  Widget splash() => _AuthOnboardingParts(this)._featureSplash();
}

