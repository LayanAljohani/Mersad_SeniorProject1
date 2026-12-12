// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../auth_page.dart';

extension _AuthOnboardingParts on _AuthPageState {
  Widget _featureWelcome() => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: const Color(0xFF18083E),
      body: LayoutBuilder(
        builder: (context, c) {
          final width = math.min(430.0, c.maxWidth), scale = width / 390;
          return Center(
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(
                child: Stack(
                  children: [
                    SizedBox(
                      height: 560 * scale,
                      width: width,
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: SvgPicture.asset(
                          'assets/artwork/welcome-hero.svg',
                          width: 390,
                          height: 560,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 290 * scale,
                      left: 0,
                      right: 0,
                      child: FittedBox(
                        fit: BoxFit.fitWidth,
                        child: SvgPicture.asset(
                          'assets/artwork/welcome-rider.svg',
                          width: 390,
                          height: 205,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 56 * scale,
                      left: 22 * scale,
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Image.asset(logoAsset, fit: BoxFit.fill),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'MERSAD',
                            style: txRider(
                              20,
                              weight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        SizedBox(height: 524 * scale),
                        Container(
                          width: width,
                          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(34),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 48,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: RiderC.border,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 48),
                              Text(
                                'A smart solution to monitor rider behavior\nand improve delivery safety.',
                                textAlign: TextAlign.center,
                                style: txRider(
                                  16,
                                  color: const Color(0xFF5A5670),
                                  height: 1.625,
                                ),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var i = 0; i < 4; i++)
                                    Container(
                                      width: i == 0 ? 22 : 8,
                                      height: 8,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: i == 0
                                            ? C.purple
                                            : const Color(0xFFD8D0EE),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 22),
                              button(
                                'Create Account',
                                    () => go('create-account'),
                                height: 54,
                              ),
                              const SizedBox(height: 12),
                              button(
                                'Sign In',
                                    () => go('login'),
                                outlined: true,
                                height: 54,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _featureSplash() => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: const Color(0xFF18083E),
      body: LayoutBuilder(
        builder: (context, c) => Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -.2),
                    radius: 1,
                    colors: [Color(0xFF713ADD), Color(0xFF190942)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SvgPicture.asset(
                'assets/artwork/welcome-hero.svg',
                fit: BoxFit.fill,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 60,
              child: SvgPicture.asset(
                'assets/artwork/welcome-rider.svg',
                width: 390,
                height: 205,
                fit: BoxFit.fitWidth,
              ),
            ),
            Positioned(
              top: 225,
              left: 0,
              right: 0,
              child: Column(
                children: [
                  Container(
                    width: 150,
                    height: 150,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: const Color(0xFFDCCFFF),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(39),
                    ),
                    child: Image.asset(logoAsset, fit: BoxFit.fill),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'MERSAD',
                    style: txRider(
                      40,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Rider Safety & Behavior Monitoring',
                    style: txRider(14, color: const Color(0xFFD6CDF4)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
