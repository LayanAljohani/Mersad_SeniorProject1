// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderProfileParts on _RiderPageState {
  Future<void> _featureChoosePhoto() async {
    if (s.previewMode) return;
    final owner = s.userId, token = s.token;
    final selected = await ProfilePhoto.choose();
    if (mounted && owner == s.userId && token == s.token && selected != null) {
      _applyViewUpdate(() => avatarDraft = selected);
    }
  }

  Widget _featureProfile() {
    final values = <String, String?>{};
    final letters = <Widget>[];
    if (!s.previewMode) {
      values.addAll({
        // Initials and the company count are drawn centred below.
        'AH': null,
        'Ahmed Al-Harbi': s.riderName,
        'Rider ID: RD-20418': 'Rider ID: $riderId',
        '3': null,
      });
      if (s.avatarBase64 == null) {
        letters.add(circleLetter(
            62, 194, 27, initials(s.riderName), 20, Colors.white));
      }
      letters.add(circleLetter(311, 276, 12, '${s.companyRecords.length}',
          12.5, const Color(0xFF6D2BD9)));
    }
    return RiderScene(
      scene: 'profile',
      overlays: [
        ...letters,
        ?avatar(const Rect.fromLTWH(35, 167, 54, 54), s.avatarBase64),
      ],
      textWidths: const {'Ahmed Al-Harbi': 208, 'Rider ID: RD-20418': 208},
      values: values,
      actions: [
        back(),
        ...navigation(),
        action('Edit Profile', 318, 164, 44, 60, () => go('edit-profile')),
        action('My Companies', 22, 250, 346, 56, () => go('my-companies')),
        action(
          'Account Information',
          22,
          306,
          346,
          56,
              () => go('edit-profile'),
        ),
        action(
          'Change Password',
          22,
          362,
          346,
          56,
              () => go('change-password?from=profile'),
        ),
        action(
          'Notifications',
          22,
          418,
          346,
          56,
              () => run(() async {
            if (s.previewMode) return;
            if (!s.gateway.supported || !await Geolocator.openAppSettings()) {
              throw StateError(
                'Open MERSAD notification settings on your phone.',
              );
            }
          }),
        ),
        action(
          'About MERSAD',
          22,
          474,
          346,
          56,
              () => toast(context, 'MERSAD · Rider Safety & Behavior Monitoring'),
        ),
        action(
          'Logout',
          22,
          552,
          346,
          54,
              () => run(() async {
            await s.logout();
            if (mounted) go('login');
          }),
        ),
      ],
    );
  }

  Widget _featureEditProfile() => RiderScene(
    scene: 'edit-profile',
    values: {
      'AH': s.previewMode
          ? 'AH'
          : avatarDraft == null
          ? initials(s.riderName)
          : null,
      'Ahmed Al-Harbi': null,
      '+966 5XXXXXXXX': null,
      'ahmed@example.com': null,
      'R-20418': s.previewMode ? 'R-20418' : riderId,
    },
    overlays: [
      if (avatar(const Rect.fromLTWH(155, 118, 80, 80), avatarDraft)
      case final photo?) ...[
        photo,
        Positioned(
          left: 210.8,
          top: 176.2,
          width: 26,
          height: 26,
          child: SvgPicture.asset(
            'assets/artwork/rider/edit-profile-camera.svg',
            excludeFromSemantics: true,
          ),
        ),
      ],
      field(name, 'Full Name', 263),
      field(phone, 'Phone Number', 331, keyboard: TextInputType.phone),
      field(email, 'Email Address', 399, keyboard: TextInputType.emailAddress),
    ],
    actions: [
      back(),
      action('Change profile photo', 207, 173, 34, 34, () => run(choosePhoto)),
      action('Change Password', 22, 524, 346, 56, () => go('change-password?from=edit-profile')),
      action(
        'Save Changes',
        22,
        720,
        346,
        58,
            () => run(() async {
          if (name.text.trim().length < 2) {
            throw StateError('Enter your full name');
          }
          await s.updateProfile(
            name: name.text.trim(),
            phone: phone.text.trim(),
            email: email.text.trim(),
            photoBase64: avatarDraft,
          );
          if (mounted) go('profile');
        }),
      ),
    ],
  );
}
