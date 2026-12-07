-- =====================================================================
-- ABSENSI NAPOCUT - skema Supabase (face recognition + lokasi)
-- Jalankan SELURUH file ini sekali di Supabase > SQL Editor (project baru
-- atau terpisah dari WMS). Semua tabel dikunci RLS; akses hanya lewat RPC.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------- Tabel ----------
create table if not exists public.pengaturan (
  key   text primary key,
  value text not null
);

create table if not exists public.karyawan (
  id            bigserial primary key,
  kode          text not null unique,          -- NP1, NP2, ...
  nama          text not null,                 -- nama singkat (dipakai di rekap absen)
  nama_lengkap  text,
  divisi        text not null default '-',
  bank          text,
  no_rekening   text,
  gaji_harian   numeric not null default 0,
  jobdesk       text,
  urutan        int not null default 0,
  aktif         boolean not null default true,
  dibuat        timestamptz not null default now()
);

create table if not exists public.wajah_sampel (
  id          bigserial primary key,
  karyawan_id bigint not null references public.karyawan(id) on delete cascade,
  descriptor  float8[] not null check (array_length(descriptor, 1) = 128),
  dibuat      timestamptz not null default now()
);
create index if not exists wajah_sampel_karyawan_idx on public.wajah_sampel(karyawan_id);

create table if not exists public.lokasi_kerja (
  id       bigserial primary key,
  nama     text not null,
  lat      double precision not null,
  lng      double precision not null,
  radius_m int not null default 100 check (radius_m between 10 and 5000),
  aktif    boolean not null default true
);

create table if not exists public.absensi (
  id          bigserial primary key,
  karyawan_id bigint not null references public.karyawan(id) on delete cascade,
  tanggal     date not null,
  waktu       timestamptz not null default now(),
  aksi        text not null check (aksi in ('Masuk','Pulang','Masuk Lembur','Pulang Lembur')),
  sumber      text not null default 'wajah' check (sumber in ('wajah','manual')),
  lokasi_id   bigint references public.lokasi_kerja(id) on delete set null,
  jarak_m     numeric,
  lat         double precision,
  lng         double precision,
  akurasi_m   numeric,
  skor_wajah  numeric,
  catatan     text
);
create index if not exists absensi_tgl_idx on public.absensi(tanggal, karyawan_id);

create table if not exists public.admin_akun (
  id          int primary key default 1 check (id = 1),
  hash        text not null,
  wajib_ganti boolean not null default true
);
create table if not exists public.admin_sesi (
  hash    text primary key,
  expires timestamptz not null
);
create table if not exists public.admin_gagal (
  waktu timestamptz not null default now()
);

alter table public.pengaturan    enable row level security;
alter table public.karyawan      enable row level security;
alter table public.wajah_sampel  enable row level security;
alter table public.lokasi_kerja  enable row level security;
alter table public.absensi       enable row level security;
alter table public.admin_akun    enable row level security;
alter table public.admin_sesi    enable row level security;
alter table public.admin_gagal   enable row level security;
revoke all on public.pengaturan, public.karyawan, public.wajah_sampel, public.lokasi_kerja,
              public.absensi, public.admin_akun, public.admin_sesi, public.admin_gagal from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

-- ---------- Data awal ----------
insert into public.pengaturan(key, value) values
  ('jam_masuk',          '09:00'),   -- jam masuk standar
  ('jam_pulang',         '17:00'),   -- jam pulang standar
  ('jam_bayar_per_hari', '7'),       -- 8 jam di tempat - 1 jam istirahat
  ('istirahat_mulai',    '12:00'),
  ('istirahat_selesai',  '13:00'),
  ('maks_akurasi_m',     '100'),     -- GPS harus lebih akurat dari ini
  ('ambang_wajah',       '0.5'),     -- makin kecil makin ketat (0.4-0.6)
  ('zona',               'Asia/Jakarta')
on conflict (key) do nothing;

