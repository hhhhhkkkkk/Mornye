import 'package:flutter/widgets.dart';

/// Persian display titles for the update dialog's changelog sections.
///
/// Section headings come from the upstream release notes on GitHub
/// (e.g. "Added", "Fixed"), not from the app's own strings, so the app
/// translation does not cover them — and each release brings fresh text
/// that cannot be translated in advance. This is a display-only mapping
/// keyed by the exact English heading: only the heading is translated,
/// and only when the app runs in Persian. Body sentences stay English,
/// and any heading not listed here falls back to the release text
/// unchanged.
class UpdateSectionTitles {
  const UpdateSectionTitles._();

  static const Map<String, String> _faTitles = {
    'Added': 'اضافه شده',
    'Fixed': 'رفع شده',
    'Changed': 'تغییر کرده',
    'Removed': 'حذف شده',
    'Security': 'امنیتی',
    'Deprecated': 'منسوخ شده',
  };

  /// Persian title for [title] when the app runs in Persian, otherwise
  /// [title] unchanged.
  static String title(BuildContext context, String title) {
    if (Localizations.localeOf(context).languageCode != 'fa') {
      return title;
    }
    return _faTitles[title] ?? title;
  }
}
