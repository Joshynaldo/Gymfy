// Weight units.
//
// Every weight in the database is stored in kilograms, always, regardless of
// what the user has chosen to see. Pounds exist only at the edges: converted on
// the way out for display, and back to kilograms on the way in from a text
// field. Nothing is ever rewritten when the setting changes.
//
// That's the whole design, and it's worth stating plainly because the tempting
// alternative — storing whatever unit was active at the time — makes every
// historical row ambiguous and every chart unplottable.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../data/settings_repository.dart';
import 'format.dart';

/// Setting key holding the user's chosen unit.
const weightUnitSetting = 'weight_unit';

/// Exact by definition: one pound is 0.45359237 kg.
const _kgPerLb = 0.45359237;

/// A unit the user can choose to see weights in.
enum WeightUnit {
  kg('kg', 0.5, 0.25),
  lbs('lbs', 1, 0.5);

  const WeightUnit(this.label, this.increment, this.finestStep);

  /// Short label shown after a number, e.g. "kg".
  final String label;

  /// The smallest step worth showing in this unit.
  ///
  /// Half a kilo is a pair of 0.25 kg micro plates; a pound is the closest
  /// equivalent jump on a pound-plate barbell. Used when rounding an estimate
  /// to something you could actually load.
  final double increment;

  /// The finest step a weight entered in this unit lands on: the weight
  /// wheel's quarter kilo and half pound.
  ///
  /// Finer than [increment], because the weights people really lift are: a
  /// 17.5 lb dumbbell, a 45 lb bar with 1.25 lb micro plates, a body weight of
  /// 82.25 kg. See [displayWeightIn].
  final double finestStep;

  /// Parses a stored value, falling back to kilograms.
  ///
  /// An unreadable setting means showing kilograms, never failing to render a
  /// weight — the worst case is the user setting their preference again.
  static WeightUnit parse(String? raw) {
    return WeightUnit.values.firstWhere(
      (unit) => unit.name == raw,
      orElse: () => WeightUnit.kg,
    );
  }
}

/// Converts a stored weight in kilograms to [unit] for display.
double weightIn(double kilograms, WeightUnit unit) {
  return switch (unit) {
    WeightUnit.kg => kilograms,
    WeightUnit.lbs => kilograms / _kgPerLb,
  };
}

/// Converts a weight the user typed in [unit] back to kilograms for storage.
double weightToKilograms(double value, WeightUnit unit) {
  return switch (unit) {
    WeightUnit.kg => value,
    WeightUnit.lbs => value * _kgPerLb,
  };
}

/// Rounds a weight to the nearest step loadable in [unit].
///
/// Takes and returns kilograms, but rounds in the *display* unit — rounding to
/// half a kilo and then converting would land on values like 137.8 lbs, which
/// is not a weight anyone can put on a bar.
double roundToLoadable(double kilograms, WeightUnit unit) {
  return weightToKilograms(loadableWeightIn(kilograms, unit), unit);
}

/// [kilograms] in [unit], on the nearest step loadable in it: the number
/// [formatWeightUnit] shows, as a number.
///
/// For a number that leaves the app unformatted, like the watch's stepper.
/// `weightIn(roundToLoadable(...))` would go to kilograms and back, and a
/// pound value does not always survive that: 150 lb returns as
/// 149.99999999999997. This never converts back, so it is a whole number of
/// steps exactly.
double loadableWeightIn(double kilograms, WeightUnit unit) {
  final step = unit.increment;
  return (weightIn(kilograms, unit) / step).round() * step;
}

