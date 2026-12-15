import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../config/theme.dart';

/// Side padding that keeps content in a centred column no wider than
/// [Ui.maxContentWidth], with the usual gutter on phones.
EdgeInsets pageInsets(double width, {double top = 8, double bottom = 24}) {
  final side = math.max(Ui.gutter, (width - Ui.maxContentWidth) / 2);
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}

/// A scrolling page whose children sit in the centred content column.
class PageList extends StatelessWidget {
  const PageList({
    super.key,
    required this.children,
    this.top = 8,
    this.bottom = 32,
    this.onRefresh,
  });

  final List<Widget> children;
  final double top;
  final double bottom;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = LayoutBuilder(
      builder: (context, constraints) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: pageInsets(constraints.maxWidth, top: top, bottom: bottom),
        children: children,
      ),
    );
    return onRefresh == null
        ? list
        : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Small heading above a group, with an optional action on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Centered icon, title and hint for an empty list or a search with no
/// results, with an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: scheme.onPrimaryContainer),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// An inline error with a retry button, for failures that leave the screen
/// usable.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(
          color: context.appColors.negativeSoft,
          borderRadius: BorderRadius.circular(Ui.radiusSmall),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: scheme.error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(fontSize: 13, color: scheme.onSurface),
              ),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

/// A row of a lazily built list drawn as part of one rounded group, so long
/// lists keep the [TileGroup] look without building every row up front.
class GroupedRow extends StatelessWidget {
  const GroupedRow({
    super.key,
    required this.first,
    required this.last,
    required this.child,
    this.indent = 66,
  });
  final bool first;
  final bool last;
  final Widget child;

  /// Where the hairline above the row starts, to line up with its text.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const r = Radius.circular(Ui.radius);
    final side = BorderSide(color: scheme.outlineVariant);
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(
          left: side,
          right: side,
          top: first ? side : BorderSide.none,
          bottom: last ? side : BorderSide.none,
        ),
        borderRadius: BorderRadius.vertical(
          top: first ? r : Radius.zero,
          bottom: last ? r : Radius.zero,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(
          top: first ? r : Radius.zero,
          bottom: last ? r : Radius.zero,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              if (!first) Divider(indent: indent, color: scheme.outlineVariant),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// An amount at the end of a row: never wider than [fraction] of the row,
/// shrinking only when an extreme amount meets a narrow screen or large text.
class RowAmount extends StatelessWidget {
  const RowAmount({
    super.key,
    required this.rowWidth,
    required this.child,
    this.fraction = 0.45,
  });
  final double rowWidth;
  final double fraction;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: rowWidth * fraction),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: child,
    ),
  );
}

/// Two buttons side by side with equal widths, or stacked full width when
/// the screen is narrow or the text is large.
class ButtonPair extends StatelessWidget {
  const ButtonPair({super.key, required this.first, required this.second});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, c) {
        // Below this each half is too narrow for labels like "Record repayment".
        if (c.maxWidth / textScale >= 440) {
          return Row(
            children: [
              Expanded(child: first),
              const SizedBox(width: 8),
              Expanded(child: second),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 8), second],
        );
      },
    );
  }
}

/// Confirms a delete with an Undo action that runs [undo]. Takes the
/// messenger rather than a context because the screen that deleted is often
/// closed by the time the snack bar shows.
void showUndoSnackBar(
  ScaffoldMessengerState messenger,
  String message,
  Future<void> Function() undo,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        // Long enough to notice a mistake, and screen readers announce it.
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            try {
              await undo();
            } catch (e) {
              messenger.showSnackBar(
                SnackBar(content: Text('Could not undo: $e')),
              );
            }
          },
        ),
      ),
    );
}

/// For `TextField.buildCounter`: shows how much is left only once a field is
/// nearly full, so ordinary entries stay uncluttered.
Widget? counterNearLimit(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) => maxLength == null || currentLength < maxLength * 0.8
    ? null
    : Text('$currentLength/$maxLength');