-- PASSWORD ADMIN AWAL: ganti-password-ini  (aplikasi akan memaksa diganti saat login pertama)
insert into public.admin_akun(id, hash, wajib_ganti)
values (1, extensions.crypt('ganti-password-ini', extensions.gen_salt('bf')), true)
on conflict (id) do nothing;

-- Karyawan awal (dari slip 24-30 Nov 2026). CEK ULANG nomor rekening & gaji.
insert into public.karyawan(kode, nama, nama_lengkap, divisi, bank, no_rekening, gaji_harian, jobdesk, urutan) values
 ('NP8','Fauzi','Fauzi Akbar','Outbound','BCA','5500050138',150000,'IDENTIFIKASI BARANG FINISH GOODS, STOCKING DAN PUTAWAY',1),
 ('NP1','Aura','Aura Nazila','QC','BCA','2280314806',100000,'QC PPP36, PPPR, PPP to PTK restock Vol 4, PPP to PTK36, Afina Embro Step 1, Hafsah',2),
 ('NP2','Bella','Syifana Bellah','QC','BCA','2480598116',100000,'QC PPP36, PPPR, PPP to PTK restock Vol 4, PPP to PTK36, Afina Embro Step 1, Hafsah',3),
 ('NP4','Fitri','Fitriyah Maulida','QC','BCA','2480621851',100000,'QC PPP36, PPPR, PPP to PTK restock Vol 4, PPP to PTK36, Afina Embro Step 1, Hafsah',4),
 ('NP3','Syifa','Syifa Fauziah','QC','BCA','2480627566',100000,'QC PPP36, PPPR, PPP to PTK restock Vol 4, PPP to PTK36, Afina Embro Step 1, Hafsah',5),
 ('NP5','Salsa','Salsa Sabila','QC','BLUE BCA','2386684553',100000,'QC PPP36, PPPR, PPP to PTK restock Vol 4, PPP to PTK36, Afina Embro Step 1, Hafsah',6),
 ('NP10','Vicky','Vicky','Outbound','BCA','5490987900',150000,'Raw Material Controller, Picker Raw Material',7),
 ('NP12','Rafli','Mohammad Rafli','Outbound','BCA','7560492671',130000,'Checking barang, Stocking barang & Picking barang finish goods ke toko dan picking',8),
 ('NP13','Refi','Refi Yadi','Outbound','BCA','7550393501',130000,'Checking barang, Stocking barang & Picking barang finish goods ke toko dan picking',9),
 ('NP11','Alfian','Alfian Fajry','Outbound','Seabank','901417168249',150000,'IDENTIFIKASI BARANG FINISH GOODS, STOCKING DAN PUTAWAY',10),
 ('NP9','Ali','Ali','Outbound','BCA','2780045992',150000,'Putaway barang dari QC ke Stock, Picking barang untuk kirim ke vendor',11),
 ('NP7','Rafid','Rafid','Outbound','BCA','7621480930',150000,'Stocking barang, Picking barang finish goods ke toko dan picking raw material untuk ke vendor',12),
 ('NP6','Tisaga','Tisaga','Outbound','BCA','6085037521',150000,'Stocking barang, Picking barang finish goods ke toko dan picking raw material untuk ke vendor',13)
on conflict (kode) do nothing;

-- ---------- Helper internal (tidak boleh dipanggil dari luar) ----------
create or replace function public._set(p_key text) returns text
language sql stable set search_path = public as $$
  select value from public.pengaturan where key = p_key
$$;

create or replace function public._admin_ok(p_token text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if p_token is null or not exists (
    select 1 from public.admin_sesi
    where hash = encode(extensions.digest(p_token, 'sha256'), 'hex') and expires > now()
  ) then
    raise exception 'UNAUTHORIZED' using errcode = '28000';
  end if;
end $$;

create or replace function public._jarak_m(lat1 float8, lng1 float8, lat2 float8, lng2 float8) returns float8
language sql immutable as $$
  select 6371000 * 2 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)))
$$;

