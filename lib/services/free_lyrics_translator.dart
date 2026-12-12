import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mornye/services/relay_config.dart';

/// Free lyrics translation, the way Sona does it: Google Translate's free
/// endpoint, no account and no API key. Each line is sent as its own `q`
/// field so lines come back apart, in batches, with one retry. Requests go
/// through the built-in relay first (the host is filtered from Iran) and
/// fall back to a direct request, so a VPN also works.
class FreeLyricsTranslator {
  FreeLyricsTranslator(this._client);

  final http.Client _client;

  static const _maxBatchChars = 4000;

  /// [texts] translated into [languageCode], in order, or null on failure.
  Future<List<String>?> translate(
    List<String> texts,
    String languageCode, {
    void Function(int done, int total)? onProgress,
  }) async {
    final batches = <List<String>>[[]];
    var batchChars = 0;
    for (final text in texts) {
      if (batches.last.isNotEmpty &&
          batchChars + text.length + 1 > _maxBatchChars) {
        batches.add([]);
        batchChars = 0;
      }
      batches.last.add(text);
      batchChars += text.length + 1;
    }
    final result = <String>[];
    for (final batch in batches) {
      final translated = await _translateBatch(batch, languageCode);
      if (translated == null) return null;
      result.addAll(translated);
      onProgress?.call(result.length, texts.length);
    }
    return result;
  }

  Future<List<String>?> _translateBatch(
    List<String> lines,
    String languageCode,
  ) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/t', {
      'client': 'dict-chrome-ex',
      'sl': 'auto',
      'tl': languageCode,
    });
    final body = lines
        .map((line) => 'q=${Uri.encodeQueryComponent(line)}')
        .join('&');
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      }
      // Relay first, then direct: either may be the reachable path.
      for (final target in [RelayConfig.apiUrl(uri), uri]) {
        try {
          final response = await _client
              .post(
                target,
                headers: const {
                  'Content-Type': 'application/x-www-form-urlencoded',
                },
                body: body,
              )
              .timeout(const Duration(seconds: 30));
          if (response.statusCode != 200) continue;
          final parsed = _parse(response.body, lines.length);
          if (parsed != null) return parsed;
        } catch (_) {
          // Try the next path / attempt.
        }
      }
    }
    return null;
  }

  /// Each entry is `["text", "en"]` or a bare `"text"`.
  List<String>? _parse(String answer, int count) {
    try {
      final decoded = jsonDecode(answer);
      if (decoded is! List || decoded.length != count) return null;
      return [
        for (final entry in decoded)
          entry is List ? entry.first.toString() : entry.toString(),
      ];
    } catch (_) {
      return null;
    }
  }
}
