import 'package:flas_/core/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

enum AppIconSet {
  filled(AppIcons.filled),
  rounded(AppIcons.rounded),
  outlined(AppIcons.outlined);

  const AppIconSet(this.icons);
  final AppIcons icons;
}

enum MotionSpeed {
  off(0, 'Off'),
  slow(1.5, 'Slow'),
  normal(1, 'Normal'),
  fast(0.5, 'Fast');

  const MotionSpeed(this.scale, this.label);
  final double scale;
  final String label;
}

@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.themeMode = .system,
    this.fontId = 'fredoka',
    this.iconSet = .rounded,
    this.motion = .normal,
  });

  final ThemeMode themeMode;
  final String fontId;
  final AppIconSet iconSet;
  final MotionSpeed motion;

  AppearanceSettings copyWith({
    ThemeMode? themeMode,
    String? fontId,
    AppIconSet? iconSet,
    MotionSpeed? motion,
  }) => AppearanceSettings(
    themeMode: themeMode ?? this.themeMode,
    fontId: fontId ?? this.fontId,
    iconSet: iconSet ?? this.iconSet,
    motion: motion ?? this.motion,
  );
}
