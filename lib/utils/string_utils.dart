String? normalizeOptionalString(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.toLowerCase() == 'null') return null;
  return trimmed;
}

/// Parses the parental-advisory flag from backend/extension payloads, which
/// may arrive as a bool, a 0/1 number, or a "true"/"1" string.
bool? parseExplicitFlag(dynamic value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is num) return value == 1;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'null') return null;
    return normalized == 'true' || normalized == '1';
  }
  return null;
}

final RegExp _windowsAbsolutePathPattern = RegExp(r'^[A-Za-z]:[\\/]');

bool _looksLikeLocalReference(String value) {
  return value.startsWith('/') ||
      value.startsWith('content://') ||
      value.startsWith('file://') ||
      _windowsAbsolutePathPattern.hasMatch(value);
}

String? normalizeCoverReference(String? value) {
  final normalized = normalizeOptionalString(value);
  if (normalized == null) return null;

  if (normalized.startsWith('//')) {
    return 'https:$normalized';
  }

  if (normalized.startsWith('http://') ||
      normalized.startsWith('https://') ||
      _looksLikeLocalReference(normalized)) {
    return normalized;
  }

  return null;
}

/// [normalizeCoverReference] that also keeps a `network://` cover source,
/// for stores whose readers resolve one, such as listening statistics.
String? normalizeStoredCoverReference(String? value) {
  final normalized = normalizeOptionalString(value);
  if (normalized != null && normalized.startsWith('network://')) {
    return normalized;
  }
  return normalizeCoverReference(normalized);
}

String? normalizeRemoteHttpUrl(String? value) {
  final normalized = normalizeCoverReference(value);
  if (normalized == null) return null;
  if (normalized.startsWith('http://') || normalized.startsWith('https://')) {
    return normalized;
  }
  return null;
}

/// Byte count expressed as a plain megabyte number with 1 decimal, e.g. "3.4".
String formatMegabytes(num bytes) {
  return (bytes / (1024 * 1024)).toStringAsFixed(1);
}

/// Human-readable byte size: "512 B", "3.4 KB", "12.0 MB", "1.25 GB".
/// With [persian], Persian digits and units: «۴۵٫۵ مگابایت».
String formatBytes(int bytes, {bool persian = false}) {
  if (persian) {
    if (bytes < 1024) return '${toFaDigits('$bytes')} بایت';
    if (bytes < 1024 * 1024) {
      return '${toFaDigits((bytes / 1024).toStringAsFixed(1))} کیلوبایت';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${toFaDigits((bytes / (1024 * 1024)).toStringAsFixed(1))} مگابایت';
    }
    return '${toFaDigits((bytes / (1024 * 1024 * 1024)).toStringAsFixed(2))} گیگابایت';
  }
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// Latin digits (and the decimal point) as Persian digits: "45.5" → «۴۵٫۵».
String toFaDigits(String value) {
  const fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  return value.replaceAllMapped(RegExp(r'[0-9.]'), (match) {
    final ch = match.group(0)!;
    return ch == '.' ? '٫' : fa[int.parse(ch)];
  });
}

/// Display form of a stored audio-quality label. In Persian, "16bit/44.1kHz"
/// reads «۱۶ بیت / ۴۴٫۱ کیلوهرتز» and "880kbps" «۸۸۰ کیلوبیت/ثانیه» instead
/// of reversing inside RTL text. Unrecognized labels pass through unchanged;
/// the stored value is never touched.
String localizeQualityLabel(String label, {required bool persian}) {
  if (!persian) return label;
  final trimmed = label.trim();
  final exact = RegExp(
    r'^(\d+)\s*-?\s*bit\s*/\s*(\d+(?:\.\d+)?)\s*kHz$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (exact != null) {
    return '${toFaDigits(exact.group(1)!)} بیت / '
        '${toFaDigits(exact.group(2)!)} کیلوهرتز';
  }
  final bitrate = RegExp(
    r'^(?:([A-Za-z0-9]+)\s+)?(\d+)\s*kbps$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (bitrate != null) {
    final format = bitrate.group(1);
    final value = '${toFaDigits(bitrate.group(2)!)} کیلوبیت/ثانیه';
    return format == null ? value : '$format $value';
  }
  // Compound labels («FLAC · 24-bit · 44.1 kHz», «512 × 512 px»): translate
  // each unit in place, keep format names, Persian digits throughout.
  var result = trimmed
      .replaceAllMapped(
        RegExp(r'(\d+)\s*-\s*bit\b', caseSensitive: false),
        (m) => '${toFaDigits(m.group(1)!)} بیت',
      )
      .replaceAllMapped(
        RegExp(r'(\d+(?:\.\d+)?)\s*kHz\b', caseSensitive: false),
        (m) => '${toFaDigits(m.group(1)!)} کیلوهرتز',
      )
      .replaceAllMapped(
        RegExp(r'(\d+)\s*kbps\b', caseSensitive: false),
        (m) => '${toFaDigits(m.group(1)!)} کیلوبیت/ثانیه',
      )
      .replaceAllMapped(
        RegExp(r'(\d+)\s*px\b', caseSensitive: false),
        (m) => '${toFaDigits(m.group(1)!)} پیکسل',
      );
  result = result.replaceAllMapped(
    RegExp(r'\d+(?:\.\d+)?'),
    (m) => toFaDigits(m.group(0)!),
  );
  return result;
}

/// "m:ss" clock formatting for track durations.
String formatClock(num seconds) {
  final total = seconds.round();
  final minutes = total ~/ 60;
  final secs = total % 60;
  return '$minutes:${secs.toString().padLeft(2, '0')}';
}

String formatSampleRateKHz(int sampleRate) {
  final khz = sampleRate / 1000;
  final precision = sampleRate % 1000 == 0 ? 0 : 1;
  return '${khz.toStringAsFixed(precision)}kHz';
}

String? buildDisplayAudioQuality({
  int? bitDepth,
  int? sampleRate,
  int? bitrateKbps,
  String? format,
  String? storedQuality,
}) {
  if (bitrateKbps != null && bitrateKbps > 0) {
    final normalizedFormat = normalizeOptionalString(format)?.toUpperCase();
    return normalizedFormat != null
        ? '$normalizedFormat ${bitrateKbps}kbps'
        : '${bitrateKbps}kbps';
  }

  if (bitDepth != null &&
      bitDepth > 0 &&
      sampleRate != null &&
      sampleRate > 0) {
    return '$bitDepth-bit/${formatSampleRateKHz(sampleRate)}';
  }

  return normalizeOptionalString(storedQuality);
}

bool isPlaceholderQualityLabel(String? quality) {
  final normalized = normalizeOptionalString(quality)?.toLowerCase();
  if (normalized == null) return false;

  return const {
    'best',
    'lossless',
    'hi-res',
    'hi-res-max',
    'high',
    'cd',
  }.contains(normalized);
}
