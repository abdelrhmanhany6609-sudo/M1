-- ============================================================
-- إعداد قاعدة بيانات buy me على Supabase
-- الخطوات:
-- 1) أنشئ مشروع على supabase.com
-- 2) افتح SQL Editor والصق الملف ده كله واضغط Run
-- 3) Authentication ← Users ← Add user: اكتب إيميلك وكلمة سر (فعّل Auto Confirm)
-- 4) Authentication ← Sign In / Providers: أوقف "Allow new users to sign up"
--    (مهم جداً: عشان ما حدش غيرك يقدر يسجّل ويبقى أدمن)
-- 5) Project Settings ← API: انسخ Project URL و anon public key وحطهم في config.js
-- ============================================================

create table if not exists store_data (
  id int primary key default 1 check (id = 1),
  data jsonb not null,
  updated_at timestamptz default now()
);

create table if not exists orders (
  id uuid primary key default gen_random_uuid(),
  no text unique not null check (char_length(no) <= 20),
  name text not null check (char_length(name) <= 80),
  phone text not null check (char_length(phone) <= 20),
  addr text not null check (char_length(addr) <= 300),
  items jsonb not null default '[]',
  total numeric not null default 0 check (total >= 0),
  coupon text,
  status text not null default 'جديد',
  cancel_by text,
  cancelled_at timestamptz,
  created_at timestamptz not null default now()
);

alter table store_data enable row level security;
alter table orders enable row level security;

-- بيانات المتجر: القراءة للجميع، والكتابة للأدمن المسجّل فقط
drop policy if exists "public read store" on store_data;
drop policy if exists "admin insert store" on store_data;
drop policy if exists "admin update store" on store_data;
create policy "public read store" on store_data for select to anon, authenticated using (true);
create policy "admin insert store" on store_data for insert to authenticated with check (true);
create policy "admin update store" on store_data for update to authenticated using (true) with check (true);

-- الطلبات: أي زائر يقدر يضيف طلب جديد فقط، والأدمن يشوف ويعدّل ويحذف
drop policy if exists "anyone place order" on orders;
drop policy if exists "admin read orders" on orders;
drop policy if exists "admin update orders" on orders;
drop policy if exists "admin delete orders" on orders;
create policy "anyone place order" on orders for insert to anon, authenticated
  with check (status = 'جديد' and cancel_by is null and cancelled_at is null);
create policy "admin read orders" on orders for select to authenticated using (true);
create policy "admin update orders" on orders for update to authenticated using (true) with check (true);
create policy "admin delete orders" on orders for delete to authenticated using (true);

-- العميل يتابع طلبه ويلغيه برقم الطلب + رقم موبايله فقط
create or replace function track_order(p_no text, p_phone text)
returns table(no text, status text, total numeric, created_at timestamptz, items jsonb)
language sql security definer set search_path = public as $$
  select o.no, o.status, o.total, o.created_at, o.items
  from orders o where o.no = p_no and o.phone = p_phone limit 1
$$;

create or replace function cancel_order(p_no text, p_phone text)
returns boolean language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update orders set status = 'ملغي', cancel_by = 'customer', cancelled_at = now()
  where orders.no = p_no and orders.phone = p_phone and orders.status = 'جديد';
  get diagnostics n = row_count;
  return n > 0;
end $$;

grant execute on function track_order(text, text), cancel_order(text, text) to anon, authenticated;
