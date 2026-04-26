# DTE + OCR Inteligente - Integration Plan

## Goal

Integrar la lógica útil de `Test-2` dentro del ERP actual sin arrastrar su infraestructura de Firebase/Firestore.

La versión integrada queda:

- `tenant-first`
- `Supabase-native`
- `Gemini-only`
- parity-focused with Test-2, except external data-source connectors

## Module Structure

Nueva carpeta:

- `lib/modules/document_intelligence/`

Subestructura mínima:

- `models/document_intelligence_models.dart`
- `services/document_intelligence_service.dart`
- `pages/document_intelligence_page.dart`
- `pages/document_lineage_page.dart`

## Data Model in Supabase

Tablas propuestas:

- `document_ingestions`
  Guarda cada documento subido y su resultado normalizado.
- `document_ingestion_files`
  Relaciona archivos físicos con una ingesta.
- `supplier_document_configs`
  Configuración por proveedor y método (`image`, `pdf`, `xml`).
- `document_line_matches`
  Base para matching línea-a-producto.

Bucket esperado:

- `document-intelligence`

## Test-2 -> ERP Mapping

`Test-2` usa:

- `users/{userId}/vendors`
- `users/{userId}/products`
- `users/{userId}/extractionConfigs`
- `users/{userId}/erps`
- Data Source connectors

En el ERP actual se traduce a:

- `vendors` -> `suppliers`
- `products` -> `products`
- `extractionConfigs` -> `supplier_document_configs`
- `erps` -> `document_intelligence_erps` para columnas de salida
- Data Source -> no aplica; el ERP completo es la fuente de datos

## Scope Decision

No se migra:

- Firestore
- Firebase Storage como storage principal
- Nango / integraciones externas
- Data Source como modulo aparte
- el React app de `Test-2`
- proveedores OCR externos alternativos

Sí se migra:

- flujo de ingesta
- normalización del documento
- configuración por proveedor/método
- base para matching y lineage

## Gemini Policy

Todo lo nuevo del módulo usa solo:

- `gemini-3.1-flash-lite-preview`

No se agregan referencias nuevas a:

- Veryfi
- proveedores OCR externos alternativos

## Visibility Rules

- `DTE + OCR Inteligente` queda visible en `Compras`
- `Data Lineage` queda agregado como ruta, pero oculto en menús y dashboard

## Suggested Build Order

1. Ingesta + storage + análisis con Gemini
2. Persistencia de payload bruto y normalizado
3. Revisión manual
4. Matching contra productos
5. Creación de borrador de factura de compra
6. Lineage visual real, cuando el flujo principal ya esté estable
