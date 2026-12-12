import 'trip_states/trip_state.dart';

class DeliveryTrip {
  DeliveryTrip(
      this.id,
      this.company,
      this.pickup,
      this.destination,
      this.distance, {
        bool complete = false,
        String status = 'planned',
        this.captureTransport = 'ble',
        this.speedLimitKph,
        Map<String, dynamic>? rawRecord,
      }) : _state = TripState.fromStatus(
      complete ? 'completed' : status
  ),
        record = Map<String, dynamic>.from(rawRecord ?? {});

  final String id, company, pickup, destination;
  final double distance;
  final double? speedLimitKph;
  final Map<String, dynamic> record;

  Map<String, dynamic> get rawRecord => record;

  double? get estimatedDistanceM =>
      (record['estimated_distance_m'] as num?)?.toDouble();

  double? get estimatedDurationS =>
      (record['estimated_duration_s'] as num?)?.toDouble();

  double? get destinationLatitude =>
      (record['destination_latitude'] as num?)?.toDouble();

  double? get destinationLongitude =>
      (record['destination_longitude'] as num?)?.toDouble();

  bool get hasDestinationCoordinates =>
      destinationLatitude != null &&
          destinationLongitude != null;

  TripState _state;

  TripState get state => _state;

  String get status => _state.status;

  bool get complete => status == 'completed';

  void setState(TripState state) {
    _state = state;
  }

  void start() => _state.start(this);

  void finish() => _state.finish(this);

  /// Restore server/local state without starting or stopping device services.
  void restoreState(String status) {
    setState(TripState.fromStatus(status));
  }

  final String captureTransport;

  String? riderId, riderName;

  Map<String, dynamic> toJson() => {
    ...record,
    'id': id,
    'company': company,
    'pickup': pickup,
    'destination': destination,
    'distance_m': distance * 1000,
    'state': status,
    'capture_transport': captureTransport,
    'speed_limit_kph': speedLimitKph,
    'rider_id': riderId,
    'rider': riderName,
  };

  factory DeliveryTrip.fromJson(Map<String, dynamic> j) {
    final trip = DeliveryTrip(
      j['id'],
      j['company'] ?? 'Personal trip',
      j['pickup'],
      j['destination'],
      (j['distance_m'] as num).toDouble() / 1000,
      complete: j['state'] == 'completed',
      status: j['state'],
      captureTransport: j['capture_transport'] ?? 'ble',
      speedLimitKph: (j['speed_limit_kph'] as num?)?.toDouble(),
      rawRecord: j,
    );

    trip.riderId = j['rider_id'];
    trip.riderName = j['rider'];

    return trip;
  }
}