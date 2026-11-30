import 'package:material_ui/material_ui.dart';

class AppIcons extends ThemeExtension<AppIcons> {
  const AppIcons({
    required this.style,
    required this.menu,
    required this.camera,
    required this.add,
    required this.create,
    required this.search,
    required this.clear,
    required this.save,
    required this.moreHoriz,
    required this.swapVert,
    required this.dragHandle,
    required this.delete,
    required this.playArrow,
    required this.edit,
  });

  final IconData add,
      camera,
      clear,
      create,
      delete,
      dragHandle,
      edit,
      menu,
      moreHoriz,
      playArrow,
      save,
      search,
      style,
      swapVert;

  static const rounded = AppIcons(
    add: Icons.add_rounded,
    camera: Icons.camera_rounded,
    clear: Icons.clear_rounded,
    create: Icons.create_rounded,
    delete: Icons.delete_rounded,
    dragHandle: Icons.drag_handle_rounded,
    edit: Icons.edit_rounded,
    menu: Icons.menu_rounded,
    moreHoriz: Icons.more_horiz_rounded,
    playArrow: Icons.play_arrow_rounded,
    save: Icons.save_rounded,
    search: Icons.search_rounded,
    style: Icons.style_rounded,
    swapVert: Icons.swap_vert_rounded,
  );

  @override
  AppIcons copyWith() => this;

  @override
  AppIcons lerp(AppIcons? other, double t) => t < 0.5 ? this : other ?? this;
}
