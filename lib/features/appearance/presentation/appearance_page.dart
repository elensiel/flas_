import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/core/theme/typography.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/appearance/providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const .all(AppSpacing.screen),
        children: [
          _theme(context, current, notifier),
          _icons(context, current, notifier),
          _fonts(context, current, notifier),
          _motion(context, current, notifier),
        ],
      ),
    );
  }

  Widget _theme(
    BuildContext context,
    AppearanceSettings current,
    AppearanceNotifier notifier,
  ) => _section(
    context,
    'Theme',
    SizedBox(
      width: .infinity,
      child: SegmentedButton<ThemeMode>(
        showSelectedIcon: false,
        segments: [
          for (final (ThemeMode mode, String label) in const [
            (.system, 'System'),
            (.light, 'Light'),
            (.dark, 'Dark'),
          ])
            ButtonSegment(value: mode, label: Text(label)),
        ],
        selected: {current.themeMode},
        onSelectionChanged: (selected) => notifier.update(
          (settings) => settings.copyWith(themeMode: selected.first),
        ),
      ),
    ),
  );

  Widget _icons(
    BuildContext context,
    AppearanceSettings current,
    AppearanceNotifier notifier,
  ) => _section(
    context,
    'Icons',
    Row(
      children: [
        for (final (AppIconSet set, String label) in const [
          (.filled, 'Filled'),
          (.rounded, 'Rounded'),
          (.outlined, 'Outlined'),
        ])
          Expanded(
            child: _iconCard(
              context,
              set: set,
              label: label,
              selected: current.iconSet == set,
              onTap: () => notifier.update((s) => s.copyWith(iconSet: set)),
            ),
          ),
      ],
    ),
  );

  Semantics _iconCard(
    BuildContext context, {
    required AppIconSet set,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Semantics(
      selected: selected,
      button: true,
      child: TweenAnimationBuilder<double>(
        duration: context.motion.fast,
        tween: Tween(end: selected ? 1 : 0),
        builder: (_, double t, _) {
          final color = Color.lerp(
            colors.onSurface,
            colors.onSecondaryContainer,
            t,
          );

          return Card.outlined(
            color: Color.lerp(colors.surface, colors.secondaryContainer, t),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: .symmetric(vertical: AppSpacing.large),
                child: Column(
                  spacing: AppSpacing.medium,
                  children: [
                    Row(
                      mainAxisAlignment: .center,
                      children: [
                        for (final icon in [
                          set.icons.playArrow,
                          set.icons.style,
                          set.icons.delete,
                        ])
                          Icon(icon, color: color),
                      ],
                    ),
                    Text(label, style: TextStyle(color: color)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _fonts(
    BuildContext context,
    AppearanceSettings current,
    AppearanceNotifier notifier,
  ) => _section(
    context,
    'Font',
    RadioGroup<String>(
      groupValue: current.fontId,
      onChanged: (id) {
        if (id == null) return;
        notifier.update((s) => s.copyWith(fontId: id));
      },
      child: Column(
        children: [
          for (final font in AppFonts.all)
            RadioListTile.adaptive(
              value: font.id,
              title: Text(
                font.label,
                style: TextStyle(
                  fontFamily:
                      font.family ??
                      (defaultTargetPlatform == .android
                          ? 'Roboto'
                          : '.SF Pro Text'),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _motion(
    BuildContext context,
    AppearanceSettings current,
    AppearanceNotifier notifier,
  ) => _section(
    context,
    'Animation speed',
    Column(
      children: [
        Slider(
          max: MotionSpeed.values.length - 1,
          divisions: MotionSpeed.values.length - 1,
          value: current.motion.index.toDouble(),
          label: current.motion.label,
          inactiveColor: Theme.of(context).colorScheme.outlineVariant,
          onChanged: (value) => notifier.update(
            (s) => s.copyWith(motion: MotionSpeed.values[value.round()]),
          ),
        ),
        Text(current.motion.label),
      ],
    ),
  );

  Widget _section(BuildContext context, String title, Widget child) => Padding(
    padding: .only(bottom: AppSpacing.extraLarge),
    child: Column(
      crossAxisAlignment: .start,
      spacing: AppSpacing.medium,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        child,
      ],
    ),
  );
}
