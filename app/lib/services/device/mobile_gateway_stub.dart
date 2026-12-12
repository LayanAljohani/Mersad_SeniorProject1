class MobileGateway {
  bool get supported => false;
  bool get bleConnected => false;
  String? get connectedDeviceId => null;
  Map<String, dynamic>? phoneGps;
  String bleMessage = 'Use the iPhone app for Bluetooth';
  String locationMessage = 'Phone GPS is available in the mobile app';
  void Function(Map<String, dynamic>, DateTime, double?)? onRecord;
  void Function()? onChanged;
  Future<List<Map<String, dynamic>>> scan() async => [];
  Future<void> connect(String id) async => throw StateError(bleMessage);
  Future<void> startLocation({bool background = false}) async =>
      throw StateError(locationMessage);
  Future<void> stopLocation() async {}
  Future<void> disconnect() async {}
  Future<void> enqueue(
      String user,
      String trip,
      Map<String, dynamic> payload, {
        String kind = 'sample',
      }) async {}
  Future<List<Map<String, dynamic>>> pending(String user) async => [];
  Future<void> acknowledge(List<int> ids) async {}
  Future<int> pendingCount(String user) async => 0;
  Future<Set<String>> pendingFinishes(String user) async => {};
  Future<void> dispose() async {}
}
