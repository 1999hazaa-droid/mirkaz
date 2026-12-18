/* نسخة التجربة: قاعدة بيانات Postgres تعمل داخل المتصفح (PGlite) بنفس مخطط المنصة وصلاحياته.
   لا يوجد خادم، ولا تُرسل أي بيانات لأي جهة. */
import { PGlite } from './pg/index.js';
import * as SQL from './sql.js';
const { SQL_MOCK, SQL_SCHEMA, SQL_SEED, VERSION } = SQL;
const SQL_MIGRATIONS = SQL.SQL_MIGRATIONS || [];  /* نسخة قديمة مخزّنة من sql.js لا توقف التشغيل */

const NAME = 'mirkaz-demo-' + VERSION;
const EXTRA = `
create schema demo_auth;
create table demo_auth.pw (uid uuid primary key, pw text not null);
create table demo_auth.files (bucket text, name text, data text not null, primary key (bucket, name));
create table demo_auth.ready (ok boolean);
`;
const BLANK = 'data:image/gif;base64,R0lGODlhAQABAIAAAA8/Lv///yH5BAAAAAAALAAAAAABAAEAAAICRAEAOw==';
let pg = null, uid = null, persistent = false, parts = null;
const files = new Map();
const keep = {
  get: k => { try { return localStorage.getItem(k); } catch (e) { return null; } },
  set: (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch (e) { /* التخزين غير متاح */ } }
};
const setUid = v => { uid = v; keep.set(NAME + '-uid', v); };
const ident = s => { if (!/^[a-z_][a-z0-9_]*$/.test(s)) throw new Error('bad identifier'); return '"' + s + '"'; };
const wait = ms => new Promise((_, no) => setTimeout(() => no(new Error('timeout')), ms));

async function open(dataDir, parts) {
  const db = new PGlite({ ...(dataDir ? { dataDir, relaxedDurability: true } : {}), wasmModule: parts.wasm, fsBundle: parts.fs });
  await db.waitReady;
  return db;
}
const isReady = async db => {
  const r = await db.query("select to_regclass('demo_auth.ready') as t");
  return !!r.rows[0].t && (await db.query('select 1 from demo_auth.ready')).rows.length > 0;
};
const drop = name => new Promise(done => {
  try { const q = indexedDB.deleteDatabase(name); q.onsuccess = q.onerror = q.onblocked = () => done(); } catch (e) { done(); }
});

export async function boot(progress = () => {}) {
  progress('تحميل قاعدة البيانات… (قرابة 14 ميجا في المرة الأولى)');
  const get = async f => { const r = await fetch(new URL('./pg/' + f, import.meta.url)); if (!r.ok) throw new Error('تعذّر تحميل ' + f); return r.arrayBuffer(); };
  const [wasmBytes, fsBytes] = await Promise.all([get('postgres.wasm'), get('postgres.data')]);
  progress('تشغيل قاعدة البيانات…');
  parts = { wasm: await WebAssembly.compile(wasmBytes), fs: new Blob([fsBytes]) };
  let ready = false;
  try {
    pg = await Promise.race([open('idb://' + NAME, parts), wait(20000)]);
    persistent = true;
    ready = await isReady(pg);
    if (!ready && (await pg.query("select 1 from pg_namespace where nspname = 'auth'")).rows.length) throw new Error('incomplete');
  } catch (e) {
    console.warn('التخزين الدائم غير متاح:', e.message);
    try { if (pg) await pg.close(); } catch (x) { /* لا شيء */ }
    await drop('/pglite/' + NAME);
    pg = await open(null, parts); persistent = false; ready = false;
  }
  if (!ready) {
    progress('تجهيز الجداول والصلاحيات والبيانات التجريبية…');
    await pg.exec('begin;' + SQL_MOCK + ';' + EXTRA + SQL_SCHEMA + ';' + SQL_SEED + ';insert into demo_auth.ready values (true);commit;');
    await pg.exec("reset role; select set_config('test.uid', '', false)");
    setUid(null);
  } else {
    uid = keep.get(NAME + '-uid') || null;
    if (uid && !(await pg.query('select 1 from auth.users where id = $1', [uid])).rows.length) setUid(null);
  }
  progress('تحديث قاعدة التجربة…');
  await migrate();
  for (const f of (await pg.query('select * from demo_auth.files')).rows) files.set(f.bucket + '/' + f.name, f.data);
  window.supabase = { createClient: () => client };
  return { persistent };
}

