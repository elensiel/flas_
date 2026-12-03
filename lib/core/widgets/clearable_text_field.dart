import 'package:flas_/core/theme/theme_context.dart';
import 'package:material_ui/material_ui.dart';

String? requiredValidator(String? value) =>
    value?.trim().isEmpty == true ? 'Required' : null;

class ClearableTextField extends StatelessWidget {
  const ClearableTextField({
    super.key,
    required this.controller,
    required this.labelText,
    this.fieldKey,
    this.validator = requiredValidator,
    this.autovalidateMode,
    this.keyboardType,
    this.autofillHints,
    this.obscureText = false,
    this.minLines,
    this.maxLines = 1,
    this.textAlign = .start,
    this.maxLength,
    this.buildCounter,
    this.onChanged,
  });

  // identity
  final TextEditingController controller;
  final String labelText;
  final GlobalKey<FormFieldState<String>>? fieldKey;

  // validation
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;

  // input behavior
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final bool obscureText;

  // layout
  final int? minLines;
  final int? maxLines;
  final TextAlign textAlign;

  // length
  final int? maxLength;
  final InputCounterWidgetBuilder? buildCounter;

  // callback
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (_, value, _) => TextFormField(
        key: fieldKey,
        controller: controller,
        decoration: InputDecoration(
          labelText: labelText,
          suffixIcon: value.text.isNotEmpty
              ? IconButton(
                  onPressed: controller.clear,
                  icon: Icon(context.icons.clear),
                )
              : null,
        ),
        validator: validator,
        autovalidateMode: autovalidateMode,
        keyboardType: keyboardType,
        autofillHints: autofillHints,
        obscureText: obscureText,
        minLines: minLines,
        maxLines: maxLines,
        textAlign: textAlign,
        maxLength: maxLength,
        buildCounter: buildCounter,
        onChanged: onChanged,
      ),
    );
  }
}
