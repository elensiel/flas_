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
    this.minLines,
    this.maxLines,
    this.textAlign = .start,
  });

  final TextEditingController controller;
  final String labelText;
  final GlobalKey<FormFieldState<String>>? fieldKey;
  final FormFieldValidator<String>? validator;
  final int? minLines;
  final int? maxLines;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (_, value, _) => TextFormField(
        key: fieldKey,
        controller: controller,
        validator: validator,
        decoration: InputDecoration(
          labelText: labelText,
          suffixIcon: value.text.isNotEmpty
              ? IconButton(
                  onPressed: controller.clear,
                  icon: Icon(context.icons.clear),
                )
              : null,
        ),
        minLines: minLines,
        maxLines: maxLines,
        textAlign: textAlign,
      ),
    );
  }
}
