class PublicStoreConfig {
  const PublicStoreConfig._();

  static const String storeName = String.fromEnvironment(
    'PUBLIC_STORE_NAME',
    defaultValue: 'My Store',
  );

  static const String baseUrl = String.fromEnvironment(
    'PUBLIC_STORE_URL',
    defaultValue: 'https://example.com',
  );

  static const String primaryDomain = String.fromEnvironment(
    'PUBLIC_STORE_PRIMARY_DOMAIN',
    defaultValue: 'store.example.com',
  );

  static const String contactEmail = String.fromEnvironment(
    'PUBLIC_STORE_CONTACT_EMAIL',
    defaultValue: 'contacto@example.com',
  );

  static const String hostsCsv = String.fromEnvironment(
    'PUBLIC_STORE_HOSTS',
    defaultValue: '',
  );

  static const String mainDomainsCsv = String.fromEnvironment(
    'PUBLIC_STORE_MAIN_DOMAINS',
    defaultValue: '',
  );

  static const String defaultTenantId = String.fromEnvironment(
    'PUBLIC_STORE_TENANT_ID',
    defaultValue: '',
  );

  static const String defaultSubdomain = String.fromEnvironment(
    'PUBLIC_STORE_SUBDOMAIN',
    defaultValue: '',
  );

  static const String prefetchEdgeUrl = String.fromEnvironment(
    'PUBLIC_STORE_PREFETCH_EDGE_URL',
    defaultValue: '',
  );

  static const bool firebaseEnabled = bool.fromEnvironment(
    'ENABLE_FIREBASE',
    defaultValue: false,
  );

  static List<String> _splitCsv(String raw) {
    return raw
        .split(',')
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static List<String> get hosts {
    final configured = _splitCsv(hostsCsv);
    if (configured.isNotEmpty) return configured;

    final normalizedBaseUrl = Uri.tryParse(baseUrl);
    final host = normalizedBaseUrl?.host.toLowerCase() ?? '';

    final values = <String>{};
    if (host.isNotEmpty) values.add(host);
    if (primaryDomain.isNotEmpty) values.add(primaryDomain.toLowerCase());
    return values.toList();
  }

  static List<String> get mainDomains {
    final values = <String>{'localhost', '127.0.0.1'};
    values.addAll(_splitCsv(mainDomainsCsv));
    if (primaryDomain.isNotEmpty) {
      values.add(primaryDomain.toLowerCase());
    }
    return values.toSet().toList();
  }

  static bool isPublicStoreHost(String host) {
    final normalizedHost = host.toLowerCase();
    final hostWithoutWww = normalizedHost.startsWith('www.')
        ? normalizedHost.substring(4)
        : normalizedHost;

    for (final configuredHost in hosts) {
      final configuredWithoutWww = configuredHost.startsWith('www.')
          ? configuredHost.substring(4)
          : configuredHost;
      if (hostWithoutWww == configuredWithoutWww) {
        return true;
      }
    }

    if (primaryDomain.isEmpty) return false;

    final normalizedPrimary = primaryDomain.toLowerCase();
    return hostWithoutWww == normalizedPrimary ||
        hostWithoutWww.endsWith('.$normalizedPrimary');
  }

  static String subdomainUrl(String subdomain) {
    final cleanSubdomain = subdomain.trim().toLowerCase();
    if (cleanSubdomain.isEmpty) return baseUrl;
    return 'https://$cleanSubdomain.$primaryDomain';
  }
}
