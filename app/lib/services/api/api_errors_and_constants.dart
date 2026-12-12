part of '../../state/app_state.dart';

String readableError(Object e) => e
    .toString()
    .replaceFirst('Bad state: ', '')
    .replaceFirst('Exception: ', '');
const riderNames = [
  'Ahmed Al-Harbi',
  'Khalid Nasser',
  'Yousef Qahtani',
  'Omar Saleh',
  'Faisal Ahmed',
  'Abdullah Salem',
];
const eventTypes = [
  'Harsh Braking',
  'Sudden Acceleration',
  'Speeding',
  'Route Deviation',
];
const eventLocations = [
  'King Road',
  'Al-Balad',
  'Palestine Street',
  'Al-Hamra',
  'King Abdulaziz Rd.',
];

class ApiException implements Exception {
  const ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}