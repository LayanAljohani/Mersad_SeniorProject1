part of 'trip_state.dart';

class PlannedState implements TripState {
  const PlannedState();

  @override
  String get status => 'planned';

  @override
  bool get canStart => true;

  @override
  bool get canFinish => false;

  @override
  void start(DeliveryTrip context) {
    context.setState(const InProgressState());
  }

  @override
  void finish(DeliveryTrip context) {
    throw StateError('This trip has not started');
  }
}