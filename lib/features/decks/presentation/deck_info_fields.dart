import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/widgets/clearable_text_field.dart';
import 'package:material_ui/material_ui.dart';

class DeckInfoFields extends StatelessWidget {
  const DeckInfoFields({
    super.key,
    required this.name,
    required this.description,
  });

  final TextEditingController name;
  final TextEditingController description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: .all(AppSpacing.large),
      child: Column(
        spacing: AppSpacing.small,
        children: [
          ClearableTextField(
            controller: name,
            labelText: 'Name',
            minLines: 1,
            maxLines: 1,
          ),
          ClearableTextField(
            controller: description,
            labelText: 'Description',
            validator: null,
            minLines: 1,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}
