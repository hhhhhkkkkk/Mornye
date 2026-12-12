import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/services/platform_bridge.dart';
import 'package:mornye/utils/extension_session_callback.dart';
import 'package:mornye/utils/logger.dart';
import 'package:mornye/widgets/app_loading_indicator.dart';
import 'package:webview_flutter/webview_flutter.dart';

final _log = AppLogger('VerificationWebViewPage');

/// How an in-app verification page ended.
enum VerificationWebViewResult {
  /// The callback arrived and the grant exchange succeeded.
  completed,

  /// The user closed the page, or the grant exchange failed. The caller
  /// shows the manual help dialog (copy link / paste callback / browser).
  closed,

  /// The page never loaded. The caller falls back to opening the
  /// verification page in the browser, as before.
  loadFailed,
}

/// Extension verification (Zarz Turnstile) inside Mornye itself.
///
/// The challenge binds to the egress IP of the app's bootstrap request.
/// Opening the page in a browser tab makes it browser-process traffic,
/// which per-app VPN routing can send out through a different IP, and
/// the server then rejects it with "network changed during
/// verification". A WebView in this process takes the same network path
/// as the bootstrap request, so both sides share one egress IP.
class VerificationWebViewPage extends StatefulWidget {
  const VerificationWebViewPage({
    super.key,
    required this.extensionId,
    required this.authUri,
  });

  final String extensionId;
  final Uri authUri;

  @override
  State<VerificationWebViewPage> createState() =>
      _VerificationWebViewPageState();
}

class _VerificationWebViewPageState extends State<VerificationWebViewPage> {
  late final WebViewController _controller;
  bool _loaded = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigationRequest,
          onPageFinished: (_) {
            if (mounted && !_loaded) setState(() => _loaded = true);
          },
          onWebResourceError: _onWebResourceError,
        ),
      )
      ..loadRequest(widget.authUri);
  }

  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null || uri.scheme != 'mornye') {
      return NavigationDecision.navigate;
    }
    unawaited(_completeFromCallback(uri));
    return NavigationDecision.prevent;
  }

  void _onWebResourceError(WebResourceError error) {
    // Subresource failures (the Turnstile iframe included) must not kill
    // a page that is otherwise up; only a main-frame failure before the
    // first page finished means the verification page never loaded.
    if (_loaded || _finishing || !(error.isForMainFrame ?? true)) return;
    _log.w(
      'Verification page failed to load for ${widget.extensionId}: '
      '${error.errorCode} ${error.description}',
    );
    _finish(VerificationWebViewResult.loadFailed);
  }

  Future<void> _completeFromCallback(Uri callbackUri) async {
    if (_finishing) return;
    _finishing = true;
    final parsed = parseExtensionSessionGrantCallback(callbackUri.toString());
    final expectedState = extensionCallbackStateFromVerificationUri(
      widget.authUri,
    );
    if (parsed == null ||
        (expectedState != null && parsed.state != expectedState)) {
      _log.w('Verification callback did not match for ${widget.extensionId}');
      _finish(VerificationWebViewResult.closed, alreadyFinishing: true);
      return;
    }
    // Emits the grant event the verification waiter listens on, and
    // joins any completion already in flight, so this cannot
    // double-complete against the deep-link path.
    final success = await PlatformBridge.completeExtensionSessionGrant(
      widget.extensionId,
      parsed.grant,
    );
    _finish(
      success
          ? VerificationWebViewResult.completed
          : VerificationWebViewResult.closed,
      alreadyFinishing: true,
    );
  }

  void _finish(
    VerificationWebViewResult result, {
    bool alreadyFinishing = false,
  }) {
    if (_finishing && !alreadyFinishing) return;
    _finishing = true;
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.verificationPageTitle),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => _finish(VerificationWebViewResult.closed),
        ),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (!_loaded) const Center(child: AppLoadingIndicator(size: 32)),
        ],
      ),
    );
  }
}
