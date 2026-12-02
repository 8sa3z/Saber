// =====================================================================
// خادم Supabase مصغّر يعمل داخل المتصفح للنسخة التجريبية فقط.
// قاعدة البيانات الحقيقية (نفس الهجرات وسياسات RLS) تعمل عبر PGlite،
// وهذا الملف يحاكي واجهات Auth و PostgREST و Storage و Functions التي يستخدمها التطبيق.
// =====================================================================
import { PGlite } from './pglite/index.js';

export const DEMO_HOST = 'https://demo.clinic.local';
const SEED_DATE = '2026-12-02'; // تاريخ إنشاء البيانات التجريبية؛ تُزاح التواريخ ليوم الفتح
const DB_NAME = 'idb://dr-ahmed-ortho-demo-v11';
const DEMO_PASSWORD = 'Demo@12345';

let db;
const signedTokens = new Map();
let fks = [];
let funcs = new Map();

// ---------------------------------------------------------------- تهيئة
export async function startDatabase(onProgress = () => {}) {
  onProgress('تحميل قاعدة البيانات…');
  // حزمة ملفات PostgreSQL منشورة بامتداد مسموح في الاستضافة وتُمرر لـ PGlite مباشرة
  const fsBundle = await (await fetch(new URL('./pglite/pglite-fs.wasm', import.meta.url))).blob();
  // نسخة سابقة من قاعدة التجربة (مخطط قديم) — نحذفها لتوفير المساحة
  for (const v of ['v1', 'v2', 'v3', 'v4', 'v5', 'v6', 'v7', 'v8', 'v9', 'v10']) { try { indexedDB.deleteDatabase('/pglite/dr-ahmed-ortho-demo-' + v); } catch (_) {} }
  try {
    db = await PGlite.create(DB_NAME, { relaxedDurability: true, fsBundle });
  } catch (e) {
    console.warn('IndexedDB غير متاح، البيانات لن تُحفظ بعد إغلاق الصفحة', e);
    db = await PGlite.create({ fsBundle });
  }
  // جاهزة فقط إذا اكتمل التحميل كاملاً (آخر خطوة تنشئ auth.demo_files)
  const ready = await db.query(`select to_regclass('auth.demo_files') is not null as ok`);
  if (!ready.rows[0].ok) {
    const partial = await db.query(`select to_regclass('public.patients') is not null as p`);
    if (partial.rows[0].p) {
      // تحميل سابق انقطع بالنص: نمسح ونبدأ من جديد
      onProgress('إصلاح تحميل سابق غير مكتمل…');
      await resetDatabase();
      db = await PGlite.create(DB_NAME, { relaxedDurability: true, fsBundle });
    }
    onProgress('إنشاء الجداول وصلاحيات الأمان…');
    const schema = await (await fetch(new URL('./schema.txt', import.meta.url))).text();
    onProgress('تحميل البيانات التجريبية…');
    const data = await (await fetch(new URL('./data.txt', import.meta.url))).text();
    // كله بمعاملة وحدة: إما يكتمل أو ما ينحفظ شي
    await db.exec(`begin;\n${schema}\nset local session_replication_role = replica;\n${data}\n${shiftDatesSql()}\n` +
      `create table auth.demo_files (bucket text, path text, mime text, data bytea, primary key (bucket, path));\ncommit;`);
  }
  await introspect();
  onProgress('تشغيل التطبيق…');
}

export async function resetDatabase() {
  try { await db?.close(); } catch (_) {}
  await new Promise((ok) => {
    const r = indexedDB.deleteDatabase('/pglite/' + DB_NAME.slice('idb://'.length));
    r.onsuccess = r.onerror = r.onblocked = () => ok();
  });
}

// إزاحة كل التواريخ بحيث تبدو البيانات حديثة يوم فتح النسخة
function shiftDatesSql() {
  return `do $$
declare d int := ((now() at time zone 'Asia/Baghdad')::date - date '${SEED_DATE}'); r record; sets text; step int;
begin
  if d = 0 then return; end if;
  -- على خطوتين (بعيد ثم رجوع) حتى ما تتصادم القيم الفريدة مثل تاريخ إغلاق اليوم أثناء الإزاحة
  foreach step in array array[d + 36500, -36500] loop
    for r in select c.table_name, string_agg(format('%I = %I + %s', c.column_name, c.column_name,
                   case when c.data_type = 'date' then step::text else format('interval %L', step || ' days') end), ', ') as sets
               from information_schema.columns c
               join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
              where c.table_schema = 'public' and c.data_type in ('date', 'timestamp with time zone')
              group by c.table_name loop
      execute format('update public.%I set %s', r.table_name, r.sets);
    end loop;
  end loop;
end $$;`;
}