-- Hitung satu hari kerja satu karyawan menurut aturan jam kerja.
create or replace function public._hitung_hari(p_masuk time, p_pulang time, p_ml time, p_pl time) returns jsonb
language plpgsql stable set search_path = public as $$
declare
  v_jm  time    := public._set('jam_masuk')::time;
  v_jp  time    := public._set('jam_pulang')::time;
  v_ib  time    := public._set('istirahat_mulai')::time;
  v_ie  time    := public._set('istirahat_selesai')::time;
  v_std numeric := public._set('jam_bayar_per_hari')::numeric;
  v_hadir int := 0; v_jam numeric := 0; v_pagi int := 0; v_sore int := 0; v_cat text := '';
  v_s time; v_base time; v_work numeric; v_brk numeric;
begin
  if p_masuk is not null then
    v_hadir := 1;
    if p_pulang is null then
      v_jam := v_std; v_cat := 'Tidak ada tap Pulang (dihitung penuh)';
    elsif p_pulang >= v_jp then
      v_jam := v_std;
    else
      v_s := greatest(p_masuk, v_jm);
      v_work := greatest(0, extract(epoch from (p_pulang - v_s)));
      v_brk  := greatest(0, extract(epoch from (least(p_pulang, v_ie) - greatest(v_s, v_ib))));
      v_jam  := least(v_std, round((v_work - v_brk) / 3600.0));
      v_cat  := 'Pulang lebih awal (jam dihitung sesuai kehadiran)';
    end if;
  end if;
  -- Lembur pagi: tap Masuk Lembur sebelum jam masuk standar = 1 jam
  if p_ml is not null and p_ml < v_jm then v_pagi := 1; end if;
  -- Lembur sore/malam: dari jam pulang standar (atau Masuk Lembur sesi malam) s.d. Pulang Lembur, bulat ke jam terdekat
  if p_pl is not null then
    v_base := case when p_ml is not null and p_ml >= v_jp then p_ml else v_jp end;
    if p_pl > v_base then v_sore := round(extract(epoch from (p_pl - v_base)) / 3600.0); end if;
  end if;
  if p_ml is not null and p_pl is null and p_ml >= v_jp then
    v_cat := trim(both ' ;' from v_cat || '; Masuk Lembur sore tanpa Pulang Lembur');
  end if;
  return jsonb_build_object('hadir', v_hadir, 'jam', v_jam, 'lembur_pagi', v_pagi, 'lembur_sore', v_sore, 'catatan', v_cat);
end $$;

revoke execute on function public._set(text), public._admin_ok(text), public._jarak_m(float8,float8,float8,float8),
  public._hitung_hari(time,time,time,time) from public, anon, authenticated;

-- ---------- RPC publik (halaman absen) ----------
create or replace function public.absen_info() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'lokasi', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'nama', nama, 'lat', lat, 'lng', lng, 'radius_m', radius_m) order by id)
                        from public.lokasi_kerja where aktif), '[]'::jsonb),
    'maks_akurasi_m', public._set('maks_akurasi_m')::numeric,
    'jam_masuk', public._set('jam_masuk'),
    'jam_pulang', public._set('jam_pulang'))
$$;

create or replace function public.absen_submit(p_desc jsonb, p_aksi text, p_lat float8, p_lng float8, p_akurasi float8)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_zona   text := public._set('zona');
  v_maks   numeric := public._set('maks_akurasi_m')::numeric;
  v_amb    numeric := public._set('ambang_wajah')::numeric;
  v_desc   float8[];
  v_lok    record;
  v_jarak  float8;
  v_best   record; v_second numeric;
  v_tgl    date := (now() at time zone v_zona)::date;
  v_jam    text;
  v_id     bigint;
