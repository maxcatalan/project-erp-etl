import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/public_store_config.dart';
import '../models/tenant.dart';

/// Service for detecting tenant from URL and managing tenant operations
/// Supports both subdomain-based and custom domain routing
class TenantDetectionService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // Perf logs are enabled in debug, or in release via:
  // flutter build web --release --dart-define=STORE_PERF_LOGS=true
  static bool get _perfLogsEnabled =>
      kDebugMode || const bool.fromEnvironment('STORE_PERF_LOGS');

  /// Main domain patterns for subdomain extraction
  /// Works with ANY hosting provider (Firebase, Vercel, Netlify, custom domains, etc.)
  /// Add your production domain here when deploying
  static List<String> get mainDomains => PublicStoreConfig.mainDomains;

  /// Extract subdomain from current URL
  ///
  /// Examples:
  ///   store.store.example.com → "store"
  ///   myshop.store.example.com → "myshop"
  ///   store.example.com → null (main domain, no subdomain)
  ///   localhost:8080 → null (development, no subdomain)
  String? extractSubdomain(String host) {
    if (!kIsWeb) return null;

    // Remove port if present
    final cleanHost = host.split(':').first.toLowerCase();

    // Check each main domain pattern
    for (final mainDomain in mainDomains) {
      // Exact match = no subdomain
      if (cleanHost == mainDomain) {
        return null;
      }

      // Check if this is a subdomain of the main domain
      if (cleanHost.endsWith('.$mainDomain')) {
        // Extract subdomain part
        final subdomain = cleanHost.substring(
          0,
          cleanHost.length - mainDomain.length - 1,
        );

        // Validate subdomain format
        if (_isValidSubdomain(subdomain)) {
          return subdomain;
        }
      }
    }

    // Not a recognized subdomain pattern
    return null;
  }

  /// Validate subdomain format (lowercase alphanumeric and hyphens)
  bool _isValidSubdomain(String subdomain) {
    final regex = RegExp(r'^[a-z0-9][a-z0-9-]*[a-z0-9]$');
    return regex.hasMatch(subdomain) && subdomain.length >= 2;
  }

  /// OPTIMIZED: Get tenant by subdomain OR custom domain in a single query
  Future<Tenant?> _getTenantBySubdomainOrDomain(
      String? subdomain, String domain) async {
    final sw = Stopwatch()..start();
    try {
      // Use OR filter to check both in one query
      var query = _supabase.from('tenants').select().eq('is_active', true);

      if (subdomain != null && subdomain.isNotEmpty) {
        query = query.or('subdomain.eq.$subdomain,custom_domain.eq.$domain');
      } else {
        // If subdomain is null, only check custom_domain
        query = query.eq('custom_domain', domain);
      }

      final response = await query.maybeSingle();
      if (_perfLogsEnabled) {
        debugPrint(
            '⏱️ [TenantDetectionPerf] DB query: ${sw.elapsedMilliseconds}ms');
      }

      if (response == null) {
        return null;
      }

      return Tenant.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  /// Get tenant by subdomain from database
  Future<Tenant?> getTenantBySubdomain(String subdomain) async {
    try {
      final response = await _supabase
          .from('tenants')
          .select()
          .eq('subdomain', subdomain)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return Tenant.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  /// Get tenant by custom domain from database
  Future<Tenant?> getTenantByCustomDomain(String domain) async {
    try {
      final response = await _supabase
          .from('tenants')
          .select()
          .eq('custom_domain', domain)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return Tenant.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  /// Detect tenant from current URL
  /// Tries subdomain first, then custom domain lookup, then authenticated user's tenant
  Future<Tenant?> detectTenant() async {
    final swTotal = Stopwatch()..start();

    // Public Store mobile optimization: allow forcing a tenant via dart-define.
    // This avoids any auth/user_profiles lookup and makes boot deterministic.
    const forcedStoreTenantId = String.fromEnvironment('PUBLIC_STORE_TENANT_ID');
    const forcedStoreSubdomain = String.fromEnvironment('PUBLIC_STORE_SUBDOMAIN');
    const ignoreAuth = bool.fromEnvironment('PUBLIC_STORE_IGNORE_AUTH');

    // Fast path (all platforms, including web): explicit tenant override.
    // This is primarily for local dev and deterministic previews.
    if (forcedStoreTenantId.isNotEmpty) {
      if (_perfLogsEnabled) {
        debugPrint(
            '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (forced_store_tenant)');
      }
      return Tenant(
        id: forcedStoreTenantId,
        shopName:
            forcedStoreSubdomain.isNotEmpty ? forcedStoreSubdomain : 'Store',
        subdomain: forcedStoreSubdomain,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
    }

    // Web dev-only overrides (do NOT allow on production domains).
    // Useful when running on localhost without subdomains.
    if (kIsWeb) {
      final host = Uri.base.host.toLowerCase();
      final hostWithoutPort = host.split(':').first;

      final isLocalDevHost = hostWithoutPort == 'localhost' ||
          hostWithoutPort == '127.0.0.1' ||
          hostWithoutPort.startsWith('192.168.') ||
          hostWithoutPort.startsWith('10.') ||
          hostWithoutPort.startsWith('172.16.');

      if (!kReleaseMode && isLocalDevHost) {
        final qp = Uri.base.queryParameters;
        final qpTenantId = (qp['tenant_id'] ?? qp['tenantId'] ?? '').trim();
        final qpSubdomain =
            (qp['tenant'] ?? qp['subdomain'] ?? qp['store'] ?? '').trim();

        final uuidRegex = RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        );

        if (qpTenantId.isNotEmpty && uuidRegex.hasMatch(qpTenantId)) {
          if (_perfLogsEnabled) {
            debugPrint(
              '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (dev_queryparam_tenant_id)',
            );
          }
          return Tenant(
            id: qpTenantId,
            shopName: qpSubdomain.isNotEmpty ? qpSubdomain : 'Store',
            subdomain: qpSubdomain,
            isActive: true,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );
        }

        if (qpSubdomain.isNotEmpty) {
          final tenant = await getTenantBySubdomain(qpSubdomain);
          if (tenant != null) {
            if (_perfLogsEnabled) {
              debugPrint(
                '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (dev_queryparam_subdomain)',
              );
            }
            return tenant;
          }
        }
      }
    }

    // For non-web platforms (macOS, Windows, iOS, Android)
    if (!kIsWeb) {
      // First try authenticated user's tenant
      if (!ignoreAuth) {
        final user = _supabase.auth.currentUser;
        if (user != null) {
          final tenantFromAuth = await _getTenantFromAuthenticatedUser(user.id);
          if (tenantFromAuth != null) {
            debugPrint('📱 [TenantDetection] Using authenticated user tenant');
            if (_perfLogsEnabled) {
              debugPrint(
                  '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (authenticated_user)');
            }
            return tenantFromAuth;
          }
        }
      }

      if (PublicStoreConfig.defaultTenantId.isNotEmpty) {
        debugPrint(
            '📱 [TenantDetection] Using configured default mobile tenant');
        if (_perfLogsEnabled) {
          debugPrint(
              '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (default_mobile)');
        }
        return Tenant(
          id: PublicStoreConfig.defaultTenantId,
          shopName: PublicStoreConfig.storeName,
          subdomain: PublicStoreConfig.defaultSubdomain,
          isActive: true,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
      }

      if (_perfLogsEnabled) {
        debugPrint(
            '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (mobile_not_found)');
      }
      return null;
    }

    final host = Uri.base.host;
    final normalizedHost = host.toLowerCase();
    final hostWithoutWww = normalizedHost.startsWith('www.')
        ? normalizedHost.substring(4)
        : normalizedHost;

    // Development: Check for FORCE_SUBDOMAIN environment variable
    const forceSubdomain = String.fromEnvironment('FORCE_SUBDOMAIN');
    if (forceSubdomain.isNotEmpty) {
      final tenant = await getTenantBySubdomain(forceSubdomain);
      if (tenant != null) {
        return tenant;
      }
    }

    // OPTIMIZED: Single query that checks BOTH subdomain AND custom_domain
    // This reduces 2 DB calls to 1 for most cases
    final subdomain = extractSubdomain(hostWithoutWww);

    // Single optimized query: check subdomain OR custom_domain in one call
    final tenant =
        await _getTenantBySubdomainOrDomain(subdomain, hostWithoutWww);
    if (tenant != null) {
      if (!kReleaseMode) {
        debugPrint(
            '🔍 Auto-detected tenant: ${tenant.shopName} (${tenant.id})');
      }
      if (_perfLogsEnabled) {
        debugPrint(
            '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (db_detect)');
      }
      return tenant;
    }

    // FALLBACK: On localhost/ERP domain, use authenticated user's tenant
    final isLocalOrErpDomain = hostWithoutWww.contains('localhost') ||
        hostWithoutWww.contains('127.0.0.1');

    if (isLocalOrErpDomain) {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        final tenantFromAuth = await _getTenantFromAuthenticatedUser(user.id);
        if (tenantFromAuth != null) {
          if (_perfLogsEnabled) {
            debugPrint(
                '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (local_erp_authenticated_user)');
          }
          return tenantFromAuth;
        }
      }

      // Public store local dev fallback: if you're on localhost and not signed in,
      // use the configured default tenant so the store can boot deterministically.
      if (!kReleaseMode &&
          (hostWithoutWww.contains('localhost') ||
              hostWithoutWww.contains('127.0.0.1')) &&
          PublicStoreConfig.defaultTenantId.isNotEmpty) {
        if (_perfLogsEnabled) {
          debugPrint(
              '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (localhost_default_store)');
        }
        return Tenant(
          id: PublicStoreConfig.defaultTenantId,
          shopName: PublicStoreConfig.storeName,
          subdomain: PublicStoreConfig.defaultSubdomain,
          isActive: true,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
      }
    }

    if (_perfLogsEnabled) {
      debugPrint(
          '⏱️ [TenantDetectionPerf] Total: ${swTotal.elapsedMilliseconds}ms (not_found)');
    }
    return null;
  }

  /// Get tenant from authenticated user's profile
  Future<Tenant?> _getTenantFromAuthenticatedUser(String userId) async {
    try {
      // First get the user's tenant_id from user_profiles
      final profileResponse = await _supabase
          .from('user_profiles')
          .select('tenant_id')
          .eq('user_id', userId)
          .maybeSingle();

      if (profileResponse == null || profileResponse['tenant_id'] == null) {
        return null;
      }

      final tenantId = profileResponse['tenant_id'] as String;

      // Now fetch the full tenant record
      final tenantResponse = await _supabase
          .from('tenants')
          .select()
          .eq('id', tenantId)
          .eq('is_active', true)
          .maybeSingle();

      if (tenantResponse == null) {
        return null;
      }

      return Tenant.fromJson(tenantResponse);
    } catch (e) {
      return null;
    }
  }

  /// Check if subdomain is available for registration
  Future<bool> isSubdomainAvailable(String subdomain) async {
    try {
      // Validate format first
      if (!_isValidSubdomain(subdomain)) {
        return false;
      }

      // Check reserved subdomains
      final reserved = await _supabase
          .from('reserved_subdomains')
          .select('subdomain')
          .eq('subdomain', subdomain)
          .maybeSingle();

      if (reserved != null) {
        return false;
      }

      // Check existing tenants
      final existing = await _supabase
          .from('tenants')
          .select('id')
          .eq('subdomain', subdomain)
          .maybeSingle();

      return existing == null;
    } catch (e) {
      return false;
    }
  }

  /// Generate subdomain from shop name
  /// Converts to lowercase, replaces spaces with hyphens, removes special chars
  String generateSubdomain(String shopName) {
    return shopName
        .toLowerCase()
        .trim()
        .replaceAll(
            RegExp(r'[^a-z0-9]+'), '-') // Replace non-alphanumeric with dash
        .replaceAll(RegExp(r'^-+|-+$'), '') // Remove leading/trailing dashes
        .replaceAll(RegExp(r'-+'), '-'); // Replace multiple dashes with single
  }

  /// Generate unique subdomain with fallback numbers
  Future<String?> generateUniqueSubdomain(String shopName) async {
    String baseSubdomain = generateSubdomain(shopName);

    // Try base subdomain first
    if (await isSubdomainAvailable(baseSubdomain)) {
      return baseSubdomain;
    }

    // Try with numbers 1-99
    for (int i = 1; i <= 99; i++) {
      final candidate = '$baseSubdomain-$i';
      if (await isSubdomainAvailable(candidate)) {
        return candidate;
      }
    }

    // Failed to find unique subdomain
    debugPrint(
        '[TenantDetection] Failed to generate unique subdomain for: $shopName');
    return null;
  }
}
