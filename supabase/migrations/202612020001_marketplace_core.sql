-- Vashistreet marketplace foundation. Apply with `supabase db push` after linking a project.
create extension if not exists pgcrypto;

create type public.app_role as enum ('customer', 'vendor', 'admin');
create type public.vendor_status as enum ('pending', 'approved', 'rejected', 'suspended');
create type public.product_status as enum ('draft', 'pending', 'approved', 'rejected', 'archived');
create type public.order_status as enum ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'returned', 'refunded');
create type public.payment_status as enum ('pending', 'authorized', 'paid', 'failed', 'refunded');

create function public.set_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role public.app_role not null default 'customer',
  full_name text not null default '',
  phone text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.vendor_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  business_name text not null,
  store_name text not null,
  description text not null default '',
  category text not null,
  business_address text not null,
  city text not null,
  state text not null,
  postal_code text not null,
  country text not null default 'India',
  gst_number text,
  pan_number text,
  status public.vendor_status not null default 'pending',
  decision_reason text,
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.vendor_documents (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.vendor_applications(id) on delete cascade,
  document_type text not null,
  storage_path text not null,
  created_at timestamptz not null default now()
);

create table public.stores (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null unique references public.profiles(id) on delete cascade,
  name text not null,
  description text not null default '',
  logo_path text,
  banner_path text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.categories(id) on delete set null,
  name text not null,
  slug text not null unique,
  description text not null default '',
  image_path text,
  visible boolean not null default true,
  display_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.brands (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  description text not null default '',
  logo_path text,
  featured boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.profiles(id),
  category_id uuid references public.categories(id) on delete set null,
  brand_id uuid references public.brands(id) on delete set null,
  title text not null,
  slug text not null unique,
  description text not null default '',
  sku text,
  price numeric(12,2) not null check (price >= 0),
  sale_price numeric(12,2) check (sale_price is null or (sale_price >= 0 and sale_price <= price)),
  status public.product_status not null default 'pending',
  featured boolean not null default false,
  attributes jsonb not null default '{}'::jsonb,
  rating numeric(3,2) not null default 0 check (rating between 0 and 5),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(vendor_id, sku)
);
create index products_public_listing on public.products(status, category_id, created_at desc);
create index products_vendor on public.products(vendor_id, status);

create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  storage_path text not null,
  alt_text text not null default '',
  display_order integer not null default 0
);

create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  sku text,
  size text,
  colour text,
  price_delta numeric(12,2) not null default 0,
  stock integer not null default 0 check (stock >= 0),
  unique(product_id, sku)
);

create table public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  recipient text not null,
  phone text not null,
  line1 text not null,
  line2 text,
  city text not null,
  state text not null,
  postal_code text not null,
  country text not null default 'India',
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.carts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  updated_at timestamptz not null default now()
);
create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  cart_id uuid not null references public.carts(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  variant_id uuid references public.product_variants(id) on delete set null,
  quantity integer not null check (quantity > 0),
  unique(cart_id, product_id, variant_id)
);
create table public.wishlists (
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(user_id, product_id)
);