begin
  if p_aksi is null or p_aksi not in ('Masuk','Pulang','Masuk Lembur','Pulang Lembur') then
    return jsonb_build_object('ok', false, 'pesan', 'Jenis absen tidak valid');
  end if;
  if p_desc is null or jsonb_typeof(p_desc) <> 'array' or jsonb_array_length(p_desc) <> 128 then
    return jsonb_build_object('ok', false, 'pesan', 'Data wajah tidak valid');
  end if;
  if p_lat is null or p_lng is null or p_akurasi is null then
    return jsonb_build_object('ok', false, 'pesan', 'Lokasi tidak terbaca. Aktifkan GPS dan izinkan akses lokasi');
  end if;
  if p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    return jsonb_build_object('ok', false, 'pesan', 'Koordinat tidak valid');
  end if;

  -- 1) Lokasi
  select l.*, public._jarak_m(p_lat, p_lng, l.lat, l.lng) as jarak into v_lok
  from public.lokasi_kerja l where l.aktif
  order by public._jarak_m(p_lat, p_lng, l.lat, l.lng) limit 1;
  if not found then
    return jsonb_build_object('ok', false, 'pesan', 'Lokasi kerja belum diatur oleh admin');
  end if;
  v_jarak := v_lok.jarak;
  if p_akurasi > v_maks then
    return jsonb_build_object('ok', false, 'pesan',
      format('Akurasi GPS kurang baik (%s m, maksimal %s m). Coba lagi di area terbuka', round(p_akurasi::numeric), v_maks));
  end if;
  if v_jarak > v_lok.radius_m then
    return jsonb_build_object('ok', false, 'pesan',
      format('Anda di luar area absen (jarak %s m dari %s, maksimal %s m)', round(v_jarak::numeric), v_lok.nama, v_lok.radius_m));
  end if;

  -- 2) Wajah (cocokkan ke semua karyawan aktif; ambil jarak terkecil per karyawan)
  v_desc := array(select x::float8 from jsonb_array_elements_text(p_desc) x);
  create temp table if not exists _cocok(karyawan_id bigint, d numeric) on commit drop;
  truncate _cocok;
  insert into _cocok
  select w.karyawan_id,
         min((select sqrt(sum((a - b) ^ 2)) from unnest(w.descriptor, v_desc) as t(a, b)))::numeric
  from public.wajah_sampel w join public.karyawan k on k.id = w.karyawan_id and k.aktif
  group by w.karyawan_id;

  select karyawan_id, d into v_best from _cocok order by d limit 1;
  if not found or v_best.d > v_amb then
    return jsonb_build_object('ok', false, 'pesan', 'Wajah tidak dikenali. Pastikan wajah terlihat jelas dan sudah terdaftar');
  end if;
  select d into v_second from _cocok where karyawan_id <> v_best.karyawan_id order by d limit 1;
  if v_second is not null and v_second - v_best.d < 0.04 then
    return jsonb_build_object('ok', false, 'pesan', 'Wajah ambigu, coba lagi dengan pencahayaan lebih baik');
  end if;

  -- 3) Urutan absen hari ini
  perform pg_advisory_xact_lock(v_best.karyawan_id);
  if exists (select 1 from public.absensi where karyawan_id = v_best.karyawan_id and tanggal = v_tgl and aksi = p_aksi) then
    select to_char(waktu at time zone v_zona, 'HH24:MI') into v_jam from public.absensi
      where karyawan_id = v_best.karyawan_id and tanggal = v_tgl and aksi = p_aksi order by waktu limit 1;
    return jsonb_build_object('ok', false, 'pesan', format('%s sudah absen "%s" hari ini (jam %s)',
      (select nama from public.karyawan where id = v_best.karyawan_id), p_aksi, v_jam));
  end if;
  if p_aksi = 'Pulang' and not exists (select 1 from public.absensi where karyawan_id = v_best.karyawan_id and tanggal = v_tgl and aksi = 'Masuk') then
    return jsonb_build_object('ok', false, 'pesan', 'Belum absen Masuk hari ini');
  end if;
  if p_aksi = 'Pulang Lembur' and not exists (select 1 from public.absensi where karyawan_id = v_best.karyawan_id and tanggal = v_tgl and aksi = 'Masuk Lembur') then
    return jsonb_build_object('ok', false, 'pesan', 'Belum absen Masuk Lembur hari ini');
  end if;

  insert into public.absensi(karyawan_id, tanggal, aksi, sumber, lokasi_id, jarak_m, lat, lng, akurasi_m, skor_wajah)
  values (v_best.karyawan_id, v_tgl, p_aksi, 'wajah', v_lok.id, round(v_jarak::numeric, 1), p_lat, p_lng, round(p_akurasi::numeric, 1), round(v_best.d, 4))
  returning id into v_id;

  return jsonb_build_object('ok', true, 'id', v_id, 'aksi', p_aksi,
    'nama', (select nama from public.karyawan where id = v_best.karyawan_id),
    'divisi', (select divisi from public.karyawan where id = v_best.karyawan_id),
    'jam', to_char(now() at time zone v_zona, 'HH24:MI:SS'),
    'jarak_m', round(v_jarak::numeric));
