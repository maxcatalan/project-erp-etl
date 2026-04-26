import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:vinabike_erp/modules/document_intelligence/models/document_intelligence_models.dart';
import 'package:vinabike_erp/modules/document_intelligence/services/document_intelligence_service.dart';
import 'package:vinabike_erp/shared/config/supabase_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('manual DTE OCR e2e for invoice image', () async {
    const email = String.fromEnvironment('DTE_TEST_EMAIL');
    const password = String.fromEnvironment('DTE_TEST_PASSWORD');
    const imagePath = String.fromEnvironment(
      'DTE_TEST_IMAGE',
      defaultValue:
          '/Users/maxicatalan/Desktop/Invoice Images/attachments/1000537694.jpg',
    );

    if (email.isEmpty || password.isEmpty) {
      fail('Missing DTE_TEST_EMAIL/DTE_TEST_PASSWORD dart-defines.');
    }

    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
    final client = Supabase.instance.client;
    await client.auth.signInWithPassword(email: email, password: password);

    final service = DocumentIntelligenceService();
    final suppliers = await service.listSupplierOverviews(limit: 200);
    final erpId = await service.getDefaultErpId();

    DocumentIntelligenceSupplierOverview? supplier;
    final imageConfigured = suppliers
        .where(
          (entry) =>
              entry.configuredMethods.contains(SupplierDocumentMethod.image),
        )
        .toList(growable: false);
    for (final entry in imageConfigured) {
      final haystack = '${entry.name} ${entry.rut ?? ''}'.toLowerCase();
      if (haystack.contains('coca') ||
          haystack.contains('embonor') ||
          haystack.contains('andina')) {
        supplier = entry;
        break;
      }
    }
    supplier ??= imageConfigured.isNotEmpty ? imageConfigured.first : null;

    final bytes = await File(imagePath).readAsBytes();
    final ingestion = await service.createAndAnalyzeDocument(
      bytes: Uint8List.fromList(bytes),
      filename: imagePath.split(Platform.pathSeparator).last,
      mimeType: 'image/jpeg',
      supplierId: supplier?.id,
      erpId: erpId,
      supplierName: supplier?.name,
      refreshMatches: true,
    );

    final matchRows = await client
        .from('document_line_matches')
        .select()
        .eq('ingestion_id', ingestion.id)
        .order('line_index', ascending: true);
    final matches = List<Map<String, dynamic>>.from(matchRows as List);
    final erpRows = (ingestion.normalizedPayload['erp_output'] is List)
        ? List<Map<String, dynamic>>.from(
            ingestion.normalizedPayload['erp_output'] as List,
          )
        : const <Map<String, dynamic>>[];

    final summary = {
      'image': imagePath,
      'supplierSelected': supplier == null
          ? null
          : {
              'id': supplier.id,
              'name': supplier.name,
              'rut': supplier.rut,
              'methods': supplier.configuredMethods.map((m) => m.name).toList(),
            },
      'erpId': erpId,
      'ingestion': {
        'id': ingestion.id,
        'status': ingestion.status.name,
        'supplierName': ingestion.supplierName,
        'supplierRut': ingestion.supplierRut,
        'documentNumber': ingestion.documentNumber,
        'documentDate': ingestion.documentDate?.toIso8601String(),
        'documentTotal': ingestion.documentTotal,
        'lineCount': ingestion.lineCount,
        'errorMessage': ingestion.errorMessage,
      },
      'header': ingestion.header,
      'lineCount': ingestion.lines.length,
      'columns':
          ingestion.lines.isEmpty ? [] : ingestion.lines.first.keys.toList(),
      'firstLines': ingestion.lines.take(3).toList(),
      'matchCount': matches.length,
      'matchStatuses': {
        for (final status in matches.map((m) => m['resolution_status']))
          '$status':
              matches.where((m) => m['resolution_status'] == status).length,
      },
      'firstMatches': matches.take(3).map((match) {
        return {
          'lineIndex': match['line_index'],
          'rawDescription': match['raw_description'],
          'matchedProductId': match['matched_product_id'],
          'score': match['match_score'],
          'status': match['resolution_status'],
        };
      }).toList(),
      'erpOutputCount': erpRows.length,
      'firstErpRows': erpRows.take(3).toList(),
    };

    // ignore: avoid_print
    print(const JsonEncoder.withIndent('  ').convert(summary));

    expect(ingestion.status, isNot(DocumentIngestionStatus.failed));
    expect(ingestion.lines, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