create table public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  discount_type text not null check (discount_type in ('percentage','fixed')),
  discount_value numeric(12,2) not null check (discount_value > 0),
  minimum_order numeric(12,2) not null default 0,
  maximum_discount numeric(12,2),
  usage_limit integer,
  used_count integer not null default 0,
  starts_at timestamptz,
  expires_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number bigint generated always as identity unique,
  customer_id uuid not null references public.profiles(id),
  address_snapshot jsonb not null,
  status public.order_status not null default 'pending',
  payment_method text not null check (payment_method in ('razorpay','cod')),
  payment_status public.payment_status not null default 'pending',
  subtotal numeric(12,2) not null check (subtotal >= 0),
  discount numeric(12,2) not null default 0 check (discount >= 0),
  shipping numeric(12,2) not null default 0 check (shipping >= 0),
  tax numeric(12,2) not null default 0 check (tax >= 0),
  total numeric(12,2) not null check (total >= 0),
  coupon_id uuid references public.coupons(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index orders_customer_recent on public.orders(customer_id, created_at desc);

create table public.suborders (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  vendor_id uuid not null references public.profiles(id),
  status public.order_status not null default 'pending',
  subtotal numeric(12,2) not null check (subtotal >= 0),
  commission numeric(12,2) not null default 0 check (commission >= 0),
  vendor_earnings numeric(12,2) not null check (vendor_earnings >= 0),
  tracking_carrier text,
  tracking_number text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(order_id, vendor_id)
);
create index suborders_vendor_recent on public.suborders(vendor_id, created_at desc);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  suborder_id uuid not null references public.suborders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  variant_id uuid references public.product_variants(id) on delete set null,
  product_snapshot jsonb not null,
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  created_at timestamptz not null default now()
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  provider text not null check (provider in ('razorpay','cod')),
  provider_order_id text,
  provider_payment_id text,
  provider_signature text,
  amount numeric(12,2) not null check (amount >= 0),
  status public.payment_status not null default 'pending',
  verified_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.commission_rules (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories(id) on delete cascade,
  vendor_id uuid references public.profiles(id) on delete cascade,
  percentage numeric(5,2) not null check (percentage between 0 and 100),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table public.payouts (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.profiles(id),
  amount numeric(12,2) not null check (amount > 0),
  status text not null default 'requested' check (status in ('requested','approved','rejected','paid')),
  payment_reference text,
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  check (status <> 'paid' or (payment_reference is not null and reviewed_by is not null and reviewed_at is not null))
);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  order_item_id uuid references public.order_items(id) on delete set null,
  rating integer not null check (rating between 1 and 5),
  body text not null default '',
  created_at timestamptz not null default now(),
  unique(product_id, customer_id, order_item_id)
);
create table public.returns (
  id uuid primary key default gen_random_uuid(),
  order_item_id uuid not null references public.order_items(id),
  customer_id uuid not null references public.profiles(id),
  reason text not null,
  status text not null default 'requested',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.refunds (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id),
  return_id uuid references public.returns(id),
  amount numeric(12,2) not null check (amount >= 0),
  provider_reference text,
  status text not null default 'pending',
  created_at timestamptz not null default now()
);
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete cascade,
  event_type text not null,
  message text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create table public.banners (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  image_path text not null,
  target_url text,
  starts_at timestamptz,
  ends_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  subject text not null,
  body text not null,
  status text not null default 'open',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.website_settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles(id),
  action text not null,
  entity_type text not null,
  entity_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create trigger profiles_updated_at before update on public.profiles for each row execute function public.set_updated_at();
create trigger applications_updated_at before update on public.vendor_applications for each row execute function public.set_updated_at();
create trigger stores_updated_at before update on public.stores for each row execute function public.set_updated_at();
create trigger categories_updated_at before update on public.categories for each row execute function public.set_updated_at();
create trigger brands_updated_at before update on public.brands for each row execute function public.set_updated_at();
create trigger products_updated_at before update on public.products for each row execute function public.set_updated_at();
create trigger orders_updated_at before update on public.orders for each row execute function public.set_updated_at();
create trigger suborders_updated_at before update on public.suborders for each row execute function public.set_updated_at();
create trigger returns_updated_at before update on public.returns for each row execute function public.set_updated_at();
create trigger tickets_updated_at before update on public.support_tickets for each row execute function public.set_updated_at();

create function public.is_admin() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin' and active)
$$;
create function public.is_approved_vendor() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.vendor_applications where user_id = auth.uid() and status = 'approved')
$$;
create function public.create_profile_for_auth_user() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id, full_name) values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.create_profile_for_auth_user();

-- Users may change profile details, but never assign themselves a privileged role.
create function public.protect_profile_role() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.role is distinct from old.role and not public.is_admin() then
    raise exception 'Only an administrator can change account roles';
  end if;
  return new;
