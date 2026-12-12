part of '../ui.dart';

String? fullNameField(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your full name';
  if (!RegExp(r'^[A-Za-z ]+$').hasMatch(v)) {
    return 'Full name must contain English letters only';
  }
  if (v.length < 2 || v.length > 100) return 'Use 2 to 100 characters';
  return null;
}

String? nationalIdField(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your National ID or Iqama number';
  if (!RegExp(r'^[0-9]{10}$').hasMatch(v)) return 'ID number must contain exactly 10 digits';
  if (!RegExp(r'^[12]').hasMatch(v)) return 'ID number must start with 1 or 2';
  return null;
}

String? drivingLicenseField(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your driving license number';
  if (!RegExp(r'^[0-9]{10}$').hasMatch(v)) return 'Driving license must contain exactly 10 digits';
  return null;
}

String? saudiMobileField(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your mobile number';
  // Riders often type the local 0 (05XXXXXXXX); accept it and drop it on save.
  if (!RegExp(r'^0?5[0-9]{8}$').hasMatch(v)) return 'Enter 9 digits starting with 5';
  return null;
}

/// Saudi mobile number in +966 form, from 5XXXXXXXX or 05XXXXXXXX.
String saudiMobile(String value) {
  final v = value.trim();
  return '+966${v.startsWith('0') ? v.substring(1) : v}';
}

/// Login accepts what the backend accepts: email, Rider ID (MR…) or mobile.
String? loginIdentifierField(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your email, Rider ID or phone number';
  if (v.contains('@')) return emailField(v);
  if (RegExp(r'^MR[0-9A-F]{6}$', caseSensitive: false).hasMatch(v)) return null;
  if (RegExp(r'^(\+966|0)?5[0-9]{8}$').hasMatch(v.replaceAll(RegExp(r'[\s-]'), ''))) {
    return null;
  }
  return 'Enter a valid email, Rider ID or phone number';
}

/// What to send to the backend for a login identifier.
String loginIdentifier(String value) {
  final v = value.trim();
  final digits = v.replaceAll(RegExp(r'[\s-]'), '');
  if (RegExp(r'^0?5[0-9]{8}$').hasMatch(digits)) return saudiMobile(digits);
  return v;
}

String? loginPasswordField(String? value) =>
    value == null || value.isEmpty ? 'Please enter your password' : null;

bool hasPasswordSymbol(String value) => RegExp(r'[^A-Za-z0-9\s]').hasMatch(value);

String? registrationPasswordField(String? value) {
  final v = value ?? '';
  if (v.length < 8 || v.length > 128) return 'Use 8 to 128 characters';
  if (!RegExp(r'[A-Z]').hasMatch(v)) return 'Include an uppercase letter';
  if (!RegExp(r'[a-z]').hasMatch(v)) return 'Include a lowercase letter';
  if (!RegExp(r'[0-9]').hasMatch(v)) return 'Include a number';
  if (!hasPasswordSymbol(v)) return 'Include a special character';
  return null;
}


String? requiredField(String? value) =>
    value == null || value.trim().isEmpty ? 'This field is required' : null;
String? emailField(String? value) =>
    value == null ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
        ? 'Enter a valid email address'
        : null;
String? passwordField(String? value) =>
    value == null || value.length < 8 ? 'Use at least 8 characters' : null;
// The app runs on material_ui's MaterialApp and Scaffold, so the message bar
// must come from material_ui too; Flutter's own one is never found.