end $$;

-- ---------- RPC admin ----------
create or replace function public.admin_login(p_password text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_ak record; v_token text;
begin
  if (select count(*) from public.admin_gagal where waktu > now() - interval '10 minutes') >= 10 then
    return jsonb_build_object('ok', false, 'pesan', 'Terlalu banyak percobaan gagal. Coba lagi 10 menit lagi');
  end if;
  select * into v_ak from public.admin_akun where id = 1;
  if not found or v_ak.hash <> extensions.crypt(coalesce(p_password, ''), v_ak.hash) then
    insert into public.admin_gagal default values;
    return jsonb_build_object('ok', false, 'pesan', 'Password salah');
  end if;
  delete from public.admin_sesi where expires < now();
  v_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  insert into public.admin_sesi(hash, expires) values (encode(extensions.digest(v_token, 'sha256'), 'hex'), now() + interval '12 hours');
  return jsonb_build_object('ok', true, 'token', v_token, 'wajib_ganti', v_ak.wajib_ganti);
end $$;

create or replace function public.admin_logout(p_token text) returns void
language sql security definer set search_path = public, extensions as $$
  delete from public.admin_sesi where hash = encode(extensions.digest(p_token, 'sha256'), 'hex')
$$;

create or replace function public.admin_ganti_password(p_token text, p_baru text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform public._admin_ok(p_token);
  if p_baru is null or length(p_baru) < 8 then
    return jsonb_build_object('ok', false, 'pesan', 'Password minimal 8 karakter');
  end if;
  if p_baru = 'ganti-password-ini' then
    return jsonb_build_object('ok', false, 'pesan', 'Gunakan password yang berbeda dari password awal');
  end if;
  update public.admin_akun set hash = extensions.crypt(p_baru, extensions.gen_salt('bf')), wajib_ganti = false where id = 1;
  delete from public.admin_sesi where hash <> encode(extensions.digest(p_token, 'sha256'), 'hex');
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.karyawan_list(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.urutan, x.id) from (
    select k.id, k.kode, k.nama, k.nama_lengkap, k.divisi, k.bank, k.no_rekening, k.gaji_harian, k.jobdesk, k.urutan, k.aktif,
           (select count(*) from public.wajah_sampel w where w.karyawan_id = k.id) as jumlah_wajah
    from public.karyawan k) x), '[]'::jsonb);
end $$;

