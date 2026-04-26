import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..');
const test2AppDir =
  process.env.TEST2_APP_DIR ||
  path.resolve(repoRoot, '..', 'Testing', 'Test-2', 'app');
const requireFromTest2 = createRequire(path.join(test2AppDir, 'package.json'));
const admin = requireFromTest2('firebase-admin');

const tenantId =
  process.env.TARGET_TENANT_ID || '1a9e411e-e0af-44b9-8edf-8317feb74eeb';
const sourceUserId =
  process.env.TEST2_FIREBASE_UID || 'uzGRgdRP48NphpOFTvAmTgMfQbm1';

function initFirebase() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (!raw?.trim()) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT is required.');
  }
  const parsed = JSON.parse(raw);
  const projectId = parsed.projectId || parsed.project_id;
  const clientEmail = parsed.clientEmail || parsed.client_email;
  const privateKey = (parsed.privateKey || parsed.private_key || '').replace(
    /\\n/g,
    '\n',
  );
  admin.initializeApp({
    credential: admin.credential.cert({ projectId, clientEmail, privateKey }),
  });
}

function q(value) {
  if (value === null || value === undefined) return 'null';
  return `'${String(value).replaceAll("'", "''")}'`;
}

function json(value) {
  return `${q(JSON.stringify(value))}::jsonb`;
}

function normalizeText(value) {
  return String(value || '')
    .trim()
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9]+/g, '');
}

function normalizeRut(value) {
  return String(value || '')
    .trim()
    .toLowerCase()
    .replace(/[^0-9k]/g, '');
}

function cleanVariable(variable) {
  const next = { ...variable };
  if (!Array.isArray(next.examples)) {
    const examples = [];
    if (next.exampleInput !== undefined || next.exampleOutput !== undefined) {
      examples.push({
        input: next.exampleInput ?? '',
        output: next.exampleOutput ?? '',
      });
    }
    next.examples = examples;
  }
  delete next.exampleInput;
  delete next.exampleOutput;
  return next;
}

function canonicalMapping(mapping) {
  const erpColumn = normalizeText(mapping.erpColumn);
  if (erpColumn === 'variantname') return null;

  const next = { ...mapping };
  if (erpColumn === 'itemname') next.erpColumn = 'Nombre Interno';
  if (erpColumn === 'quantity') next.erpColumn = 'Cantidad';
  if (erpColumn === 'purchasecost') next.erpColumn = 'Costo Unitario';
  if (erpColumn === 'sku') next.erpColumn = 'SKU';

  const mappingColumn = normalizeText(next.mappingColumn);
  if (mappingColumn === 'sku') next.mappingColumn = 'sku';
  if (mappingColumn === 'name') next.mappingColumn = 'name';

  return next;
}

function buildMethods(vendor) {
  const methods = { ...(vendor.methods || {}) };
  if ((vendor.outputColumns || []).length && !methods.image) {
    methods.image = { outputColumns: vendor.outputColumns };
  }
  return Object.fromEntries(
    Object.entries(methods).map(([method, config]) => [
      method,
      { outputColumns: config?.outputColumns || [] },
    ]),
  );
}

function columnsForConfig(vendor, method) {
  return (
    vendor.methods?.[method]?.outputColumns ||
    (method === 'image' ? vendor.outputColumns : null) ||
    vendor.outputColumns ||
    []
  );
}

function buildColumnConfig(columns, matchingColumn) {
  return {
    columns: columns.map((column) => ({
      originalName: column,
      newName: column,
      role: column === matchingColumn ? 'name' : null,
      selected: true,
      isPrimaryKey: false,
      isNew: false,
    })),
    primaryKeyColumn: '',
    nameColumn: matchingColumn || '',
  };
}

function buildTemplate(config, vendor) {
  const method = config.method || 'image';
  const matchingColumn = config.matchingColumn?.invoiceColumn || '';
  const columnOrder = columnsForConfig(vendor, method);
  const mappings = (config.columnMappings || [])
    .map(canonicalMapping)
    .filter(Boolean);

  return {
    vendorId: null,
    erpId: null,
    method,
    source: {
      system: 'Test-2',
      firebaseUserId: sourceUserId,
      firebaseConfigId: config.id,
      firebaseVendorId: config.vendorId,
      firebaseErpId: config.erpId,
    },
    name: `${vendor.name} ${method.toUpperCase()} Test-2`,
    fields: [],
    showTable: true,
    columnOrder,
    postPrompt: '',
    columnConfig: buildColumnConfig(columnOrder, matchingColumn),
    rowFilters: config.rowFilters || [],
    matchingColumn: config.matchingColumn || null,
    uomMatchingColumn: config.uomMatchingColumn || null,
    thousandsSeparator: config.thousandsSeparator || '.',
    decimalSeparator: config.decimalSeparator || ',',
    variables: (config.variables || []).map(cleanVariable),
    columnMappings: mappings,
    totalValueColumns: (config.totalValueColumns || [])
      .map((column) => {
        const normalized = normalizeText(column);
        if (normalized === 'quantity') return 'Cantidad';
        if (normalized === 'purchasecost') return 'Costo Unitario';
        if (normalized === 'itemname') return 'Nombre Interno';
        return column;
      })
      .filter((column) => column !== 'Variant name'),
    matchingConfig: {},
  };
}

