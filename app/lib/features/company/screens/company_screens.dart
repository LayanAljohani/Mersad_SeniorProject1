// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderCompanyParts on _RiderPageState {
  Widget _featureCompanies() {
    final hidden = <String>{};
    final values = <String, String?>{};
    if (!s.previewMode) {
      for (var i = 0; i < 3; i++) {
        final layer = [
          'Company HungerStation',
          'Company Jahez',
          'Company Keeta',
        ][i];
        if (i >= s.companyRecords.length) {
          hidden.add(layer);
          continue;
        }
        final c = s.companyRecords[i];
        values[['HungerStation', 'Jahez', 'Keeta'][i]] = c['name'];
        values[['Code · HS001', 'Code · JH002', 'Code · KT003'][i]] =
        'Code · ${c['code']}';
        values[['H', 'J', 'K'][i]] = initials(c['name']).substring(0, 1);
      }
    }
    if (!s.previewMode) {
      hidden.addAll({
        'Company HungerStation',
        'Company Jahez',
        'Company Keeta',
      });
    }
    return RiderScene(
      scene: 'my-companies',
      overlays: s.previewMode
          ? []
          : [
        Positioned(
          left: 22,
          top: 216,
          width: 346,
          // Three 68pt rows + gaps; more companies scroll inside.
          height: 228,
          child: liveCompanyRows(),
        ),
      ],
      values: values,
      hiddenLayers: hidden,
      actions: [
        back(),
        action('Add Company', 22, 462, 346, 56, () => go('link-company?from=my-companies')),
      ],
    );
  }

  String _featureTripCount(String company) {
    final n = s.trips.where((t) => t.company == company).length;
    return n == 1 ? '1 trip' : '$n trips';
  }

  Widget _featureLiveCompanyRows() {
    final names = companyNames();
    String? code(String name) {
      for (final c in s.companyRecords) {
        if (c['name'] == name) return c['code']?.toString();
      }
      return null;
    }

    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: names.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        final name = names[i], colour = companyColor(name), c = code(name);
        return SizedBox(
          // The card is 68 points tall in the design (216–284).
          height: 68,
          child: RiderScene(
            scene: 'my-companies',
            viewport: const Rect.fromLTWH(22, 216, 346, 68),
            visibleLayers: const {'Company HungerStation'},
            maxWidth: 346,
            paintOverrides: {'Vector_9': colour},
            overlays: [
              // Circle centre (58, 250) in the design, relative to the row.
              circleLetter(36, 34, 20, initials(name).substring(0, 1), 18,
                  letterColor(colour)),
            ],
            values: {
              'H': null,
              'HungerStation': name,
              // Riders don't get the company code from the server, so show
              // how many trips they have with the company instead.
              'Code · HS001': c != null && c.isNotEmpty
                  ? 'Code · $c'
                  : tripCount(name),
            },
            textWidths: const {'HungerStation': 160},
          ),
        );
      },
    );
  }
}
