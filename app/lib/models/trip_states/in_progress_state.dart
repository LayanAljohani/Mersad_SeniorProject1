part of 'trip_state.dart';

class InProgressState implements TripState {
  const InProgressState();

  @override
  String get status => 'active';

  @override
  bool get canStart => false;

  @override
  bool get canFinish => true;

  @override
  void start(DeliveryTrip context) {
    throw StateError('This trip is already in progress');
  }

  @override
  void finish(DeliveryTrip context) {
    context.setState(const CompletedState());
  }
}