create or replace function public.karyawan_simpan(p_token text, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  perform public._admin_ok(p_token);
  if coalesce(trim(p->>'kode'), '') = '' or coalesce(trim(p->>'nama'), '') = '' then
    return jsonb_build_object('ok', false, 'pesan', 'Kode dan nama wajib diisi');
  end if;
  if nullif(p->>'id', '') is null then
    insert into public.karyawan(kode, nama, nama_lengkap, divisi, bank, no_rekening, gaji_harian, jobdesk, urutan, aktif)
    values (trim(p->>'kode'), trim(p->>'nama'), p->>'nama_lengkap', coalesce(nullif(p->>'divisi',''), '-'), p->>'bank', p->>'no_rekening',
            coalesce((p->>'gaji_harian')::numeric, 0), p->>'jobdesk', coalesce((p->>'urutan')::int, 0), coalesce((p->>'aktif')::boolean, true))
    returning id into v_id;
  else
    update public.karyawan set kode = trim(p->>'kode'), nama = trim(p->>'nama'), nama_lengkap = p->>'nama_lengkap',
      divisi = coalesce(nullif(p->>'divisi',''), '-'), bank = p->>'bank', no_rekening = p->>'no_rekening',
      gaji_harian = coalesce((p->>'gaji_harian')::numeric, 0), jobdesk = p->>'jobdesk',
      urutan = coalesce((p->>'urutan')::int, 0), aktif = coalesce((p->>'aktif')::boolean, true)
    where id = (p->>'id')::bigint returning id into v_id;
  end if;
  return jsonb_build_object('ok', true, 'id', v_id);
exception when unique_violation then
  return jsonb_build_object('ok', false, 'pesan', 'Kode karyawan sudah dipakai');
end $$;

create or replace function public.wajah_simpan(p_token text, p_karyawan_id bigint, p_descs jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e jsonb; n int := 0;
begin
  perform public._admin_ok(p_token);
  if jsonb_typeof(p_descs) <> 'array' or jsonb_array_length(p_descs) < 3 or jsonb_array_length(p_descs) > 12 then
    return jsonb_build_object('ok', false, 'pesan', 'Butuh 3-12 sampel wajah');
  end if;
  for e in select * from jsonb_array_elements(p_descs) loop
    if jsonb_array_length(e) <> 128 then
      return jsonb_build_object('ok', false, 'pesan', 'Format sampel wajah tidak valid');
    end if;
  end loop;
  delete from public.wajah_sampel where karyawan_id = p_karyawan_id;
  for e in select * from jsonb_array_elements(p_descs) loop
    insert into public.wajah_sampel(karyawan_id, descriptor)
    values (p_karyawan_id, array(select x::float8 from jsonb_array_elements_text(e) x));
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'jumlah', n);
end $$;

create or replace function public.wajah_hapus(p_token text, p_karyawan_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  delete from public.wajah_sampel where karyawan_id = p_karyawan_id;
end $$;

create or replace function public.lokasi_list(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  return coalesce((select jsonb_agg(to_jsonb(l) order by l.id) from public.lokasi_kerja l), '[]'::jsonb);
end $$;

create or replace function public.lokasi_simpan(p_token text, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  if coalesce(trim(p->>'nama'), '') = '' then return jsonb_build_object('ok', false, 'pesan', 'Nama lokasi wajib diisi'); end if;
  if nullif(p->>'id', '') is null then
    insert into public.lokasi_kerja(nama, lat, lng, radius_m, aktif)
    values (trim(p->>'nama'), (p->>'lat')::float8, (p->>'lng')::float8, coalesce((p->>'radius_m')::int, 100), coalesce((p->>'aktif')::boolean, true));
  else
    update public.lokasi_kerja set nama = trim(p->>'nama'), lat = (p->>'lat')::float8, lng = (p->>'lng')::float8,
      radius_m = coalesce((p->>'radius_m')::int, 100), aktif = coalesce((p->>'aktif')::boolean, true)
    where id = (p->>'id')::bigint;
  end if;
  return jsonb_build_object('ok', true);
exception when others then
  return jsonb_build_object('ok', false, 'pesan', 'Data lokasi tidak valid (radius 10-5000 m)');
end $$;

create or replace function public.lokasi_hapus(p_token text, p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  delete from public.lokasi_kerja where id = p_id;
end $$;

create or replace function public.pengaturan_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  return (select jsonb_object_agg(key, value) from public.pengaturan);
end $$;

create or replace function public.pengaturan_simpan(p_token text, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e record;
begin
  perform public._admin_ok(p_token);
  for e in select * from jsonb_each_text(p) loop
    if e.key in ('jam_masuk','jam_pulang','jam_bayar_per_hari','istirahat_mulai','istirahat_selesai','maks_akurasi_m','ambang_wajah') then
      update public.pengaturan set value = e.value where key = e.key;
    end if;
  end loop;
  return jsonb_build_object('ok', true);
exception when others then
  return jsonb_build_object('ok', false, 'pesan', 'Nilai pengaturan tidak valid');
end $$;

create or replace function public.absensi_list(p_token text, p_dari date, p_sampai date, p_karyawan_id bigint default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_zona text := public._set('zona');
begin
  perform public._admin_ok(p_token);
  if p_sampai - p_dari > 92 then raise exception 'Rentang maksimal 93 hari'; end if;
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.waktu, x.id) from (
    select a.id, a.waktu, a.tanggal, to_char(a.tanggal, 'DD/MM/YYYY') as tgl,
           to_char(a.waktu at time zone v_zona, 'HH24:MI:SS') as jam,
           k.kode, k.nama, k.divisi, a.aksi, 'Minggu ke-' || extract(week from a.tanggal)::int as minggu,
           a.sumber, a.jarak_m, a.akurasi_m, a.skor_wajah, a.catatan, a.karyawan_id
    from public.absensi a join public.karyawan k on k.id = a.karyawan_id
    where a.tanggal between p_dari and p_sampai and (p_karyawan_id is null or a.karyawan_id = p_karyawan_id)) x), '[]'::jsonb);
end $$;

create or replace function public.absensi_tambah(p_token text, p_karyawan_id bigint, p_tanggal date, p_aksi text, p_jam text, p_catatan text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_zona text := public._set('zona'); v_ts timestamptz;
begin
  perform public._admin_ok(p_token);
  if p_aksi not in ('Masuk','Pulang','Masuk Lembur','Pulang Lembur') then
    return jsonb_build_object('ok', false, 'pesan', 'Jenis absen tidak valid');
  end if;
  v_ts := (p_tanggal::text || ' ' || p_jam)::timestamp at time zone v_zona;
  insert into public.absensi(karyawan_id, tanggal, waktu, aksi, sumber, catatan)
  values (p_karyawan_id, p_tanggal, v_ts, p_aksi, 'manual', coalesce(nullif(p_catatan, ''), 'Koreksi admin'));
  return jsonb_build_object('ok', true);
exception when others then
  return jsonb_build_object('ok', false, 'pesan', 'Data tidak valid (cek tanggal dan jam)');
end $$;

-- Lupa absen / izin: isi Masuk (jam masuk standar) + Pulang (jam pulang standar) untuk yang belum ada.
create or replace function public.absensi_hadir_penuh(p_token text, p_karyawan_id bigint, p_tanggal date, p_catatan text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_zona text := public._set('zona'); v_jm text := public._set('jam_masuk'); v_jp text := public._set('jam_pulang');
begin
  perform public._admin_ok(p_token);
  if not exists (select 1 from public.absensi where karyawan_id = p_karyawan_id and tanggal = p_tanggal and aksi = 'Masuk') then
    insert into public.absensi(karyawan_id, tanggal, waktu, aksi, sumber, catatan)
    values (p_karyawan_id, p_tanggal, (p_tanggal::text || ' ' || v_jm)::timestamp at time zone v_zona, 'Masuk', 'manual', coalesce(nullif(p_catatan,''), 'Lupa absen, hadir penuh'));
  end if;
  if not exists (select 1 from public.absensi where karyawan_id = p_karyawan_id and tanggal = p_tanggal and aksi = 'Pulang') then
    insert into public.absensi(karyawan_id, tanggal, waktu, aksi, sumber, catatan)
    values (p_karyawan_id, p_tanggal, (p_tanggal::text || ' ' || v_jp)::timestamp at time zone v_zona, 'Pulang', 'manual', coalesce(nullif(p_catatan,''), 'Lupa absen, hadir penuh'));
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.absensi_hapus(p_token text, p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_ok(p_token);
  delete from public.absensi where id = p_id;
end $$;

-- Rekap penggajian (format slip) untuk satu periode.
create or replace function public.payroll_rekap(p_token text, p_dari date, p_sampai date) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_zona text := public._set('zona');
  v_std  numeric := public._set('jam_bayar_per_hari')::numeric;
  k record; d record; h jsonb; hari jsonb;
  v_hk int; v_jam numeric; v_lem numeric; v_res jsonb := '[]'::jsonb; v_total numeric := 0; v_tp numeric;
begin
  perform public._admin_ok(p_token);
  if p_sampai - p_dari > 92 then raise exception 'Rentang maksimal 93 hari'; end if;
  for k in select * from public.karyawan where aktif order by urutan, id loop
    v_hk := 0; v_jam := 0; v_lem := 0; hari := '[]'::jsonb;
    for d in
      select a.tanggal,
        min((a.waktu at time zone v_zona)::time) filter (where a.aksi = 'Masuk')         as masuk,
        max((a.waktu at time zone v_zona)::time) filter (where a.aksi = 'Pulang')        as pulang,
        min((a.waktu at time zone v_zona)::time) filter (where a.aksi = 'Masuk Lembur')  as ml,
        max((a.waktu at time zone v_zona)::time) filter (where a.aksi = 'Pulang Lembur') as pl
      from public.absensi a
      where a.karyawan_id = k.id and a.tanggal between p_dari and p_sampai
      group by a.tanggal order by a.tanggal
    loop
      h := public._hitung_hari(d.masuk, d.pulang, d.ml, d.pl);
      v_hk  := v_hk  + (h->>'hadir')::int;
      v_jam := v_jam + (h->>'jam')::numeric;
      v_lem := v_lem + (h->>'lembur_pagi')::int + (h->>'lembur_sore')::int;
      hari := hari || jsonb_build_object('tanggal', to_char(d.tanggal, 'DD/MM/YYYY'),
        'masuk', to_char(d.masuk, 'HH24:MI:SS'), 'pulang', to_char(d.pulang, 'HH24:MI:SS'),
        'masuk_lembur', to_char(d.ml, 'HH24:MI:SS'), 'pulang_lembur', to_char(d.pl, 'HH24:MI:SS'),
        'jam', (h->>'jam')::numeric, 'lembur_pagi', (h->>'lembur_pagi')::int, 'lembur_sore', (h->>'lembur_sore')::int,
        'catatan', h->>'catatan');
    end loop;
    v_tp := round((v_jam + v_lem) * k.gaji_harian / v_std);
    v_total := v_total + v_tp;
    v_res := v_res || jsonb_build_object('id', k.id, 'kode', k.kode, 'nama', k.nama, 'nama_lengkap', coalesce(k.nama_lengkap, k.nama),
      'divisi', k.divisi, 'bank', k.bank, 'no_rekening', k.no_rekening, 'jobdesk', k.jobdesk, 'gaji_harian', k.gaji_harian,
      'hari_kerja', v_hk, 'jam_kerja', v_jam, 'lembur', v_lem, 'total_jam', v_jam + v_lem,
      'gaji_perjam', round(k.gaji_harian / v_std, 2), 'total', v_tp, 'hari', hari);
  end loop;
  return jsonb_build_object('karyawan', v_res, 'total', v_total, 'jam_per_hari', v_std);
end $$;

-- ---------- Hak akses RPC (frontend memakai anon key) ----------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.absen_info(),
  public.absen_submit(jsonb, text, float8, float8, float8),
  public.admin_login(text),
  public.admin_logout(text),
  public.admin_ganti_password(text, text),
  public.karyawan_list(text),
  public.karyawan_simpan(text, jsonb),
  public.wajah_simpan(text, bigint, jsonb),
  public.wajah_hapus(text, bigint),
  public.lokasi_list(text),
  public.lokasi_simpan(text, jsonb),
  public.lokasi_hapus(text, bigint),
  public.pengaturan_get(text),
  public.pengaturan_simpan(text, jsonb),
  public.absensi_list(text, date, date, bigint),
  public.absensi_tambah(text, bigint, date, text, text, text),
  public.absensi_hadir_penuh(text, bigint, date, text),
  public.absensi_hapus(text, bigint),
  public.payroll_rekap(text, date, date)
to anon;