async function introspect() {
  fks = (await db.query(`
    select con.conname as name, cl.relname as tbl, fcl.relname as ref,
           (select array_agg(a.attname order by k.ord) from unnest(con.conkey) with ordinality k(n, ord) join pg_attribute a on a.attrelid = con.conrelid and a.attnum = k.n) as cols,
           (select array_agg(a.attname order by k.ord) from unnest(con.confkey) with ordinality k(n, ord) join pg_attribute a on a.attrelid = con.confrelid and a.attnum = k.n) as refcols
      from pg_constraint con join pg_class cl on cl.oid = con.conrelid join pg_class fcl on fcl.oid = con.confrelid
      join pg_namespace n on n.oid = cl.relnamespace
     where con.contype = 'f' and n.nspname = 'public'`)).rows;
  funcs = new Map((await db.query(`
    select p.proname as name, p.proretset as retset, t.typtype as rettype_kind, format_type(p.prorettype, null) as rettype,
           coalesce(p.proargnames, '{}') as argnames,
           (select array_agg(format_type(x, null) order by o) from unnest(p.proargtypes) with ordinality u(x, o)) as argtypes,
           p.proargmodes as argmodes
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace join pg_type t on t.oid = p.prorettype
     where n.nspname = 'public'`)).rows.map((f) => [f.name, f]));
}

// ---------------------------------------------------------------- أدوات
const json = (status, body, extra = {}) =>
  new Response(body === undefined ? null : JSON.stringify(body), {
    status, headers: { 'content-type': 'application/json; charset=utf-8', ...extra },
  });