function buildSql({ vendors, configs }) {
  const configsByVendor = new Map();
  for (const config of configs) {
    if (!configsByVendor.has(config.vendorId)) configsByVendor.set(config.vendorId, []);
    configsByVendor.get(config.vendorId).push(config);
  }

  const statements = [
    'begin;',
    'create extension if not exists pgcrypto;',
    'create temporary table if not exists test2_supplier_map (test2_vendor_id text primary key, supplier_id uuid) on commit drop;',
  ];

  for (const [vendorId, vendorConfigs] of configsByVendor.entries()) {
    const vendor = vendors.get(vendorId);
    if (!vendor) continue;
    const rut = vendor.taxId || vendor.rut || '';
    const methods = buildMethods(vendor);
    statements.push(`
with matched as (
  select id
  from public.suppliers
  where tenant_id = ${q(tenantId)}
    and (
      (${q(normalizeRut(rut))} <> '' and regexp_replace(lower(coalesce(rut, '')), '[^0-9k]', '', 'g') = ${q(normalizeRut(rut))})
      or (${q(normalizeText(vendor.name))} <> '' and regexp_replace(lower(coalesce(name, '')), '[^a-z0-9]', '', 'g') = ${q(normalizeText(vendor.name))})
    )
  order by case when ${q(normalizeRut(rut))} <> '' and regexp_replace(lower(coalesce(rut, '')), '[^0-9k]', '', 'g') = ${q(normalizeRut(rut))} then 0 else 1 end
  limit 1
),
created as (
  insert into public.suppliers (
    tenant_id, name, rut, type, bank_details, ocr_template,
    payment_terms, is_active, default_tax_treatment
  )
  select ${q(tenantId)}, ${q(vendor.name)}, ${q(rut)}, 'local',
    '{}'::jsonb, '{}'::jsonb, 'net30', true, 'no_tax'
  where not exists (select 1 from matched)
  returning id
),
resolved as (
  select id from matched
  union all
  select id from created
  limit 1
),
profile_upsert as (
  insert into public.document_intelligence_vendor_profiles (
    tenant_id, supplier_id, name, invoice_name, rut, methods
  )
  select ${q(tenantId)}, id, ${q(vendor.name)}, ${q(vendor.name)}, ${q(rut)}, ${json(methods)}
  from resolved
  on conflict (tenant_id, supplier_id) do update set
    name = excluded.name,
    invoice_name = excluded.invoice_name,
    rut = excluded.rut,
    methods = excluded.methods,
    updated_at = now()
  returning supplier_id
)
insert into test2_supplier_map (test2_vendor_id, supplier_id)
select ${q(vendorId)}, supplier_id from profile_upsert
on conflict (test2_vendor_id) do update set supplier_id = excluded.supplier_id;
`);

    for (const config of vendorConfigs) {
      const template = buildTemplate(config, vendor);
      statements.push(`
insert into public.supplier_document_configs (
  tenant_id, supplier_id, erp_id, method, is_active, config_json
)
select
  ${q(tenantId)},
  supplier_id,
  null,
  ${q(config.method || 'image')},
  true,
  jsonb_set(
    jsonb_set(${json(template)}, '{vendorId}', to_jsonb(supplier_id::text), true),
    '{erpId}',
    'null'::jsonb,
    true
  )
from test2_supplier_map
where test2_vendor_id = ${q(vendorId)}
on conflict (
  tenant_id,
  supplier_id,
  coalesce(erp_id, '00000000-0000-0000-0000-000000000000'::uuid),
  method
) do update set
  is_active = excluded.is_active,
  config_json = excluded.config_json,
  updated_at = now();
`);
    }
  }

  statements.push('commit;');
  return statements.join('\n');
}

initFirebase();
const db = admin.firestore();
const base = db.collection('users').doc(sourceUserId);
const [vendorsSnap, configsSnap] = await Promise.all([
  base.collection('vendors').get(),
  base.collection('extractionConfigs').get(),
]);
const vendors = new Map(
  vendorsSnap.docs.map((doc) => [doc.id, { id: doc.id, ...doc.data() }]),
);
const configs = configsSnap.docs.map((doc) => ({ id: doc.id, ...doc.data() }));
const sql = buildSql({ vendors, configs });

execFileSync('npx', ['supabase', 'db', 'query', '--linked', sql], {
  cwd: repoRoot,
  stdio: 'inherit',
  maxBuffer: 1024 * 1024 * 20,
});

console.log(
  JSON.stringify(
    {
      importedConfigs: configs.length,
      importedVendors: new Set(configs.map((config) => config.vendorId)).size,
    },
    null,
    2,
  ),
);
