-- ============================================================
-- نادي العلوم الاكتوارية — إعدادات Supabase المتبقية
-- للبيئات الجديدة المعزولة فقط. راجع صلاحيات الهوست قبل تفعيل الكتابة.
begin;
-- ============================================================

-- 1) جدول المقالات (نفس نمط صلاحيات جدول events)
create table if not exists public.articles (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  content text not null,
  image_url text,
  published_at timestamptz not null default now()
);

alter table public.articles enable row level security;

drop policy if exists "articles_public_read" on public.articles;
create policy "articles_public_read"
  on public.articles for select
  to anon, authenticated
  using (true);

-- لا تمنح الكتابة لكل الحسابات. سياسات الهوست في ملف القفل المنفصل.

-- 2) حاوية الصور (Storage bucket) — عامة للقراءة
insert into storage.buckets (id, name, public)
values ('event-images', 'event-images', true)
on conflict (id) do nothing;

-- القراءة للصور العامة فقط.
drop policy if exists "images_public_read" on storage.objects;
create policy "images_public_read"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'event-images');

-- لا تُعد تشغيل هذا الملف لتغيير سياسات إنتاج قائمة.
-- Review supabase_security_lockdown.sql separately before enabling host writes.
commit;