// قيم الفلاتر تُرسل كنصوص مقتبسة بأمان ويحولها PostgreSQL لنوع العمود (كما يفعل PostgREST)
const lit = (v) => (v === null || v === undefined ? 'null' : "'" + String(v).split('\u0000').join('').split("'").join("''") + "'");
const qi = (name) => '"' + String(name).replace(/"/g, '""') + '"';
const b64url = (obj) => btoa(unescape(encodeURIComponent(JSON.stringify(obj)))).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
const fromB64url = (s) => JSON.parse(decodeURIComponent(escape(atob(s.replace(/-/g, '+').replace(/_/g, '/')))));

function makeJwt(user, sessionId) {
  const now = Math.floor(Date.now() / 1000);
  return [b64url({ alg: 'HS256', typ: 'JWT' }), b64url({
    sub: user.id, email: user.email, role: 'authenticated', aud: 'authenticated', session_id: sessionId,
    iat: now, exp: now + 3600, app_metadata: user.raw_app_meta_data, user_metadata: user.raw_user_meta_data,
  }), 'demo-signature'].join('.');
}

function claimsFrom(req) {
  const h = req.headers.get('authorization') || '';
  const token = h.replace(/^Bearer\s+/i, '');
  try {
    const c = fromB64url(token.split('.')[1]);
    if (c.role === 'authenticated' && c.sub && c.exp * 1000 > Date.now()) return c;
  } catch (_) {}
  return null;
}

// تنفيذ استعلام بصلاحيات المستخدم (RLS) داخل Transaction
async function asUser(claims, device, fn) {
  return db.transaction(async (tx) => {
    await tx.query(`select set_config('request.jwt.claim.sub', $1, true), set_config('request.jwt.claims', $2, true),
                           set_config('request.headers', $3, true)`,
      [claims?.sub ?? '', JSON.stringify(claims ?? { role: 'anon' }), JSON.stringify({ 'x-device': device || 'Web' })]);
    await tx.exec(`set local role ${claims ? 'authenticated' : 'anon'}`);
    return fn(tx);
  });
}

function pgError(e) {
  const code = e.code || 'XX000';
  const status = code === '42501' ? 403 : ['23505', '23P01', '23503'].includes(code) ? 409 : code === 'PGRST116' ? 406 : 400;
  return json(status, { code, message: e.message, details: e.detail ?? null, hint: e.hint ?? null });
}

// ---------------------------------------------------------------- PostgREST: select
function splitTop(s, sep = ',') {
  const out = []; let depth = 0, cur = '', q = false;
  for (const c of s) {
    if (c === '"') q = !q;
    if (!q && c === '(') depth++;
    if (!q && c === ')') depth--;
    if (!q && depth === 0 && c === sep) { out.push(cur); cur = ''; continue; }
    cur += c;
  }
  if (cur !== '') out.push(cur);
  return out.map((x) => x.trim()).filter(Boolean);
}

function parseSelect(s) {
  const items = splitTop(s || '*');
  return items.map((it) => {
    const m = it.match(/^(?:([\w]+):)?([\w]+)(?:!([\w]+))?\((.*)\)$/s);
    if (m) return { embed: true, alias: m[1] || m[2], table: m[2], hint: m[3], inner: parseSelect(m[4]) };
    if (it === '*') return { star: true };
    const c = it.match(/^(?:([\w]+):)?([\w]+)$/);
    if (!c) throw Object.assign(new Error('صيغة select غير مدعومة: ' + it), { code: 'PGRST100' });
    return { col: c[2], alias: c[1] || c[2] };
  });
}

function relation(parent, child, hint) {
  const cands = fks.filter((f) => (hint ? f.name === hint : true) &&
    ((f.tbl === parent && f.ref === child) || (f.tbl === child && f.ref === parent)));
  if (!cands.length) throw Object.assign(new Error(`لا توجد علاقة بين ${parent} و ${child}`), { code: 'PGRST200' });
  const f = cands[0];
  return f.tbl === parent ? { kind: 'm2o', f } : { kind: 'o2m', f };
}

function projection(sel, table, alias, counter) {
  return sel.map((it) => {
    if (it.star) return `${alias}.*`;
    if (it.col) return `${alias}.${qi(it.col)} as ${qi(it.alias)}`;
    const a2 = `_t${++counter.n}`;
    const rel = relation(table, it.table, it.hint);
    const inner = projection(it.inner, it.table, a2, counter);
    if (rel.kind === 'm2o') {
      const cond = rel.f.cols.map((c, i) => `${a2}.${qi(rel.f.refcols[i])} = ${alias}.${qi(c)}`).join(' and ');
      return `(select row_to_json(_x) from (select ${inner} from public.${qi(it.table)} ${a2} where ${cond} limit 1) _x) as ${qi(it.alias)}`;
    }
    const cond = rel.f.cols.map((c, i) => `${a2}.${qi(c)} = ${alias}.${qi(rel.f.refcols[i])}`).join(' and ');
    return `coalesce((select json_agg(_x) from (select ${inner} from public.${qi(it.table)} ${a2} where ${cond}) _x), '[]'::json) as ${qi(it.alias)}`;
  }).join(', ');
}

// ---------------------------------------------------------------- PostgREST: الفلاتر والترتيب
function parseValueList(v) {
  return splitTop(v.replace(/^\(|\)$/g, '')).map((x) => x.replace(/^"|"$/g, ''));
}

function condition(col, expr, params, alias) {
  let negate = false;
  let m = expr.match(/^not\.(.*)$/s);
  if (m) { negate = true; expr = m[1]; }
  m = expr.match(/^(\w+)\.(.*)$/s);
  if (!m) throw Object.assign(new Error('فلتر غير صالح: ' + expr), { code: 'PGRST100' });
  const [, op, val] = m;
  const c = `${alias}.${qi(col)}`;
  const p = (v) => lit(v);
  let sql;
  switch (op) {
    case 'eq': sql = `${c} = ${p(val)}`; break;
    case 'neq': sql = `${c} <> ${p(val)}`; break;
    case 'gt': sql = `${c} > ${p(val)}`; break;
    case 'gte': sql = `${c} >= ${p(val)}`; break;
    case 'lt': sql = `${c} < ${p(val)}`; break;
    case 'lte': sql = `${c} <= ${p(val)}`; break;
    case 'like': sql = `${c}::text like ${p(val.replace(/\*/g, '%'))}`; break;
    case 'ilike': sql = `${c}::text ilike ${p(val.replace(/\*/g, '%'))}`; break;
    case 'in': { const vs = parseValueList(val); sql = vs.length ? `${c}::text in (${vs.map(p).join(', ')})` : 'false'; break; }
    case 'is': sql = `${c} is ${val === 'null' ? 'null' : val === 'true' ? 'true' : val === 'false' ? 'false' : 'unknown'}`; break;
    default: throw Object.assign(new Error('عامل فلتر غير مدعوم: ' + op), { code: 'PGRST100' });
  }
  return negate ? `not (${sql})` : sql;
}

function logicTree(kind, inner, params, alias) {
  const parts = splitTop(inner).map((part) => {
    const lm = part.match(/^(not\.)?(and|or)\((.*)\)$/s);
    if (lm) { const s = logicTree(lm[2], lm[3], params, alias); return lm[1] ? `not ${s}` : s; }
    const i = part.indexOf('.');
    return condition(part.slice(0, i), part.slice(i + 1), params, alias);
  });
  return '(' + parts.join(kind === 'or' ? ' or ' : ' and ') + ')';
}

const RESERVED = new Set(['select', 'order', 'limit', 'offset', 'columns', 'on_conflict']);
function whereClause(sp, params, alias) {
  const conds = [];
  for (const [k, v] of sp.entries()) {
    if (RESERVED.has(k)) continue;
    if (k === 'or' || k === 'and') conds.push(logicTree(k, v.replace(/^\(|\)$/g, ''), params, alias));
    else conds.push(condition(k, v, params, alias));
  }
  return conds.length ? 'where ' + conds.join(' and ') : '';
}

function orderClause(v, alias) {
  if (!v) return '';
  return 'order by ' + v.split(',').map((t) => {
    const [col, ...mods] = t.split('.');
    const dir = mods.includes('desc') ? 'desc' : 'asc';
    const nulls = mods.includes('nullsfirst') ? ' nulls first' : mods.includes('nullslast') ? ' nulls last' : '';
    return `${alias}.${qi(col)} ${dir}${nulls}`;
  }).join(', ');
}

// ---------------------------------------------------------------- PostgREST: المعالج
async function rest(req, url, claims, device) {
  const path = url.pathname.replace(/^\/rest\/v1\//, '');
  const sp = url.searchParams;
  const wantObject = (req.headers.get('accept') || '').includes('vnd.pgrst.object');
  const prefer = req.headers.get('prefer') || '';

  try {
    // ---- RPC
    if (path.startsWith('rpc/')) {
      const name = path.slice(4);
      const f = funcs.get(name);
      if (!f) return json(404, { code: 'PGRST202', message: `الدالة ${name} غير موجودة` });
      const body = req.method === 'GET' ? Object.fromEntries(sp) : (await req.json().catch(() => ({}))) || {};
      const params = [];
      const args = Object.entries(body).filter(([, v]) => v !== undefined).map(([k, v]) => {
        const idx = f.argnames.indexOf(k);
        if (idx < 0) throw Object.assign(new Error(`وسيط غير معروف ${k}`), { code: 'PGRST202' });
        const type = f.argtypes[idx];
        // مصفوفة لوسيط من نوع مصفوفة (مثل smallint[]) → صيغة Postgres {a,b}
        if (Array.isArray(v) && type.endsWith('[]')) {
          const arr = '{' + v.map((x) => x === null ? 'NULL' : '"' + String(x).replace(/["\\]/g, '\\$&') + '"').join(',') + '}';
          return `${qi(k)} => ${lit(arr)}::${type}`;
        }
        return `${qi(k)} => ${lit(v === null ? null : typeof v === 'object' ? JSON.stringify(v) : v)}::${type}`;
      }).join(', ');
      const call = `public.${qi(name)}(${args})`;
      let sql;
      if (f.retset) sql = `select coalesce(json_agg(_r), '[]'::json) as v from ${call} _r`;
      else if (f.rettype_kind === 'c') sql = `select row_to_json(_r) as v from ${call} _r`;
      else sql = `select to_json(${call}) as v`;
      const r = await asUser(claims, device, (tx) => tx.query(sql, params));
      const v = r.rows[0]?.v ?? null;
      return json(200, v);
    }

    const table = path;
    const alias = '_t0';
    // ---- قراءة
    if (req.method === 'GET' || req.method === 'HEAD') {
      const params = [];
      const sel = parseSelect(sp.get('select'));
      const counter = { n: 0 };
      let limit = sp.get('limit'), offset = sp.get('offset');
      const range = req.headers.get('range');
      if (range && !limit) { const [a, b] = range.split('-').map(Number); offset = a; limit = b - a + 1; }
      const sql = `select coalesce(json_agg(_q), '[]'::json) as v from (select ${projection(sel, table, alias, counter)} from public.${qi(table)} ${alias}
        ${whereClause(sp, params, alias)} ${orderClause(sp.get('order'), alias)} ${limit ? `limit ${Number(limit)}` : ''} ${offset ? `offset ${Number(offset)}` : ''}) _q`;
      const r = await asUser(claims, device, (tx) => tx.query(sql, params));
      const rows = r.rows[0].v;
      const cr = { 'content-range': rows.length ? `${offset || 0}-${(Number(offset) || 0) + rows.length - 1}/*` : '*/0' };
      if (wantObject) {
        if (rows.length !== 1) return json(406, { code: 'PGRST116', message: 'JSON object requested, multiple (or no) rows returned', details: `Results contain ${rows.length} rows, application/vnd.pgrst.object+json requires 1 row`, hint: null });
        return json(200, rows[0], cr);
      }
      return json(200, rows, cr);
    }

    // ---- إضافة / تعديل / حذف
    const returning = prefer.includes('return=representation');
    const sel = sp.get('select') ? parseSelect(sp.get('select')) : [{ star: true }];
    const wrap = (inner, params) => asUser(claims, device, (tx) => tx.query(
      `with _w as (${inner}) select coalesce(json_agg(_q), '[]'::json) as v from (select ${projection(sel, table, '_w', { n: 0 })} from _w) _q`, params));
    let r;
    if (req.method === 'POST') {
      const body = await req.json();
      const rows = Array.isArray(body) ? body : [body];
      const cols = [...new Set(rows.flatMap((x) => Object.keys(x)))];
      const list = cols.map(qi).join(', ');
      r = await wrap(`insert into public.${qi(table)} (${list}) select ${list} from json_populate_recordset(null::public.${qi(table)}, ${lit(JSON.stringify(rows))}::json) returning *`, []);
    } else if (req.method === 'PATCH') {
      const body = await req.json();
      const params = [];
      const sets = Object.keys(body).map((k) => `${qi(k)} = _r.${qi(k)}`).join(', ');
      r = await wrap(`update public.${qi(table)} ${alias} set ${sets} from (select * from json_populate_record(null::public.${qi(table)}, ${lit(JSON.stringify(body))}::json)) _r
        ${whereClause(sp, params, alias)} returning ${alias}.*`, params);
    } else if (req.method === 'DELETE') {
      const params = [];
      r = await wrap(`delete from public.${qi(table)} ${alias} ${whereClause(sp, params, alias)} returning ${alias}.*`, params);
    } else {
      return json(405, { message: 'method not allowed' });
    }
    const rows = r.rows[0].v;
    if (!returning) return new Response(null, { status: req.method === 'POST' ? 201 : 204 });
    if (wantObject) {
      if (rows.length !== 1) return json(406, { code: 'PGRST116', message: 'JSON object requested, multiple (or no) rows returned', details: `Results contain ${rows.length} rows`, hint: null });
      return json(req.method === 'POST' ? 201 : 200, rows[0]);
    }
    return json(req.method === 'POST' ? 201 : 200, rows);
  } catch (e) {
    return pgError(e);
  }
}

// ---------------------------------------------------------------- Auth (GoTrue)
const userJson = (u) => ({
  id: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, phone: '',
  email_confirmed_at: '2026-01-01T00:00:00Z', confirmed_at: '2026-01-01T00:00:00Z',
  app_metadata: u.raw_app_meta_data || {}, user_metadata: u.raw_user_meta_data || {}, identities: [],
  created_at: '2026-01-01T00:00:00Z', updated_at: new Date().toISOString(),
});

async function newSession(user) {
  const r = await db.query(`insert into auth.sessions (user_id) values ($1) returning id`, [user.id]);
  const sid = r.rows[0].id;
  const now = Math.floor(Date.now() / 1000);
  return { access_token: makeJwt(user, sid), token_type: 'bearer', expires_in: 3600, expires_at: now + 3600, refresh_token: sid, user: userJson(user) };
}

const authError = (status, msg, code) => json(status, { code: status, error_code: code, msg, error: code, error_description: msg, message: msg });

async function auth(req, url) {
  const path = url.pathname.replace(/^\/auth\/v1/, '');
  if (path === '/token') {
    const grant = url.searchParams.get('grant_type');
    const body = await req.json().catch(() => ({}));
    let user;
    if (grant === 'password') {
      const r = await db.query(`select u.*, coalesce(p.password, $2) as pw from auth.users u left join auth.demo_passwords p on p.user_id = u.id where lower(u.email) = lower($1)`,
        [body.email || '', DEMO_PASSWORD]);
      user = r.rows[0];
      if (!user || user.pw !== body.password) return authError(400, 'Invalid login credentials', 'invalid_credentials');
    } else if (grant === 'refresh_token') {
      const r = await db.query(`select u.* from auth.sessions s join auth.users u on u.id = s.user_id where s.id::text = $1`, [body.refresh_token || '']);
      user = r.rows[0];
      if (!user) return authError(400, 'Invalid Refresh Token: Refresh Token Not Found', 'refresh_token_not_found');
      await db.query(`delete from auth.sessions where id::text = $1`, [body.refresh_token]);
    } else {
      return authError(400, 'unsupported grant type', 'validation_failed');
    }
    if (user.banned_until && new Date(user.banned_until) > new Date()) return authError(400, 'User is banned', 'user_banned');
    return json(200, await newSession(user));
  }
  if (path === '/user') {
    const c = claimsFrom(req);
    if (!c) return authError(401, 'invalid JWT', 'bad_jwt');
    // تغيير كلمة السر من المستخدم نفسه (PUT /user)
    if (req.method === 'PUT') {
      const body = await req.json().catch(() => ({}));
      if (body.password) {
        if (String(body.password).length < 8) return authError(422, 'Password should be at least 8 characters', 'weak_password');
        await db.query(`insert into auth.demo_passwords (user_id, password) values ($1, $2) on conflict (user_id) do update set password = excluded.password`, [c.sub, body.password]);
      }
    }
    const r = await db.query(`select * from auth.users where id = $1`, [c.sub]);
    return r.rows[0] ? json(200, userJson(r.rows[0])) : authError(404, 'User not found', 'user_not_found');
  }
  if (path === '/logout') {
    const c = claimsFrom(req);
    if (c?.session_id) await db.query(`delete from auth.sessions where id = $1`, [c.session_id]);
    return new Response(null, { status: 204 });
  }
  if (path === '/health' || path === '/settings') return json(200, { name: 'GoTrue (demo)' });
  return authError(404, 'not found', 'not_found');
}

// ---------------------------------------------------------------- Functions: admin-users
async function functions(req, url, claims, device) {
  if (!url.pathname.endsWith('/admin-users')) return json(404, { error: 'not found' });
  const isDoctor = claims ? (await asUser(claims, device, (tx) => tx.query(`select public.is_doctor() as v`))).rows[0].v : false;
  if (!isDoctor) return json(403, { error: 'هذه العملية للطبيب فقط' });
  const body = await req.json().catch(() => ({}));
  if (body.action === 'create') {
    const email = String(body.email || '').trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json(400, { error: 'البريد الإلكتروني غير صالح' });
    if (String(body.full_name || '').trim().length < 3) return json(400, { error: 'الاسم قصير جداً' });
    if (String(body.password || '').length < 8) return json(400, { error: 'كلمة السر يجب أن تكون 8 أحرف على الأقل' });
    if (!['doctor', 'secretary', 'assistant'].includes(body.role)) return json(400, { error: 'الدور غير صالح' });
    const exists = await db.query(`select 1 from auth.users where lower(email) = $1`, [email]);
    if (exists.rows.length) return json(400, { error: 'البريد مستخدم لحساب آخر' });
    const r = await db.query(`insert into auth.users (email, raw_app_meta_data, raw_user_meta_data) values ($1, $2::jsonb, $3::jsonb) returning id`,
      [email, { role: body.role }, { full_name: String(body.full_name).trim(), phone: body.phone || null }]);
    const id = r.rows[0].id;
    await db.query(`insert into auth.demo_passwords (user_id, password) values ($1, $2)`, [id, body.password]);
    await asUser(claims, device, (tx) => tx.query(`select public.log_admin_action('create_user', $1::uuid)`, [id]));
    return json(200, { id });
  }
  if (body.action === 'reset_password') {
    if (String(body.password || '').length < 8) return json(400, { error: 'كلمة السر يجب أن تكون 8 أحرف على الأقل' });
    await db.query(`insert into auth.demo_passwords (user_id, password) values ($1, $2) on conflict (user_id) do update set password = excluded.password`,
      [body.user_id, body.password]);
    await asUser(claims, device, (tx) => tx.query(`select public.log_admin_action('reset_password', $1::uuid)`, [body.user_id]));
    return json(200, { ok: true });
  }
  return json(400, { error: 'إجراء غير معروف' });
}

// ---------------------------------------------------------------- Storage
let seedMedia;
const loadSeedMedia = () => (seedMedia ??= fetch(new URL('./media.json', import.meta.url)).then((r) => (r.ok ? r.json() : {})).catch(() => ({})));

async function storage(req, url, claims, device) {
  const p = url.pathname.replace(/^\/storage\/v1/, '');
  let m;
  try {
    // رفع ملف (multipart كما يرسله عميل Supabase)
    if ((req.method === 'POST' || req.method === 'PUT') && (m = p.match(/^\/object\/(?!sign\/)([^/]+)\/(.+)$/))) {
      if (!claims) return json(401, { error: 'unauthorized', message: 'unauthorized' });
      const [bucket, name] = [m[1], decodeURIComponent(m[2])];
      let bytes, mime = req.headers.get('content-type') || 'application/octet-stream';
      if (mime.startsWith('multipart/form-data')) {
        const form = await req.formData();
        const file = [...form.values()].find((v) => v instanceof Blob);
        bytes = new Uint8Array(await file.arrayBuffer());
        mime = file.type || 'image/jpeg';
      } else {
        bytes = new Uint8Array(await req.arrayBuffer());
      }
      // سياسات Storage الحقيقية تُطبق هنا عبر RLS
      await asUser(claims, device, (tx) => tx.query(`insert into storage.objects (bucket_id, name) values ($1, $2)`, [bucket, name]));
      await db.query(`insert into auth.demo_files (bucket, path, mime, data) values ($1, $2, $3, $4) on conflict (bucket, path) do update set data = excluded.data, mime = excluded.mime`,
        [bucket, name, mime, bytes]);
      return json(200, { Key: `${bucket}/${name}`, Id: crypto.randomUUID() });
    }
    const canRead = async (bucket, name) =>
      (await asUser(claims, device, (tx) => tx.query(`select 1 from storage.objects where bucket_id = $1 and name = $2`, [bucket, name]))).rows.length > 0;
    const sign = (bucket, name) => { const t = crypto.randomUUID(); signedTokens.set(t, `${bucket}/${name}`); return `/object/sign/${bucket}/${encodeURI(name)}?token=${t}`; };
    if (req.method === 'POST' && (m = p.match(/^\/object\/sign\/([^/]+)$/))) {
      const body = await req.json();
      const out = [];
      for (const name of body.paths) {
        out.push((await canRead(m[1], name)) ? { path: name, signedURL: sign(m[1], name), error: null } : { path: name, signedURL: null, error: 'Object not found' });
      }
      return json(200, out);
    }
    if (req.method === 'POST' && (m = p.match(/^\/object\/sign\/([^/]+)\/(.+)$/))) {
      const name = decodeURIComponent(m[2]);
      if (!(await canRead(m[1], name))) return json(400, { statusCode: '404', error: 'not_found', message: 'Object not found' });
      return json(200, { signedURL: sign(m[1], name) });
    }
    if (req.method === 'GET' && (m = p.match(/^\/object\/sign\/([^/]+)\/(.+)$/))) {
      const key = `${m[1]}/${decodeURIComponent(m[2])}`;
      if (signedTokens.get(url.searchParams.get('token')) !== key) return json(400, { error: 'invalid signature' });
      const r = await db.query(`select mime, data from auth.demo_files where bucket = $1 and path = $2`, [m[1], decodeURIComponent(m[2])]);
      if (r.rows[0]) return new Response(r.rows[0].data, { headers: { 'content-type': r.rows[0].mime } });
      // صور البيانات التجريبية: ملف واحد منشور مع الصفحة يحوي كل الصور
      const media = await loadSeedMedia();
      const b64 = media[key];
      if (!b64) return json(404, { error: 'not found' });
      return new Response(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)), { headers: { 'content-type': 'image/jpeg' } });
    }
    // تنزيل مباشر بصلاحية المستخدم (storage.download)
    if (req.method === 'GET' && (m = p.match(/^\/object\/(?:authenticated\/)?([^/]+)\/(.+)$/)) && !p.startsWith('/object/sign/') && !p.startsWith('/object/public/')) {
      const bucket = m[1], name = decodeURIComponent(m[2]);
      if (!(await canRead(bucket, name))) return json(400, { statusCode: '404', error: 'not_found', message: 'Object not found' });
      const r = await db.query(`select mime, data from auth.demo_files where bucket = $1 and path = $2`, [bucket, name]);
      if (r.rows[0]) return new Response(r.rows[0].data, { headers: { 'content-type': r.rows[0].mime } });
      const media = await loadSeedMedia();
      const b64 = media[`${bucket}/${name}`];
      if (!b64) return json(404, { error: 'not found' });
      return new Response(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)), { headers: { 'content-type': 'image/jpeg' } });
    }
    if (req.method === 'DELETE' && (m = p.match(/^\/object\/([^/]+)$/))) {
      const body = await req.json();
      const removed = await asUser(claims, device, (tx) => tx.query(`delete from storage.objects where bucket_id = $1 and name = any($2::text[]) returning name`, [m[1], body.prefixes]));
      const names = removed.rows.map((x) => x.name);
      if (names.length) await db.query(`delete from auth.demo_files where bucket = $1 and path = any($2::text[])`, [m[1], names]);
      return json(200, names.map((name) => ({ name })));
    }
    return json(404, { error: 'not found' });
  } catch (e) {
    return json(e.code === '42501' ? 403 : 400, { statusCode: e.code === '42501' ? '403' : '400', error: 'Unauthorized', message: e.message });
  }
}

