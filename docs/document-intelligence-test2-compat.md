# Document Intelligence Test-2 Compat

Goal: let `Projecto ERP + ETL` host the same OCR/extraction config ideas from `Testing/Test-2/app`, but on Supabase.

Non-goals:
- no separate Test-2 Data Source module; the full ERP catalog is the data source
- no alternate external OCR provider paths

## Table Map

Test-2 `vendors`
- here: `suppliers` + `document_intelligence_vendor_profiles`
- compat view: `document_intelligence_test2_vendors_v`

Test-2 `erps`
- here: `document_intelligence_erps`
- compat view: `document_intelligence_test2_erps_v`

Test-2 `extractionConfigs`
- here: `supplier_document_configs`
- payload lives in `config_json`
- compat view: `document_intelligence_test2_extraction_configs_v`

Test-2 `products`
- here: `products`
- rich OCR alias shape now mirrored with:
  - `products.vendor_names`
  - `products.impuestos_adicionales`
  - `products.otros_costos`
- source of truth for aliases stays `document_product_aliases`
- compat view: `document_intelligence_test2_products_v`

## Important Choice

Test-2 stored `vendorNames` inside each product doc.

This app keeps normalized alias rows in `document_product_aliases`, then syncs a Test-2-like JSON copy into `products.vendor_names`.

Why:
- current ERP app still gets relational data
- ported Test-2 logic can still read the old shape
- matching flow can learn aliases without losing structure

## Rich Alias Shape

Each alias row can now carry Test-2-like data:
- `name`
- `supplier`
- `method`
- `packSizes`
- `impuestosAdicionales`
- `otrosCostos`

These are stored in SQL as:
- `document_product_aliases.pack_sizes`
- `document_product_aliases.impuestos_adicionales`
- `document_product_aliases.otros_costos`
- `document_product_aliases.alias_payload`

## Remaining Work

Main gap now is not DB shape anymore.

Main app-side gaps now:
- deepen Mapping Table until it feels even closer to Test-2 table UX
- expose alias-level inline editing/history with less dialog friction
- finish the rest of Test-2 matching details that depend on richer alias metadata
- keep parity work inside the existing ERP source, not an external Data Source connector
