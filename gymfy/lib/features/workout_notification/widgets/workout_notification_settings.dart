import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/widgets/lucide_icons.dart';
import '../../settings/data/notification_preferences.dart';
import '../data/workout_notification.dart';

/// The Settings rows for the running workout outside the app: the app's own
/// switch, and the way to the phone's switch for showing it live.
///
/// Its own widget, in its own feature, so Settings only has to place it.
///
/// Two switches because there are two: Gymfy decides whether there is
/// anything to show, the phone decides whether it may appear in the status
/// bar chip or the Dynamic Island. Neither platform lets an app flip the
/// second one, or ask for it, so this one says where it stands and opens the
/// page.
class WorkoutNotificationSettings extends ConsumerStatefulWidget {
  const WorkoutNotificationSettings({super.key});

  @override
  ConsumerState<WorkoutNotificationSettings> createState() =>
      _WorkoutNotificationSettingsState();
}

class _WorkoutNotificationSettingsState
    extends ConsumerState<WorkoutNotificationSettings> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The phone's switch is flipped in the system settings, with this app in
    // the background. Coming back asks again.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(liveDisplayStatusProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Neither Android nor iPhone, so no switch that does nothing.
    if (!WorkoutNotificationBridge.supported) return const SizedBox.shrink();

    final l10n = context.l10n;
    final wanted = ref.watch(workoutNotificationProvider).value ?? true;
    final live =
        ref.watch(liveDisplayStatusProvider).value ??
        LiveDisplayStatus.unsupported;
    final iPhone = Theme.of(context).platform == TargetPlatform.iOS;

    // On iPhone the Live Activity is all there is. Before iOS 17 there is
    // nothing to switch — and nothing yet while the answer is on its way.
    if (iPhone && live == LiveDisplayStatus.unsupported) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(LucideIcons.dumbbell),
          title: Text(
            iPhone
                ? l10n.settingsLiveActivityTitle
                : l10n.settingsWorkoutNotificationTitle,
          ),
          subtitle: Text(
            iPhone
                ? l10n.settingsLiveActivitySubtitle
                : l10n.settingsWorkoutNotificationSubtitle,
          ),
          value: wanted,
          onChanged: (value) => setFlag(ref, workoutNotificationSetting, value),
        ),
        // Only where the phone has it, and only while Gymfy has something to
        // show there.
        if (wanted && live != LiveDisplayStatus.unsupported)
          ListTile(
            leading: const Icon(LucideIcons.zap),
            title: Text(l10n.settingsLiveDisplayTitle),
            subtitle: Text(switch (live) {
              LiveDisplayStatus.on => l10n.settingsLiveDisplayOn,
              LiveDisplayStatus.off => l10n.settingsLiveDisplayOff,
              _ => l10n.settingsLiveDisplayUnknown,
            }),
            trailing: const Icon(LucideIcons.externalLink),
            onTap: () => ref
                .read(workoutNotificationBridgeProvider)
                .openLiveDisplaySettings(),
          ),
      ],
    );
  }
}