/// [kilograms] in [unit], as a screen should show it: the number
/// [formatWeightUnit] prints.
///
/// A weight that sits on the unit's [WeightUnit.finestStep] was entered in
/// that unit, and is shown exactly as entered. Rounding it to the loadable
/// step would show a logged 47.5 lb as 48, and a step from 47.5 to 48 would
/// read as a record of "48 lbs, was 48 lbs". Anything else, like a weight
/// converted from the other unit or an estimate, is rounded to the loadable
/// step as before, so it doesn't trail decimals of conversion error.
///
/// "Sits on" allows a hundredth either side, for the dust a pound weight
/// picks up on its way through kilograms. Snapped values are whole numbers
/// of steps exactly, so a pound weight never prints as 149.99999999999997.
double displayWeightIn(double kilograms, WeightUnit unit) {
  final shown = weightIn(kilograms, unit);
  final fine = unit.finestStep;
  final snapped = (shown / fine).round() * fine;
  if ((shown - snapped).abs() < 0.01) return snapped;
  return loadableWeightIn(kilograms, unit);
}

/// Formats a stored weight in [unit], without the unit label — for places that
/// show the label separately, like a text field suffix or a chart axis.
///
/// Pass [l10n] for the language's separators ("62,5" in German), as with
/// [formatWeight]. Not for a value going back into a text field the user
/// edits: [parseWeight] reads a comma as the decimal point, so a grouped
/// "1.040" would come back as one kilo.
String formatWeightIn(
  double kilograms,
  WeightUnit unit, {
  AppLocalizations? l10n,
}) {
  return formatWeight(weightIn(kilograms, unit), l10n: l10n);
}

/// Formats a stored weight with its unit, e.g. "62.5 kg" or "138 lbs".
///
/// The one function nearly every screen wants. Rounds first (see
/// [displayWeightIn]), so a converted weight reads like a weight rather than
/// trailing five decimal places of conversion error, while a half pound or a
/// quarter kilo that was actually lifted reads as itself.
String formatWeightUnit(
  double kilograms,
  WeightUnit unit, {
  AppLocalizations? l10n,
}) {
  return '${formatWeight(displayWeightIn(kilograms, unit), l10n: l10n)} '
      '${unit.label}';
}

/// How one logged set reads: `80 kg × 8 reps`, or `20 kg × 1:30` for a hold.
///
/// One function rather than the same conditional on the session screen and
/// the summary, because the two have to agree: a set that reads as a hold in
/// one place and as `0 reps` in the other looks like a bug in whichever one
/// you are looking at.
///
/// A held set with no added load drops the weight entirely — `0 kg × 1:30`
/// invites the question of where the weight went, when the answer is that a
/// plank never had one.
String formatLoggedSet({
  required double weightKg,
  required int reps,
  required int? seconds,
  required WeightUnit unit,
  AppLocalizations? l10n,
}) {
  final weight = formatWeightUnit(weightKg, unit, l10n: l10n);
  if (seconds != null) {
    final held = formatSetDuration(seconds);
    return weightKg > 0 ? '$weight × $held' : held;
  }
  return (l10n ?? englishLocalizations).sharedLoggedSetReps(weight, reps);
}

/// Parses a user-typed weight in [unit] and returns it in kilograms.
///
/// Returns null for anything that isn't a positive number, so callers can show
/// a validation message rather than storing nonsense. Accepts a comma as the
/// decimal separator, as [parseWeight] does.
double? parseWeightAsKilograms(String text, WeightUnit unit) {
  final value = parseWeight(text);
  if (value == null) return null;
  return weightToKilograms(value, unit);
}

/// The stored unit preference, or null while loading / if never set.
final storedWeightUnitProvider = StreamProvider<WeightUnit?>((ref) {
  return ref
      .watch(settingsRepositoryProvider)
      .watchRaw(weightUnitSetting)
      .map((raw) => raw == null ? null : WeightUnit.parse(raw));
});

/// The unit to show weights in.
///
/// A plain provider rather than a stream so the twenty-odd screens that display
/// a weight can read it synchronously, and so "still loading" resolves to
/// kilograms in exactly one place instead of at every call site.
final weightUnitProvider = Provider<WeightUnit>((ref) {
  return ref.watch(storedWeightUnitProvider).value ?? WeightUnit.kg;
});

/// Stores the user's choice.
Future<void> setWeightUnit(WidgetRef ref, WeightUnit unit) {
  return ref
      .read(settingsRepositoryProvider)
      .write(weightUnitSetting, unit.name);
}
