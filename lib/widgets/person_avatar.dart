import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';

class PersonAvatar extends StatelessWidget {
  final String initials;
  final int colorIndex;
  final double size;

  const PersonAvatar({
    super.key,
    required this.initials,
    required this.colorIndex,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.getAvatarColor(colorIndex);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Center(
        child: Text(
          initials,
          style: GoogleFonts.inter(
            fontSize: size * 0.36,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}
