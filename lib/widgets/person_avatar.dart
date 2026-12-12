import 'package:material_ui/material_ui.dart';

import '../config/theme.dart';

/// Initials on a soft tint of the person's colour. Decorative: the name next
/// to it is what screen readers announce.
class PersonAvatar extends StatelessWidget {
  final String initials;
  final int colorIndex;
  final double size;

  const PersonAvatar({
    super.key,
    required this.initials,
    required this.colorIndex,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appColors.avatars;
    final color = palette[colorIndex.abs() % palette.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        alignment: Alignment.center,
        child: Text(
          initials,
          maxLines: 1,
          // Initials stay inside the avatar at any text size.
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.36,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}