// ---------------------------------------------------------------- الموجّه
let queue = Promise.resolve();
export function handle(request) {
  // تنفيذ الطلبات بالتسلسل (PGlite اتصال واحد)
  const run = queue.then(() => route(request));
  queue = run.catch(() => {});
  return run;
}

async function route(req) {
  const url = new URL(req.url);
  const claims = claimsFrom(req);
  const device = req.headers.get('x-device');
  try {
    if (url.pathname.startsWith('/auth/v1')) return await auth(req, url);
    if (url.pathname.startsWith('/rest/v1')) return await rest(req, url, claims, device);
    if (url.pathname.startsWith('/storage/v1')) return await storage(req, url, claims, device);
    if (url.pathname.startsWith('/functions/v1')) return await functions(req, url, claims, device);
    return json(404, { message: 'not found' });
  } catch (e) {
    console.error('demo server error', e);
    return json(500, { message: String(e?.message || e) });
  }
}

// ---------------------------------------------------------------- Realtime (قناة شكلية: الاشتراك ينجح بدون أحداث)
export class FakeRealtimeSocket extends EventTarget {
  constructor(url) {
    super();
    this.url = url; this.readyState = 0; this.protocol = ''; this.extensions = ''; this.binaryType = 'blob'; this.bufferedAmount = 0;
    this.onopen = this.onmessage = this.onclose = this.onerror = null;
    setTimeout(() => { this.readyState = 1; this._emit('open', new Event('open')); }, 30);
  }
  _emit(type, ev) { this.dispatchEvent(ev); const h = this['on' + type]; if (h) h.call(this, ev); }
  _reply(msg) { this._emit('message', new MessageEvent('message', { data: JSON.stringify(msg) })); }
  send(data) {
    let m; try { m = JSON.parse(data); } catch (_) { return; }
    const arr = Array.isArray(m);
    const [joinRef, ref, topic, event, payload] = arr ? m : [m.join_ref, m.ref, m.topic, m.event, m.payload];
    let response = {};
    if (event === 'phx_join') {
      const pc = payload?.config?.postgres_changes || [];
      response = { postgres_changes: pc.map((c, i) => ({ ...c, id: i + 1 })) };
    }
    if (['phx_join', 'heartbeat', 'access_token', 'phx_leave'].includes(event)) {
      const reply = { status: 'ok', response };
      setTimeout(() => this._reply(arr ? [joinRef, ref, topic, 'phx_reply', reply] : { join_ref: joinRef, ref, topic, event: 'phx_reply', payload: reply }), 10);
    }
  }
  close() { this.readyState = 3; this._emit('close', new CloseEvent('close', { code: 1000 })); }
}
FakeRealtimeSocket.CONNECTING = 0; FakeRealtimeSocket.OPEN = 1; FakeRealtimeSocket.CLOSING = 2; FakeRealtimeSocket.CLOSED = 3;
