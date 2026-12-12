// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../authentication/auth_page.dart';

extension _AuthCompanyParts on _AuthPageState {
  Widget _featureLinkCompany() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        back(next: fromMyCompanies ? 'my-companies' : 'create-account'),
        const SizedBox(height: 22),
        headline(
          'Link a company',
          'Add a delivery company using the company code.\nYou can link more than one company later.',
        ),
        const SizedBox(height: 22),
        const SizedBox(
          height: 206,
          child: Center(
            child: Icon(Icons.apartment_rounded, size: 120, color: C.purple),
          ),
        ),
        const SizedBox(height: 32),
        Text('Company code', style: type(14, weight: FontWeight.w700)),
        const SizedBox(height: 10),
        Form(
          key: form,
          child: input(
            'Company code',
            code,
            hint: 'Company code',
            validator: requiredField,
          ),
        ),
        if (error != null) Text(error!, style: type(13, color: C.red)),
        const SizedBox(height: 10),
        notice(
          'The code is provided by your delivery company (e.g., HungerStation, Jahez, Keeta).',
        ),
        const Spacer(),
        button(
          'Verify & Add',
              () => run(() async {
            if (fixture) {
              go('company-linked');
              return;
            }
            if (!form.currentState!.validate()) {
              unavailable(error ?? 'Check the highlighted account details.');
              return;
            }
            final draft = widget.state.riderRegistrationDraft;

            if (widget.state.token.isEmpty && draft.isNotEmpty) {
              await widget.state.authenticate(
                role: 'rider',
                name: draft['name']!,
                email: draft['email']!,
                password: draft['password']!,
                phone: draft['phone']!,
                nationalId: draft['national'],
                drivingLicense: draft['license'],
                companyCode: code.text.trim(),
              );

              widget.state.riderRegistrationDraft.clear();

              widget.state.selectedEntity = {
                ...widget.state.companyRecords.single,
                'code': code.text.trim().toUpperCase(),
              };

              if (mounted) go('company-linked');
              return;
            }
            final message = await widget.state.linkCompany(code.text);
            if (!mounted) return;
            if (message != null) {
              _applyViewUpdate(() => error = message);
              return;
            }
            go('company-linked');
          }),
        ),
        const SizedBox(height: 22),
      ],
    ),
  );

  Widget _featureLinkedCompany() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 36),
        celebration(),
        const SizedBox(height: 20),
        Text(
          'Company Linked\nSuccessfully',
          textAlign: TextAlign.center,
          style: type(26, weight: FontWeight.w700, height: 1.3),
        ),
        const SizedBox(height: 60),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              CompanyAvatar(
                fixture
                    ? 'HungerStation'
                    : widget.state.companies.lastOrNull ?? 'Company',
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fixture
                          ? 'HungerStation'
                          : widget.state.companies.lastOrNull ?? 'Company',
                      style: type(16, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fixture ? 'HS001' : code.text,
                      style: type(12, color: RiderC.muted),
                    ),
                  ],
                ),
              ),
              const Badge('✓  Linked', color: Color(0xFF15904D)),
            ],
          ),
        ),
        const Spacer(),
        button('Add Another Company', () => go('link-company')),
        const SizedBox(height: 14),
        button(
          'Continue',
              () => go(fromMyCompanies ? 'my-companies' : 'connect-device'),
          outlined: true,
        ),
        const SizedBox(height: 52),
      ],
    ),
  );
}
