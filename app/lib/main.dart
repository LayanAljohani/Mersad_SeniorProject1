import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'features/authentication/auth_page.dart';
import 'features/rider/rider_page.dart';
import 'state/app_state.dart';
import 'core/ui.dart';

Future<void> main() => runMersad();

const entryRole = 'rider';

Future<void> runMersad() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.load();

  if (state.token.isNotEmpty && state.role != entryRole) {
    await state.logout();
  }

  runApp(MersadApp(state: state));

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (state.token.isNotEmpty) {
      await state.connectTelemetry();
    }

    if (state.activeTrip != null && state.gateway.supported) {
      try {
        await state.enablePhoneGps();
      } catch (e) {
        state.lastError = readableError(e);
      }

      if (state.pairedDeviceId != null) {
        try {
          await state.connectBluetooth(state.pairedDeviceId!);
        } catch (e) {
          state.lastError = readableError(e);
        }
      }
    }
  });
}

class MersadApp extends StatefulWidget {
  const MersadApp({
    super.key,
    required this.state,
    this.initialLocation,
  });

  final AppState state;
  final String? initialLocation;

  @override
  State<MersadApp> createState() => _MersadAppState();
}

class _MersadAppState extends State<MersadApp> {
  late final GoRouter router;
  final _authRevision = ValueNotifier<int>(0);

  late (String, String, String, String) _authSnapshot;

  (String, String, String, String) _readAuth() => (
  widget.state.token,
  widget.state.role,
  widget.state.userId,
  widget.state.companyStatus,
  );

  void _refreshAuth() {
    final current = _readAuth();

    if (current != _authSnapshot) {
      _authSnapshot = current;
      _authRevision.value++;
    }
  }