end $$;
create trigger protect_profile_role before update on public.profiles for each row execute function public.protect_profile_role();

alter table public.profiles enable row level security;
alter table public.vendor_applications enable row level security;
alter table public.vendor_documents enable row level security;
alter table public.stores enable row level security;
alter table public.categories enable row level security;
alter table public.brands enable row level security;
alter table public.products enable row level security;
alter table public.product_images enable row level security;
alter table public.product_variants enable row level security;
alter table public.addresses enable row level security;
alter table public.carts enable row level security;
alter table public.cart_items enable row level security;
alter table public.wishlists enable row level security;
alter table public.coupons enable row level security;
alter table public.orders enable row level security;
alter table public.suborders enable row level security;
alter table public.order_items enable row level security;
alter table public.payments enable row level security;
alter table public.commission_rules enable row level security;
alter table public.payouts enable row level security;
alter table public.reviews enable row level security;
alter table public.returns enable row level security;
alter table public.refunds enable row level security;
alter table public.notifications enable row level security;
alter table public.banners enable row level security;
alter table public.support_tickets enable row level security;
alter table public.website_settings enable row level security;
alter table public.audit_logs enable row level security;

create policy "profiles read self or admin" on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
create policy "profiles update self or admin" on public.profiles for update to authenticated using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());
create policy "applications create own pending" on public.vendor_applications for insert to authenticated with check (
  user_id = auth.uid() and status = 'pending' and reviewed_by is null and reviewed_at is null
);
create policy "applications read own or admin" on public.vendor_applications for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "applications update admin only" on public.vendor_applications for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "documents read owner or admin" on public.vendor_documents for select to authenticated using (public.is_admin() or exists(select 1 from public.vendor_applications a where a.id = application_id and a.user_id = auth.uid()));
create policy "documents add to own application" on public.vendor_documents for insert to authenticated with check (exists(select 1 from public.vendor_applications a where a.id = application_id and a.user_id = auth.uid() and a.status = 'pending'));
create policy "stores public read" on public.stores for select to anon, authenticated using (active or vendor_id = auth.uid() or public.is_admin());
create policy "stores owner or admin update" on public.stores for all to authenticated using (vendor_id = auth.uid() or public.is_admin()) with check ((vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin());
create policy "categories public read" on public.categories for select to anon, authenticated using (visible or public.is_admin());
create policy "categories admin write" on public.categories for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "brands public read" on public.brands for select to anon, authenticated using (true);
create policy "brands admin write" on public.brands for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "products public approved read" on public.products for select to anon, authenticated using (status = 'approved' or vendor_id = auth.uid() or public.is_admin());
create policy "approved vendors manage own products" on public.products for all to authenticated using ((vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin()) with check ((vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin());
create policy "product images public through product" on public.product_images for select to anon, authenticated using (exists(select 1 from public.products p where p.id = product_id and (p.status = 'approved' or p.vendor_id = auth.uid() or public.is_admin())));
create policy "product images vendor manage" on public.product_images for all to authenticated using (exists(select 1 from public.products p where p.id = product_id and p.vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin()) with check (exists(select 1 from public.products p where p.id = product_id and p.vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin());
create policy "variants public through product" on public.product_variants for select to anon, authenticated using (exists(select 1 from public.products p where p.id = product_id and (p.status = 'approved' or p.vendor_id = auth.uid() or public.is_admin())));
create policy "variants vendor manage" on public.product_variants for all to authenticated using (exists(select 1 from public.products p where p.id = product_id and p.vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin()) with check (exists(select 1 from public.products p where p.id = product_id and p.vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin());
create policy "addresses owner or admin" on public.addresses for all to authenticated using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
create policy "carts owner or admin" on public.carts for all to authenticated using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
create policy "cart items owner or admin" on public.cart_items for all to authenticated using (exists(select 1 from public.carts c where c.id = cart_id and (c.user_id = auth.uid() or public.is_admin()))) with check (exists(select 1 from public.carts c where c.id = cart_id and (c.user_id = auth.uid() or public.is_admin())));
create policy "wishlist owner or admin" on public.wishlists for all to authenticated using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
create policy "active coupons public read" on public.coupons for select to anon, authenticated using (active or public.is_admin());
create policy "coupons admin write" on public.coupons for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "orders customer or admin" on public.orders for select to authenticated using (customer_id = auth.uid() or public.is_admin());
-- There is deliberately no client INSERT policy for orders. A trusted Edge Function
-- must validate inventory, prices, coupons, totals, and payment before inserting.
create policy "suborders vendor or customer or admin read" on public.suborders for select to authenticated using (vendor_id = auth.uid() or public.is_admin() or exists(select 1 from public.orders o where o.id = order_id and o.customer_id = auth.uid()));
create policy "suborders vendor update own" on public.suborders for update to authenticated using ((vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin()) with check ((vendor_id = auth.uid() and public.is_approved_vendor()) or public.is_admin());
-- Vendors may advance fulfilment and add tracking, but cannot rewrite money or ownership.
revoke update on public.suborders from authenticated;
grant update(status, tracking_carrier, tracking_number) on public.suborders to authenticated;
create policy "order items participant read" on public.order_items for select to authenticated using (exists(select 1 from public.suborders s join public.orders o on o.id=s.order_id where s.id=suborder_id and (s.vendor_id=auth.uid() or o.customer_id=auth.uid() or public.is_admin())));
create policy "payments customer or admin read" on public.payments for select to authenticated using (public.is_admin() or exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid()));
create policy "commission rules admin manage" on public.commission_rules for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "vendor payouts read own" on public.payouts for select to authenticated using (vendor_id = auth.uid() or public.is_admin());
create policy "vendor payout requests" on public.payouts for insert to authenticated with check (vendor_id = auth.uid() and public.is_approved_vendor() and status = 'requested');
create policy "admin payout management" on public.payouts for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "reviews public read" on public.reviews for select to anon, authenticated using (true);
create policy "customers create own reviews" on public.reviews for insert to authenticated with check (customer_id = auth.uid());
create policy "review owner or admin delete" on public.reviews for delete to authenticated using (customer_id = auth.uid() or public.is_admin());
create policy "returns participant read" on public.returns for select to authenticated using (customer_id = auth.uid() or public.is_admin() or exists(select 1 from public.order_items i join public.suborders s on s.id=i.suborder_id where i.id=order_item_id and s.vendor_id=auth.uid()));
create policy "customer creates own return" on public.returns for insert to authenticated with check (customer_id = auth.uid());
create policy "admin manages returns" on public.returns for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "refunds customer or admin read" on public.refunds for select to authenticated using (public.is_admin() or exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid()));
create policy "notifications owner or admin" on public.notifications for all to authenticated using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
create policy "active banners public read" on public.banners for select to anon, authenticated using (active or public.is_admin());
create policy "banners admin write" on public.banners for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "support tickets owner or admin" on public.support_tickets for all to authenticated using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
create policy "settings public read" on public.website_settings for select to anon, authenticated using (true);
create policy "settings admin write" on public.website_settings for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "audit logs admin read" on public.audit_logs for select to authenticated using (public.is_admin());

-- Private buckets: access is scoped to the owning user's first path segment.
insert into storage.buckets(id, name, public) values
  ('vendor-documents','vendor-documents',false),
  ('product-media','product-media',true),
  ('store-media','store-media',true)
on conflict (id) do nothing;
create policy "vendor uploads own documents" on storage.objects for insert to authenticated with check (bucket_id = 'vendor-documents' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "vendor reads own documents or admin" on storage.objects for select to authenticated using (bucket_id = 'vendor-documents' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "approved vendor manages product media" on storage.objects for all to authenticated using (bucket_id in ('product-media','store-media') and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin())) with check (bucket_id in ('product-media','store-media') and (((storage.foldername(name))[1] = auth.uid()::text and public.is_approved_vendor()) or public.is_admin()));
