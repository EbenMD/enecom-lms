-- ENECOM LMS | Phase 1 + Phase 2 foundation
-- Run once in Supabase Dashboard > SQL Editor on a new project.
create extension if not exists pgcrypto;

do $$ begin create type public.app_role as enum ('student','teacher','administrator','super_admin'); exception when duplicate_object then null; end $$;
do $$ begin create type public.enrolment_status as enum ('trial','pending_payment','active','completed','cancelled','expired'); exception when duplicate_object then null; end $$;

create sequence if not exists public.student_reg_seq start 1;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  email text,
  phone text,
  whatsapp text,
  date_of_birth date,
  gender text,
  town text,
  region text,
  country text not null default 'Ghana',
  guardian_name text,
  guardian_phone text,
  profile_photo_path text,
  registration_number text unique,
  role public.app_role not null default 'student',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles add column if not exists whatsapp text;
alter table public.profiles add column if not exists date_of_birth date;
alter table public.profiles add column if not exists gender text;
alter table public.profiles add column if not exists country text not null default 'Ghana';
alter table public.profiles add column if not exists guardian_name text;
alter table public.profiles add column if not exists guardian_phone text;
alter table public.profiles add column if not exists profile_photo_path text;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
declare next_number bigint;
begin
  next_number := nextval('public.student_reg_seq');
  insert into public.profiles (id,full_name,email,phone,whatsapp,date_of_birth,gender,town,region,country,guardian_name,guardian_phone,registration_number,role)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'full_name',''), 'Enecom Student'),
    new.email,
    new.raw_user_meta_data->>'phone',
    new.raw_user_meta_data->>'whatsapp',
    nullif(new.raw_user_meta_data->>'date_of_birth','')::date,
    nullif(new.raw_user_meta_data->>'gender',''),
    new.raw_user_meta_data->>'town',
    new.raw_user_meta_data->>'region',
    coalesce(nullif(new.raw_user_meta_data->>'country',''),'Ghana'),
    new.raw_user_meta_data->>'guardian_name',
    new.raw_user_meta_data->>'guardian_phone',
    'ENE-LMS-' || to_char(now(),'YYYY') || '-' || lpad(next_number::text,6,'0'),
    'student'
  );
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  code text unique,
  title text not null,
  category text,
  description text,
  objectives text,
  prerequisites text,
  duration_weeks integer not null default 13 check (duration_weeks between 1 and 104),
  fee numeric(10,2) not null default 0 check (fee >= 0),
  delivery_mode text not null default 'self-paced' check (delivery_mode in ('self-paced','scheduled','blended')),
  cover_image_path text,
  is_published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.enrolments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete restrict,
  status public.enrolment_status not null default 'trial',
  trial_started_at timestamptz,
  trial_ends_at timestamptz,
  enrolled_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(student_id,course_id)
);

create or replace function public.set_trial_window()
returns trigger language plpgsql set search_path=public as $$
begin
  if new.status='trial' then
    new.trial_started_at:=coalesce(new.trial_started_at,now());
    new.trial_ends_at:=coalesce(new.trial_ends_at,new.trial_started_at+interval '14 days');
  end if;
  return new;
end; $$;
drop trigger if exists enrolment_trial_window on public.enrolments;
create trigger enrolment_trial_window before insert or update on public.enrolments for each row execute function public.set_trial_window();

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create or replace function public.has_role(allowed public.app_role[])
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.role=any(allowed)); $$;

alter table public.profiles enable row level security;
alter table public.courses enable row level security;
alter table public.enrolments enable row level security;
alter table public.audit_logs enable row level security;

-- Profile access: learners see their own record; authorised staff can view profiles.
drop policy if exists "Profiles visible to owner or staff" on public.profiles;
create policy "Profiles visible to owner or staff" on public.profiles for select to authenticated
using (id=auth.uid() or public.has_role(array['teacher','administrator','super_admin']::public.app_role[]));
drop policy if exists "Students update own permitted profile fields" on public.profiles;
create policy "Students update own permitted profile fields" on public.profiles for update to authenticated
using (id=auth.uid()) with check (id=auth.uid());
revoke update on public.profiles from anon,authenticated;
grant update(full_name,phone,whatsapp,date_of_birth,gender,town,region,country,guardian_name,guardian_phone,profile_photo_path) on public.profiles to authenticated;

-- Published course catalogue is public. Course administration is limited to administrators.
drop policy if exists "Published courses are public" on public.courses;
create policy "Published courses are public" on public.courses for select
using (is_published=true or public.has_role(array['teacher','administrator','super_admin']::public.app_role[]));
drop policy if exists "Administrators manage courses" on public.courses;
create policy "Administrators manage courses" on public.courses for all to authenticated
using (public.has_role(array['administrator','super_admin']::public.app_role[]))
with check (public.has_role(array['administrator','super_admin']::public.app_role[]));

-- Learners can start their own 14-day trial only. Staff can view/manage enrolments.
drop policy if exists "Students read own enrolments" on public.enrolments;
create policy "Students read own enrolments" on public.enrolments for select to authenticated
using (student_id=auth.uid() or public.has_role(array['teacher','administrator','super_admin']::public.app_role[]));
drop policy if exists "Students can start own trial" on public.enrolments;
create policy "Students can start own trial" on public.enrolments for insert to authenticated
with check (student_id=auth.uid() and status='trial');
drop policy if exists "Administrators manage enrolments" on public.enrolments;
create policy "Administrators manage enrolments" on public.enrolments for all to authenticated
using (public.has_role(array['administrator','super_admin']::public.app_role[]))
with check (public.has_role(array['administrator','super_admin']::public.app_role[]));

-- Audit records are visible only to administrators; writes are reserved for trusted server-side services.
drop policy if exists "Administrators read audit logs" on public.audit_logs;
create policy "Administrators read audit logs" on public.audit_logs for select to authenticated
using (public.has_role(array['administrator','super_admin']::public.app_role[]));

insert into public.courses(code,title,category,description,duration_weeks,fee,delivery_mode,is_published)
values
('ENE-OFF-101','Microsoft Office Applications','Productivity','Develop practical skills in Microsoft Word, Excel and PowerPoint.',13,400,'self-paced',true),
('ENE-NET-101','Computer Networking','Networking','Learn network fundamentals, devices, configuration and troubleshooting.',13,400,'blended',true),
('ENE-WEB-101','Web Development','Development','Build responsive websites with HTML, CSS and JavaScript.',13,500,'self-paced',true),
('ENE-PYT-101','Python Programming','Programming','Learn programming fundamentals and practical Python development.',13,500,'self-paced',true),
('ENE-AI-101','Artificial Intelligence','Technology','Explore AI concepts, tools and practical applications.',13,600,'self-paced',true),
('ENE-FND-101','Computer Fundamentals and Digital Literacy','Fundamentals','Build confidence with computers, files, internet and digital tools.',13,350,'self-paced',true)
on conflict(code) do update set title=excluded.title,category=excluded.category,description=excluded.description,duration_weeks=excluded.duration_weeks,fee=excluded.fee,delivery_mode=excluded.delivery_mode,is_published=true;

-- After registering your own trusted account, promote it once in SQL Editor:
-- update public.profiles set role='super_admin' where email='YOUR-ADMIN-EMAIL';