  @override
  void initState() {
    super.initState();

    const authScreens = {
      'login',
      'welcome',
      'splash',
      'create-account',
      'forgot-password',
      'change-password',
      'email-sent',
      'verify-phone',
      'link-company',
      'company-linked',
      'connect-device',
      'device-connected',
    };

    const productPages = {
      'splash',
      'welcome',
      'login',
      'create-account',
      'forgot-password',
      'change-password',
      'email-sent',
      'verify-phone',
      'link-company',
      'company-linked',
      'connect-device',
      'device-connected',
      'home',
      'my-trips',
      'trip-details',
      'route',
      'trip-in-progress',
      'trip-summary',
      'my-device',
      'my-companies',
      'profile',
      'edit-profile',
      'dashboard',
      'risky-events',
    };

    _authSnapshot = _readAuth();
    widget.state.addListener(_refreshAuth);

    router = GoRouter(
      refreshListenable: _authRevision,

      redirect: (context, route) {
        if (widget.state.previewMode) return null;

        final parts = route.uri.pathSegments;

        if (parts.length != 2 || parts.first != entryRole) {
          return null;
        }

        final screen = parts[1];

        if (!productPages.contains(screen)) {
          return null;
        }

        const publicPages = {
          'login',
          'welcome',
          'splash',
          'create-account',
          'forgot-password',
          'email-sent',
          'verify-phone',
        };

        final registeringRider =
            entryRole == 'rider' &&
                screen == 'link-company' &&
                widget.state.riderRegistrationDraft.isNotEmpty;

        if (!publicPages.contains(screen) &&
            !registeringRider &&
            (widget.state.token.isEmpty ||
                widget.state.role != entryRole)) {
          return '/$entryRole/login';
        }

        return null;
      },

      initialLocation:
      widget.initialLocation ??
          (entryRole == 'rider'
              ? '/rider/splash'
              : widget.state.token.isNotEmpty &&
              widget.state.role == entryRole
              ? '/manager/dashboard'
              : '/manager/login'),

      routes: [
        GoRoute(
          path: '/',
          redirect: (_, _) =>
          entryRole == 'manager'
              ? '/manager/login'
              : '/rider/splash',
        ),

        GoRoute(
          path: '/:role/:screen',

          builder: (context, s) {
            final role = s.pathParameters['role']!,
                screen = s.pathParameters['screen']!;

            if (role != entryRole ||
                !productPages.contains(screen)) {
              return const Scaffold(
                body: Center(
                  child: Text('Page not found'),
                ),
              );
            }

            // Provider confirmations are reachable only after a real provider
            // acceptance. No email/SMS provider is configured in this build.
            if (!widget.state.previewMode &&
                (screen == 'email-sent' ||
                    screen == 'verify-phone')) {
              return AuthPage(
                state: widget.state,
                role: role,
                stage: screen == 'email-sent'
                    ? 'forgot-password'
                    : widget.state.token.isEmpty
                    ? 'create-account'
                    : 'link-company',
              );
            }

            if (authScreens.contains(screen)) {
              const protected = {
                'change-password',
                'company-code',
                'under-review',
                'verify-phone',
                'link-company',
                'company-linked',
                'connect-device',
                'device-connected',
              };

              // Allow a new rider to link the first company
              // before the account is created.
              final registeringRider =
                  role == 'rider' &&
                      screen == 'link-company' &&
                      widget.state.riderRegistrationDraft.isNotEmpty;

              if (!widget.state.previewMode) {
                if (protected.contains(screen) &&
                    widget.state.token.isEmpty &&
                    !registeringRider) {
                  return AuthPage(
                    state: widget.state,
                    role: role,
                    stage: 'login',
                  );
                }

                if (screen == 'company-linked' &&
                    widget.state.companyRecords.isEmpty) {
                  return AuthPage(
                    state: widget.state,
                    role: role,
                    stage: 'link-company',
                  );
                }

                if (screen == 'device-connected' &&
                    !widget.state.deviceLinked &&
                    widget.state.demoDevice == null) {
                  return AuthPage(
                    state: widget.state,
                    role: role,
                    stage: 'connect-device',
                  );
                }
              }

              return AuthPage(
                key: ValueKey('$role/$screen'),
                state: widget.state,
                role: role,
                stage: screen,
              );
            }

            if (widget.state.token.isEmpty &&
                !widget.state.previewMode) {
              return AuthPage(
                state: widget.state,
                role: role,
                stage: 'login',
              );
            }

            return RiderPage(
              key: ValueKey('rider/$screen'),
              state: widget.state,
              screen: screen,
            );
          },
        ),
      ],

      errorBuilder: (_, s) => Scaffold(
        body: Center(
          child: Text('Page not found: ${s.uri.path}'),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant MersadApp oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.state != widget.state) {
      oldWidget.state.removeListener(_refreshAuth);
      widget.state.addListener(_refreshAuth);
    }

    _refreshAuth();
  }

  @override
  void dispose() {
    widget.state.removeListener(_refreshAuth);
    router.dispose();
    _authRevision.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'MERSAD',
    debugShowCheckedModeBanner: false,
    routerConfig: router,

    // The screens are drawn on a fixed 390pt design and scaled to the phone's
    // width. The phone's own font-size setting (Settings → Display → Text
    // Size) would grow the texts but not the boxes around them, so texts
    // overlapped on some phones. Every phone now draws the design's sizes.
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.noScaling,
        boldText: false,
      ),
      child: child ?? const SizedBox.shrink(),
    ),

    theme: ThemeData(
      useMaterial3: true,

      fontFamily:
      entryRole == 'manager' ? 'Plus Jakarta Sans' : 'Inter',

      colorScheme: ColorScheme.fromSeed(
        seedColor: C.purple,
        primary: C.purple,
        surface: Colors.white,
      ),

      scaffoldBackgroundColor: C.bg,

      textTheme: ThemeData.light().textTheme.apply(
        fontFamily:
        entryRole == 'manager' ? 'Plus Jakarta Sans' : 'Inter',
        bodyColor: C.ink,
        displayColor: C.ink,
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: C.ink,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 17,
        ),

        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: C.border),
        ),

        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: C.border),
        ),

        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: C.purple,
            width: 1.5,
          ),
        ),

        labelStyle: tx(13, color: C.muted),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: C.purple,
          foregroundColor: Colors.white,
          textStyle: tx(14, weight: FontWeight.w700),
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: C.purple,
          side: const BorderSide(color: C.purple),
          textStyle: tx(14, weight: FontWeight.w700),
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: C.pale,
        labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => tx(
            11,
            weight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: C.ink,
          ),
        ),
      ),
    ),
  );
}