/* تحديثات المخطط تُطبَّق مرة واحدة لكل قاعدة، فتبقى بيانات التجربة كما هي */
async function migrate() {
  await pg.exec('create table if not exists demo_auth.migrations (id text primary key, at timestamptz not null default now())');
  const done = new Set((await pg.query('select id from demo_auth.migrations')).rows.map(r => r.id));
  for (const m of SQL_MIGRATIONS) {
    if (done.has(m.id)) continue;
    try {
      await pg.exec(m.sql);
      await pg.query('insert into demo_auth.migrations (id) values ($1)', [m.id]);
    } catch (e) { console.warn('تعذّر تطبيق التحديث ' + m.id + ':', e.message); try { await pg.exec('rollback'); } catch (x) { /* لا شيء */ } }
  }
  await pg.exec("reset role; select set_config('test.uid', '', false)");
}

/* ---------- نسخة احتياطية: ملف واحد فيه كل بيانات التجربة وصورها ---------- */
export async function backup() {
  const blob = await pg.dumpDataDir('gzip');
  const day = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Muscat' });
  return new File([blob], `mirkaz-backup-${day}.tar.gz`, { type: 'application/gzip' });
}
export async function restore(file) {
  // نتحقق من الملف في ذاكرة مؤقتة قبل أن نلمس البيانات الحالية
  const test = await new PGlite({ wasmModule: parts.wasm, fsBundle: parts.fs, loadDataDir: file });
  await test.waitReady;
  const ok = await isReady(test);
  await test.close();
  if (!ok) throw new Error('الملف ليس نسخة احتياطية من مركاز');
  setUid(null);
  try { await pg.close(); } catch (e) { /* لا شيء */ }
  await drop('/pglite/' + NAME);
  const fresh = new PGlite({ dataDir: 'idb://' + NAME, relaxedDurability: true, wasmModule: parts.wasm, fsBundle: parts.fs, loadDataDir: file });
  await fresh.waitReady;
  await fresh.close();
}

export async function reset() {
  setUid(null);
  try { await pg.close(); } catch (e) { /* لا شيء */ }
  await drop('/pglite/' + NAME);
}

/* ---------- الدخول: محاكاة مبسطة لخدمة حسابات Supabase ---------- */
const fail = message => ({ data: null, error: { message } });
const session = async () => {
  if (!uid) return null;
  const r = (await pg.query('select email from auth.users where id = $1', [uid])).rows[0];
  return r ? { user: { id: uid, email: r.email } } : null;
};
const auth = {
  onAuthStateChange: () => ({}),
  getSession: async () => ({ data: { session: await session() }, error: null }),
  signUp: async a => {
    try {
      const phone = a.phone.replace(/^\+/, '');
      const id = (await pg.query('insert into auth.users(phone, raw_user_meta_data) values ($1, $2) returning id', [phone, a.options.data])).rows[0].id;
      await pg.query('insert into demo_auth.pw values ($1, $2)', [id, a.password]);
      setUid(id);
      return { data: { session: await session() }, error: null };
    } catch (e) { return fail(/duplicate|unique/i.test(e.message) ? 'User already registered' : e.message); }
  },
  signInWithPassword: async a => {
    const col = a.email ? 'email' : 'phone', v = a.email || a.phone.replace(/^\+/, '');
    const r = (await pg.query(`select u.id from auth.users u join demo_auth.pw p on p.uid = u.id where u.${col} = $1 and p.pw = $2`, [v, a.password])).rows[0];
    if (!r) return fail('Invalid login credentials');
    setUid(r.id);
    return { data: { session: await session() }, error: null };
  },
  updateUser: async a => {
    try {
      if (a.password) await pg.query('insert into demo_auth.pw values ($1, $2) on conflict (uid) do update set pw = excluded.pw', [uid, a.password]);
      if (a.email) await pg.query('update auth.users set email = $1 where id = $2', [a.email, uid]);
      return { data: {}, error: null };
    } catch (e) { return fail(e.message); }
  },
  signOut: async () => { setUid(null); return { error: null }; },
  verifyOtp: async () => ({ data: {}, error: null }),
  signInWithOtp: async () => ({ data: {}, error: null }),
  resetPasswordForEmail: async () => ({ data: {}, error: null })
};

