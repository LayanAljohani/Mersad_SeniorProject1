import '../delivery_trip.dart';

part 'planned_state.dart';
part 'in_progress_state.dart';
part 'completed_state.dart';

/// Controls the legal lifecycle transitions of a single delivery trip.
abstract class TripState {
  const TripState();

  String get status;
  bool get canStart;
  bool get canFinish;

  void start(DeliveryTrip context);
  void finish(DeliveryTrip context);

  /// Reconstruct a state from persisted/API data without replaying actions.
  static TripState fromStatus(String status) {
    switch (status) {
      case 'planned':
        return const PlannedState();
      case 'active':
        return const InProgressState();
      case 'completed':
        return const CompletedState();
      default:
        throw ArgumentError.value(
            status, 'status', 'Unknown trip status'
        );
    }
  }
}