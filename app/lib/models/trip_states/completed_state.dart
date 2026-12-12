part of 'trip_state.dart';

class CompletedState implements TripState {
  const CompletedState();

  @override
  String get status => 'completed';

  @override
  bool get canStart => false;

  @override
  bool get canFinish => false;

  @override
  void start(DeliveryTrip context) {
    throw StateError('This trip is completed');
  }

  @override
  void finish(DeliveryTrip context) {
    throw StateError('This trip is completed');
  }
}