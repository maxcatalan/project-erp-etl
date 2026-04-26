import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';
import '../../modules/mail/providers/mail_account_manager.dart';

/// Handles deep links for OAuth callbacks and other app-specific URLs.
class DeepLinkHandler {
  static const String _scheme = String.fromEnvironment(
    'APP_DEEP_LINK_SCHEME',
    defaultValue: 'com.proyectoerpetl.erp',
  );
  static DeepLinkHandler? _instance;
  static DeepLinkHandler get instance {
    _instance ??= DeepLinkHandler._internal();
    return _instance!;
  }

  DeepLinkHandler._internal();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _subscription;
  bool _isInitialized = false;

  /// Pending OAuth code to be processed (set when app opens from deep link)
  String? _pendingOAuthCode;
  String? _pendingOAuthProvider;

  String? get pendingOAuthCode => _pendingOAuthCode;
  String? get pendingOAuthProvider => _pendingOAuthProvider;

  /// Initialize the deep link handler and start listening
  Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    // Handle the initial link that opened the app (cold start)
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        debugPrint('🔗 [DeepLink] Initial link: $initialUri');
        _handleDeepLink(initialUri);
      }
    } catch (e) {
      debugPrint('🔗 [DeepLink] Error getting initial link: $e');
    }

    // Listen for links while the app is running (warm start)
    _subscription = _appLinks.uriLinkStream.listen(
      (Uri uri) {
        debugPrint('🔗 [DeepLink] Received link: $uri');
        _handleDeepLink(uri);
      },
      onError: (error) {
        debugPrint('🔗 [DeepLink] Stream error: $error');
      },
    );
  }

  /// Process incoming deep link
  void _handleDeepLink(Uri uri) {
    if (uri.scheme != _scheme) {
      debugPrint('🔗 [DeepLink] Ignoring non-app scheme: ${uri.scheme}');
      return;
    }

    if (uri.host == 'mail' && uri.path.contains('oauth')) {
      final provider = uri.queryParameters['provider'];
      final code = uri.queryParameters['code'];
      final error = uri.queryParameters['error'];

      if (error != null) {
        debugPrint('🔗 [DeepLink] OAuth error: $error');
        return;
      }

      if (provider != null && code != null) {
        debugPrint('🔗 [DeepLink] OAuth callback: provider=$provider');
        _handleOAuthCallback(provider, code);
      }
    }
  }

  /// Handle OAuth callback by exchanging code for tokens
  Future<void> _handleOAuthCallback(String provider, String code) async {
    // Store for processing by mail page if it's not yet initialized
    _pendingOAuthCode = code;
    _pendingOAuthProvider = provider;

    // Try to process immediately if mail manager is ready
    final manager = MailAccountManager.instance;

    // Determine redirect URI based on provider
    final redirectUri = SupabaseConfig.oauthRedirectUri(provider);

    try {
      debugPrint('🔗 [DeepLink] Exchanging OAuth code for tokens...');
      final success = await manager.exchangeCodeForTokens(
        provider,
        code: code,
        redirectUri: redirectUri,
      );

      if (success) {
        debugPrint('🔗 [DeepLink] OAuth tokens exchanged successfully!');
        _pendingOAuthCode = null;
        _pendingOAuthProvider = null;
      } else {
        debugPrint('🔗 [DeepLink] OAuth token exchange failed');
      }
    } catch (e) {
      debugPrint('🔗 [DeepLink] Error exchanging OAuth tokens: $e');
    }
  }

  /// Clear pending OAuth data (called after mail page processes it)
  void clearPendingOAuth() {
    _pendingOAuthCode = null;
    _pendingOAuthProvider = null;
  }

  /// Dispose of resources
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    _isInitialized = false;
    _instance = null;
  }
}