/* ---------- كل عملية تعمل بدور المستخدم الحالي، فتنطبق عليها صلاحيات القاعدة نفسها ---------- */
const asUser = work => {
  const who = uid;
  return pg.transaction(async tx => {
    await tx.exec('set local role ' + (who ? 'authenticated' : 'anon'));
    await tx.query("select set_config('test.uid', $1, true)", [who || '']);
    return work(tx);
  });
};
const run = async work => {
  try { return { data: JSON.parse(JSON.stringify((await asUser(work)) ?? null)), error: null }; }
  catch (e) { return fail(e.message); }
};
const rpc = (name, args = {}) => run(async tx => {
  const keys = Object.keys(args);
  const list = keys.map((k, i) => `${ident(k)} => $${i + 1}`).join(', ');
  const r = await tx.query(`select coalesce(json_agg(t), '[]') as j from public.${ident(name)}(${list}) t`, keys.map(k => args[k]));
  return r.rows[0].j;
});

function from(table) {
  const t = 'public.' + ident(table);
  const op = { verb: 'select', cols: '*', eq: [], order: null, single: false, row: null };
  const exec = () => run(async tx => {
    const params = [];
    const bind = v => (params.push(v), '$' + params.length);
    const where = () => op.eq.length ? ' where ' + op.eq.map(([c, v]) => `${ident(c)} = ${bind(v)}`).join(' and ') : '';
    if (op.verb === 'select') {
      const cols = op.cols === '*' ? '*' : op.cols.split(',').map(c => ident(c.trim())).join(', ');
      const w = where();
      const r = await tx.query(`select coalesce(json_agg(x), '[]') as j from (select ${cols} from ${t}${w}${op.order ? ' order by ' + ident(op.order) + ' desc' : ''}) x`, params);
      const rows = r.rows[0].j;
      return op.single ? rows[0] || null : rows;
    }
    const keys = op.row ? Object.keys(op.row) : [];
    if (op.verb === 'insert') await tx.query(`insert into ${t} (${keys.map(ident).join(', ')}) values (${keys.map(k => bind(op.row[k])).join(', ')})`, params);
    if (op.verb === 'update') { const set = keys.map(k => `${ident(k)} = ${bind(op.row[k])}`).join(', '); await tx.query(`update ${t} set ${set}${where()}`, params); }
    if (op.verb === 'delete') { const w = where(); await tx.query(`delete from ${t}${w}`, params); }
    return null;
  });
  const q = {
    select: c => (op.cols = c || '*', q), insert: v => (op.verb = 'insert', op.row = v, q), update: v => (op.verb = 'update', op.row = v, q),
    delete: () => (op.verb = 'delete', q), eq: (c, v) => (op.eq.push([c, v]), q), order: c => (op.order = c, q), range: () => q,
    maybeSingle: () => (op.single = true, q), single: () => (op.single = true, q), then: (a, b) => exec().then(a, b)
  };
  return q;
}

/* ---------- الصور: تبقى داخل متصفحك ---------- */
const asDataUrl = blob => new Promise((done, no) => { const r = new FileReader(); r.onload = () => done(r.result); r.onerror = () => no(r.error); r.readAsDataURL(blob); });
const storage = {
  from: bucket => ({
    upload: async (path, blob) => {
      const data = await asDataUrl(blob);
      const r = await run(async tx => { await tx.query('insert into storage.objects(bucket_id, name) values ($1, $2)', [bucket, path]); });
      if (!r.error) { await pg.query('insert into demo_auth.files values ($1, $2, $3) on conflict (bucket, name) do update set data = excluded.data', [bucket, path, data]); files.set(bucket + '/' + path, data); }
      return r;
    },
    list: prefix => run(async tx => (await tx.query('select name from storage.objects where bucket_id = $1 and name like $2', [bucket, prefix + '/%'])).rows.map(r => ({ name: r.name.slice(r.name.indexOf('/') + 1) }))),
    remove: async paths => {
      const r = await run(async tx => { for (const p of paths) await tx.query('delete from storage.objects where bucket_id = $1 and name = $2', [bucket, p]); });
      if (!r.error) for (const p of paths) {
        if (!(await pg.query('select 1 from storage.objects where bucket_id = $1 and name = $2', [bucket, p])).rows.length) {
          await pg.query('delete from demo_auth.files where bucket = $1 and name = $2', [bucket, p]); files.delete(bucket + '/' + p);
        }
      }
      return r;
    },
    createSignedUrl: async path => {
      const r = await run(async tx => (await tx.query('select 1 from storage.objects where bucket_id = $1 and name = $2', [bucket, path])).rows.length);
      return r.data ? { data: { signedUrl: files.get(bucket + '/' + path) || BLANK }, error: null } : fail('Object not found');
    },
    getPublicUrl: path => ({ data: { publicUrl: (bucket === 'media' && files.get(bucket + '/' + path)) || BLANK } })
  })
};

const client = { from, rpc, auth, storage };
