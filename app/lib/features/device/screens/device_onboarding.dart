// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../authentication/auth_page.dart';

extension _AuthDeviceParts on _AuthPageState {
  void _featureLeaveConnectDevice() {
    const riderPages = {'my-device', 'trip-details', 'route'};
    final source = GoRouterState.of(context).uri.queryParameters['from'];
    if (riderPages.contains(source)) {
      context.go('/${widget.role}/$source');
      return;
    }
    go(fromLogin ? 'login' : 'company-linked');
  }

  Future<void> _featureScanDevices() async {
    if (fixture) return;
    var found = <Map<String, dynamic>>[];
    String? scanError;
    try {
      found = await widget.state.scanBluetooth();
    } catch (e) {
      // Without Bluetooth (the simulator) only the sample motorcycles show.
      if (widget.state.gateway.supported) scanError = readableError(e);
    }
    if (!mounted) return;
    _applyViewUpdate(() {
      devices = [...AppState.demoMotorcycles, ...found];
      error = scanError;
      if (!devices.any((d) => d['id'] == chosenDevice)) chosenDevice = null;
    });
  }

  Future<void> _featureConnectDevice() async {
    if (fixture) {
      go('device-connected');
      return;
    }
    if (chosenDevice == null || !devices.any((d) => d['id'] == chosenDevice)) {
      _applyViewUpdate(() => error = 'Select an available device.');
      return;
    }
    if (isDemoDevice(chosenDevice)) {
      await widget.state.connectDemoDevice(chosenDevice!);
      if (mounted) go('device-connected');
      return;
    }
    await widget.state.connectBluetooth(chosenDevice!);
    try {
      await widget.state.enablePhoneGps();
    } catch (e) {
      if (mounted) _applyViewUpdate(() => error = readableError(e));
    }
    if (mounted) go('device-connected');
  }

  Widget _featureConnectPage() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: 'Back',
            onPressed: busy ? null : leaveConnectDevice,
            style: IconButton.styleFrom(backgroundColor: Colors.white),
            icon: const Icon(Icons.chevron_left, size: 27, color: RiderC.ink),
          ),
        ),
        const SizedBox(height: 10),
        headline(
          'Connect Device',
          'Link your MERSAD monitoring device\n(ESP32 + IMU) to your account.',
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFEEE8FA)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const Divider(height: 1, color: RiderC.pale),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: i < connectStep ? 1 : .4,
                  child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: i < connectStep ? C.purple : C.pale,
                        child: Text(
                          '${i + 1}',
                          style: type(
                            14,
                            weight: FontWeight.w700,
                            color: i < connectStep ? Colors.white : C.purple,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Icon(
                        [
                          Icons.power_settings_new,
                          Icons.bluetooth,
                          Icons.format_list_bulleted,
                        ][i],
                        color: C.purple,
                        size: 22,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          [
                            'Turn on your motorcycle',
                            'Enable Bluetooth on your phone',
                            'Select the device below',
                          ][i],
                          style: type(14, weight: FontWeight.w700),
                        ),
                      ),
                      if (i < connectStep - 1 || (i == 2 && chosenDevice != null))
                        const Icon(
                          Icons.check_circle,
                          color: Color(0xFF15904D),
                          size: 20,
                        )
                      else if (i == connectStep - 1 && i < 2)
                        const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: C.purple,
                          ),
                        ),
                    ],
                  ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Text('Available Devices', style: type(18, weight: FontWeight.w700)),
            const Spacer(),
            IconButton(
              tooltip: 'Refresh devices',
              onPressed: busy ? null : scanDevices,
              icon: const Icon(Icons.sync, color: C.purple, size: 26),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RadioGroup<String>(
          groupValue: chosenDevice,
          onChanged: (id) => _applyViewUpdate(() => chosenDevice = id),
          child: Column(
            children: [
              for (final device in connectStep >= 3 ? devices : const [])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                  color: Colors.white,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: device['id'] == chosenDevice
                          ? C.purple
                          : RiderC.border,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: RadioListTile<String>(
                    value: device['id'],
                    controlAffinity: ListTileControlAffinity.trailing,
                    secondary: CircleAvatar(
                      backgroundColor: C.pale,
                      child: Icon(
                        isDemoDevice(device['id'])
                            ? Icons.two_wheeler
                            : Icons.memory_outlined,
                        color: C.purple,
                        size: 22,
                      ),
                    ),
                    title: Text(
                      device['name'] ?? 'MERSAD-ESP32',
                      style: type(16, weight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      isDemoDevice(device['id'])
                          ? 'Device ID: ${device['device']}'
                          : '${fixture ? 'MAC' : 'ID'}: ${device['id']}',
                      style: type(11.5, color: RiderC.muted),
                    ),
                  ),
                  ),
                ),
            ],
          ),
        ),
        if (!fixture && (connectStep < 3 || devices.isEmpty))
          Text(
            connectStep < 3 ? 'Searching…' : 'No MERSAD device found.',
            style: type(13, color: RiderC.muted),
          ),
        const Spacer(),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: type(13, color: C.red)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: busy || chosenDevice == null ||
                !devices.any((d) => d['id'] == chosenDevice)
                ? null
                : () => run(connectDevice),
            style: FilledButton.styleFrom(
              backgroundColor: C.purple,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: Text(busy ? 'Please wait…' : 'Connect',
                style: type(
                  16,
                  weight: FontWeight.w700,
                  color: busy || chosenDevice == null ||
                          !devices.any((d) => d['id'] == chosenDevice)
                      ? const Color(0xFF9A94AE)
                      : Colors.white,
                )),
          ),
        ),
        const SizedBox(height: 8),
        link('Skip for now', () => go('home')),
        const SizedBox(height: 24),
      ],
    ),
  );

  Widget _featureConnectedPage() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        back(next: 'connect-device'),
        const SizedBox(height: 30),
        celebration(),
        const SizedBox(height: 16),
        Text(
          'Device Connected',
          textAlign: TextAlign.center,
          style: type(26, weight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Text(
          'Your monitoring device is now linked\nto your account.',
          textAlign: TextAlign.center,
          style: type(14.5, color: RiderC.muted, height: 1.5),
        ),
        const SizedBox(height: 32),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: C.pale,
                child: Icon(Icons.memory_outlined, color: C.purple),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.state.demoDevice?['name'] ?? 'MERSAD-ESP32',
                      style: type(16, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fixture
                          ? 'MAC: DC:A6:32:9F:B1:4C'
                          : widget.state.demoDevice != null
                          ? 'ID: ${widget.state.demoDevice!['device']}'
                          : 'ID: ${widget.state.pairedDeviceId ?? ''}',
                      style: type(11.5, color: RiderC.muted),
                    ),
                  ],
                ),
              ),
              const Badge('Connected', color: Color(0xFF15904D)),
            ],
          ),
        ),
        const Spacer(),
        button('Continue', () => go('home')),
        const SizedBox(height: 66),
      ],
    ),
  );
}
