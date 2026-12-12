part of '../ui.dart';

class Field extends StatefulWidget {
  const Field({
    super.key,
    required this.label,
    this.hint,
    this.icon,
    this.password = false,
    this.controller,
    this.validator,
    this.keyboardType,
    this.inputFormatters,
    this.prefixText,
    this.rider = false,
    this.externalLabel = false,
    this.insetLabel = false,
    this.showLabel = true,
    this.bottomGap = 14,
  });

  final String label;
  final String? hint;
  final IconData? icon;
  final bool password;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? prefixText;
  final bool rider, externalLabel, insetLabel, showLabel;
  final double bottomGap;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  bool visible = false;

  @override
  Widget build(BuildContext context) {
    final type = widget.rider ? txRider : tx;
    final color = widget.rider ? RiderC.ink : C.ink;
    final field = Semantics(
      label: widget.label,
      child: Stack(
        children: [
          TextFormField(
            controller: widget.controller,
            validator: widget.validator,
            keyboardType: widget.keyboardType,
            inputFormatters: widget.inputFormatters,
            obscureText: widget.password && !visible,
            autocorrect: !widget.password,
            enableSuggestions: !widget.password,
            style: type(
              widget.rider ? 15 : 14,
              weight: widget.insetLabel
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: color,
            ).copyWith(height: 1.2),
            autofillHints: widget.password
                ? const [AutofillHints.password]
                : null,
            decoration: InputDecoration(
              isDense: true,
              labelText:
              widget.showLabel &&
                  !widget.externalLabel &&
                  !widget.insetLabel
                  ? widget.label
                  : null,
              hintText: widget.hint,
              errorMaxLines: 3,
              hintStyle: type(
                widget.rider ? 15 : 14,
                color: const Color(0xFFA19BB8),
              ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: EdgeInsets.fromLTRB(
                16,
                widget.insetLabel
                    ? 21
                    : (widget.rider ? 18 : 16),
                16,
                widget.insetLabel
                    ? 8
                    : (widget.rider ? 18 : 16),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(
                  widget.rider ? 14 : 13,
                ),
                borderSide: BorderSide(
                  color: widget.rider
                      ? RiderC.border
                      : const Color(0xFFE7E1F5),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(
                  widget.rider ? 14 : 13,
                ),
                borderSide: BorderSide(
                  color: widget.rider
                      ? RiderC.border
                      : const Color(0xFFE7E1F5),
                  width: 1.2,
                ),
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 48,
                minHeight: 44,
              ),
              prefixIcon: widget.prefixText != null
                  ? Padding(
                padding: EdgeInsets.fromLTRB(
                  12,
                  widget.insetLabel ? 14 : 0,
                  8,
                  0,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(
                        widget.icon,
                        size: 19,
                        color: const Color(0xFF8A84A3),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.prefixText!,
                      style: type(15, color: color),
                    ),
                  ],
                ),
              )
                  : widget.icon == null
                  ? null
                  : Icon(
                widget.icon,
                size: 19,
                color: const Color(0xFF8A84A3),
              ),
              suffixIcon: widget.password
                  ? IconButton(
                tooltip: visible
                    ? 'Hide password'
                    : 'Show password',
                onPressed: () =>
                    setState(() => visible = !visible),
                icon: Icon(
                  visible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: const Color(0xFF8A84A3),
                ),
              )
                  : null,
            ),
          ),
          if (widget.insetLabel)
            Positioned(
              left: widget.icon == null ? 16 : 48,
              top: 7,
              child: IgnorePointer(
                child: Text(
                  widget.label,
                  style: type(
                    10.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF8A84A3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.externalLabel) ...[
            Text(
              widget.label,
              style: type(
                13,
                weight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 6),
          ],
          field,
        ],
      ),
    );
  }
}


