import 'package:flas_/core/theme/theme_context.dart';
import 'package:material_ui/material_ui.dart';

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    this.fieldKey,
    required this.controller,
    this.labelText = 'Password',
    this.validator,
    this.autofillHints = const [AutofillHints.password],
    this.onFieldSubmitted,
  });

  // identity
  final Key? fieldKey;
  final TextEditingController controller;
  final String? labelText;

  // validator
  final FormFieldValidator<String>? validator;

  // input behavior
  final Iterable<String>? autofillHints;

  // callback
  final Function(String)? onFieldSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool obscureText = true;

  void _toggleObscureText() => setState(() => obscureText = !obscureText);

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.controller,
      builder: (_, value, _) {
        return TextFormField(
          key: widget.fieldKey,
          controller: widget.controller,
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: widget.labelText,
            suffixIcon: value.text.isNotEmpty
                ? IconButton(
                    onPressed: _toggleObscureText,
                    icon: Icon(
                      obscureText
                          ? context.icons.visibilityOff
                          : context.icons.visibility,
                    ),
                  )
                : null,
          ),
          autovalidateMode: .onUserInteraction,
          autofillHints: widget.autofillHints,
          keyboardType: !obscureText ? .visiblePassword : null,
          obscureText: obscureText,
          maxLength: 72,
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            maxLength,
          }) => null,
          onFieldSubmitted: widget.onFieldSubmitted,
        );
      },
    );
  }
}
