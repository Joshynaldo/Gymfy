import 'package:flutter/material.dart';

import '../data/rest_timer_repository.dart';
import '../../../shared/widgets/glass_dialog.dart';
import '../../../shared/widgets/lucide_icons.dart';

/// The rest lengths offered in the picker: 30 seconds up to five minutes,
/// spaced the way people actually rest — finer at the short end.
const restLengthOptions = [30, 45, 60, 90, 120, 150, 180, 240, 300];

/// Returned by [showRestLengthPicker] to mean "drop the override and follow the
/// global default". Zero is outside the storable range on purpose, so it can
/// never be mistaken for a real rest length.
const clearRestLength = 0;

/// Asks for a rest length, returning seconds, or null if cancelled.
///
/// A list of common rests rather than a free-text field: nobody rests for 97
/// seconds, and a picker is far quicker mid-workout than a keyboard.
///
/// A [GlassDialog] like every other dialog in the app. This was the last bare
/// Material `SimpleDialog`, so on the glass theme it opened as an opaque
/// tonal-grey box among translucent panes, and on the flat themes its corner
/// and colour differed from the dialog you had opened it next to.
Future<int?> showRestLengthPicker(
  BuildContext context, {
  required int current,
  required String title,

  /// Label for the "no override, follow the default" option. Null hides it —
  /// the global default itself has nothing to fall back to.
  String? clearLabel,
}) {
  return showDialog<int>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);

      return GlassDialog(
        title: Text(title),
        // Scrollable itself, because ten rows are taller than a small phone's
        // dialog: the flat themes' AlertDialog gives its content a bounded
        // height but does not scroll it.
        content: SingleChildScrollView(
          // The rows' ink needs a Material between them and the pane that
          // paints the dialog's surface, or it lands underneath it.
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final seconds in restLengthOptions)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(formatRest(seconds)),
                    trailing: seconds == current
                        ? Icon(
                            LucideIcons.check,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(seconds),
                  ),
                if (clearLabel != null) ...[
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(LucideIcons.rotateCcw),
                    title: Text(clearLabel),
                    onTap: () => Navigator.of(context).pop(clearRestLength),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}
