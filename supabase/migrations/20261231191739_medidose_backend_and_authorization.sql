-- Initial tables from the published app's Supabase schema.
create table if not exists public.profiles (
  id uuid not null,
  name text not null,
  email text,
  role text not null,
  pharmacy_name text,
  phone text,
  created_at timestamp with time zone default now(),
  constraint profiles_role_check CHECK ((role = ANY (ARRAY['patient'::text, 'caregiver'::text, 'pharmacist'::text]))),
  constraint profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE,
  constraint profiles_pkey PRIMARY KEY (id)
);

create table if not exists public.caregiver_links (
  id uuid default gen_random_uuid() not null,
  patient_id uuid not null,
  caregiver_id uuid,
  caregiver_email text,
  status text default 'pending'::text not null,
  can_view_records boolean default false,
  can_upload_prescriptions boolean default false,
  can_pay boolean default false,
  created_at timestamp with time zone default now(),
  constraint caregiver_links_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'revoked'::text]))),
  constraint caregiver_links_caregiver_id_fkey FOREIGN KEY (caregiver_id) REFERENCES public.profiles(id),
  constraint caregiver_links_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint caregiver_links_pkey PRIMARY KEY (id)
);

create table if not exists public.prescriptions (
  id uuid default gen_random_uuid() not null,
  patient_id uuid not null,
  pharmacist_id uuid not null,
  submitted_by uuid not null,
  submitted_by_role text not null,
  file_path text not null,
  file_hash text,
  doctor_name text,
  doctor_reg_no text,
  prescription_date date,
  status text default 'submitted'::text not null,
  rejection_reason text,
  notes text,
  consent_given boolean default false not null,
  consent_at timestamp with time zone,
  verified_by uuid,
  verified_at timestamp with time zone,
  created_at timestamp with time zone default now(),
  constraint prescriptions_status_check CHECK ((status = ANY (ARRAY['submitted'::text, 'under_review'::text, 'needs_clarification'::text, 'rejected'::text, 'resubmission_requested'::text, 'verified'::text]))),
  constraint prescriptions_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint prescriptions_pharmacist_id_fkey FOREIGN KEY (pharmacist_id) REFERENCES public.profiles(id),
  constraint prescriptions_submitted_by_fkey FOREIGN KEY (submitted_by) REFERENCES public.profiles(id),
  constraint prescriptions_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES public.profiles(id),
  constraint prescriptions_pkey PRIMARY KEY (id)
);

create table if not exists public.medicines (
  id uuid default gen_random_uuid() not null,
  prescription_id uuid,
  patient_id uuid not null,
  name text not null,
  strength text,
  instructions text,
  repackable boolean default true,
  identity_letter text,
  identity_shape text,
  identity_color text,
  identity_pattern text,
  created_at timestamp with time zone default now(),
  constraint medicines_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint medicines_prescription_id_fkey FOREIGN KEY (prescription_id) REFERENCES public.prescriptions(id),
  constraint medicines_pkey PRIMARY KEY (id)
);

create table if not exists public.plans (
  id uuid default gen_random_uuid() not null,
  patient_id uuid not null,
  version integer not null,
  status text default 'draft'::text not null,
  created_by uuid,
  created_at timestamp with time zone default now(),
  published_at timestamp with time zone,
  constraint plans_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'active'::text, 'obsolete'::text]))),
  constraint plans_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id),
  constraint plans_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint plans_pkey PRIMARY KEY (id),
  constraint plans_patient_id_version_key UNIQUE (patient_id, version)
);

create table if not exists public.schedule_entries (
  id uuid default gen_random_uuid() not null,
  plan_id uuid not null,
  patient_id uuid not null,
  medicine_id uuid not null,
  time_of_day time without time zone not null,
  days_of_week int4[] default '{0,1,2,3,4,5,6}'::integer[] not null,
  constraint schedule_entries_medicine_id_fkey FOREIGN KEY (medicine_id) REFERENCES public.medicines(id),
  constraint schedule_entries_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint schedule_entries_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id),
  constraint schedule_entries_pkey PRIMARY KEY (id)
);

create table if not exists public.dose_logs (
  id uuid default gen_random_uuid() not null,
  patient_id uuid not null,
  plan_id uuid,
  schedule_entry_id uuid,
  dose_date date not null,
  status text default 'unconfirmed'::text not null,
  reported_at timestamp with time zone,
  constraint dose_logs_status_check CHECK ((status = ANY (ARRAY['taken'::text, 'unconfirmed'::text, 'missed'::text, 'skipped'::text]))),
  constraint dose_logs_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint dose_logs_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id),
  constraint dose_logs_schedule_entry_id_fkey FOREIGN KEY (schedule_entry_id) REFERENCES public.schedule_entries(id),
  constraint dose_logs_pkey PRIMARY KEY (id),
  constraint dose_logs_schedule_entry_id_dose_date_key UNIQUE (schedule_entry_id, dose_date)
);

create table if not exists public.records (
  id uuid default gen_random_uuid() not null,
  patient_id uuid not null,
  category text not null,
  title text not null,
  document_date date,
  notes text,
  file_path text not null,
  uploaded_by uuid,
  created_at timestamp with time zone default now(),
  constraint records_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint records_uploaded_by_fkey FOREIGN KEY (uploaded_by) REFERENCES public.profiles(id),
  constraint records_pkey PRIMARY KEY (id)
);

create table if not exists public.orders (
  id uuid default gen_random_uuid() not null,
  patient_id uuid not null,
  pharmacist_id uuid not null,
  prescription_id uuid,
  plan_id uuid,
  batch_days integer,
  items jsonb default '[]'::jsonb,
  subtotal numeric default 0,
  delivery_fee numeric default 0,
  total numeric default 0,
  expected_delivery date,
  status text default 'quote_pending'::text not null,
  cancel_reason text,
  created_at timestamp with time zone default now(),
  constraint orders_status_check CHECK ((status = ANY (ARRAY['quote_pending'::text, 'awaiting_payment'::text, 'paid'::text, 'preparing'::text, 'final_check'::text, 'dispatched'::text, 'out_for_delivery'::text, 'delivered'::text, 'cancelled'::text]))),
  constraint orders_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint orders_pharmacist_id_fkey FOREIGN KEY (pharmacist_id) REFERENCES public.profiles(id),
  constraint orders_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id),
  constraint orders_prescription_id_fkey FOREIGN KEY (prescription_id) REFERENCES public.prescriptions(id),
  constraint orders_pkey PRIMARY KEY (id)
);

create table if not exists public.payments (
  id uuid default gen_random_uuid() not null,
  order_id uuid not null,
  patient_id uuid not null,
  paid_by uuid,
  paid_by_role text,
  amount numeric not null,
  method text,
  gateway_ref text,
  status text default 'pending'::text not null,
  created_at timestamp with time zone default now(),
  constraint payments_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'success'::text, 'failed'::text, 'refunded'::text]))),
  constraint payments_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id),
  constraint payments_paid_by_fkey FOREIGN KEY (paid_by) REFERENCES public.profiles(id),
  constraint payments_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint payments_pkey PRIMARY KEY (id)
);

create table if not exists public.delivery_events (
  id uuid default gen_random_uuid() not null,
  order_id uuid not null,
  patient_id uuid not null,
  status text not null,
  note text,
  partner_name text,
  partner_phone text,
  updated_by uuid,
  created_at timestamp with time zone default now(),
  constraint delivery_events_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id),
  constraint delivery_events_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.profiles(id),
  constraint delivery_events_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.profiles(id),
  constraint delivery_events_pkey PRIMARY KEY (id)
);

create table if not exists public.notifications (
  id uuid default gen_random_uuid() not null,
  user_id uuid not null,
  type text,
  message text not null,
  read boolean default false,
  created_at timestamp with time zone default now(),
  constraint notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id),
  constraint notifications_pkey PRIMARY KEY (id)
);

create table if not exists public.audit_log (
  id uuid default gen_random_uuid() not null,
  user_id uuid,
  action text not null,
  target_id text,
  created_at timestamp with time zone default now(),
  constraint audit_log_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id),
  constraint audit_log_pkey PRIMARY KEY (id)
);

create schema if not exists medidose_private;
revoke all on schema medidose_private from public;
grant usage on schema medidose_private to authenticated;

-- Bring the first database schema up to the published client's data contract.
alter table public.profiles
  add column pending_pharmacist_approval boolean not null default false,
  add column privacy_notice_accepted_at timestamptz;

alter table public.medicines
  add column pharmacist_id uuid references public.profiles(id),
  add column is_prn boolean not null default false,
  add column prn_max_per_day integer not null default 0 check (prn_max_per_day >= 0);
update public.medicines m set pharmacist_id = p.pharmacist_id
from public.prescriptions p where p.id = m.prescription_id;

alter table public.plans
  add column prescription_id uuid references public.prescriptions(id),
  add column pharmacist_id uuid references public.profiles(id),
  add column changes_summary text,
  add column affected_modules text[] not null default '{}';
update public.plans set pharmacist_id = created_by;

alter table public.schedule_entries rename column time_of_day to time;
create function medidose_private.schedule_day_names(integer[]) returns text[]
language sql immutable set search_path = '' as $$
  select array(select (array['Sun','Mon','Tue','Wed','Thu','Fri','Sat'])[day + 1]
    from unnest($1) as d(day) where day between 0 and 6);
$$;
alter table public.schedule_entries alter column days_of_week drop default;
alter table public.schedule_entries alter column days_of_week type text[]
  using medidose_private.schedule_day_names(days_of_week);
alter table public.schedule_entries
  alter column days_of_week set default '{Mon,Tue,Wed,Thu,Fri,Sat,Sun}',
  add constraint schedule_entries_weekdays_check
    check (cardinality(days_of_week) between 1 and 7 and
           days_of_week <@ array['Mon','Tue','Wed','Thu','Fri','Sat','Sun']),
  add column pharmacist_id uuid references public.profiles(id),
  add column minute_of_day integer generated always as
    ((extract(hour from time) * 60 + extract(minute from time))::integer) stored,
  add column dose_label text,
  add column created_at timestamptz not null default now();
update public.schedule_entries s set pharmacist_id = p.pharmacist_id from public.plans p where p.id = s.plan_id;
drop function medidose_private.schedule_day_names(integer[]);

alter table public.dose_logs rename column dose_date to date;
alter table public.dose_logs drop constraint dose_logs_schedule_entry_id_fkey;
alter table public.dose_logs
  alter column schedule_entry_id type text,
  add column plan_version integer,
  add column medicine_id uuid references public.medicines(id),
  add column reported_by text;
update public.dose_logs d set plan_version = p.version,
  medicine_id = (select s.medicine_id from public.schedule_entries s where s.id::text = d.schedule_entry_id)
from public.plans p where p.id = d.plan_id;

alter table public.records
  add column file_name text,
  add column file_type text,
  add column uploaded_by_name text,
  add column uploaded_by_role text;
alter table public.orders
  alter column expected_delivery type text,
  add column plan_version integer,
  add column notes text,
  add column created_by uuid references public.profiles(id),
  add column updated_at timestamptz not null default now(),
  add column final_check_checklist jsonb,
  add column handover_instructions_given boolean not null default false;
update public.orders o set plan_version = p.version, created_by = o.pharmacist_id from public.plans p where p.id = o.plan_id;

alter table public.payments add column pharmacist_id uuid references public.profiles(id);
update public.payments p set pharmacist_id = o.pharmacist_id from public.orders o where o.id = p.order_id;

alter table public.delivery_events
  add column pharmacist_id uuid references public.profiles(id),
  add column handover_instructions_given boolean not null default false,
  add column timestamp timestamptz;
update public.delivery_events d set pharmacist_id = o.pharmacist_id, timestamp = d.created_at
from public.orders o where o.id = d.order_id;
alter table public.notifications add column link_path text;
alter table public.audit_log
  add column user_role text,
  add column details text,
  add column timestamp timestamptz;
update public.audit_log set timestamp = created_at;

create index if not exists caregiver_links_patient_idx on public.caregiver_links(patient_id);
create index if not exists caregiver_links_carer_idx on public.caregiver_links(caregiver_id, patient_id);
create index if not exists caregiver_links_invite_idx on public.caregiver_links(lower(caregiver_email))
  where status = 'pending';
create index if not exists prescriptions_patient_idx on public.prescriptions(patient_id, created_at desc);
create index if not exists prescriptions_pharmacist_idx on public.prescriptions(pharmacist_id, created_at desc);
create index if not exists prescriptions_file_idx on public.prescriptions(file_path);
create index if not exists medicines_patient_idx on public.medicines(patient_id);
create index if not exists medicines_pharmacist_idx on public.medicines(pharmacist_id);
create index if not exists plans_pharmacist_idx on public.plans(pharmacist_id);
create index if not exists schedule_entries_patient_idx on public.schedule_entries(patient_id);
create index if not exists schedule_entries_pharmacist_idx on public.schedule_entries(pharmacist_id);
create index if not exists schedule_entries_plan_idx on public.schedule_entries(plan_id);
create index if not exists dose_logs_patient_idx on public.dose_logs(patient_id, date);
create index if not exists records_patient_idx on public.records(patient_id);
create index if not exists orders_patient_idx on public.orders(patient_id, created_at desc);
create index if not exists orders_pharmacist_idx on public.orders(pharmacist_id, created_at desc);
create index if not exists delivery_events_order_idx on public.delivery_events(order_id);
create index if not exists delivery_events_patient_idx on public.delivery_events(patient_id);
create index if not exists delivery_events_pharmacist_idx on public.delivery_events(pharmacist_id);
create index if not exists payments_order_idx on public.payments(order_id);
create index if not exists payments_patient_idx on public.payments(patient_id);
create index if not exists payments_pharmacist_idx on public.payments(pharmacist_id);
create index if not exists notifications_user_idx on public.notifications(user_id, created_at desc);
create index if not exists audit_log_user_idx on public.audit_log(user_id, timestamp desc);

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'profiles', 'caregiver_links', 'prescriptions', 'medicines', 'plans', 'schedule_entries',
    'dose_logs', 'records', 'orders', 'payments', 'delivery_events', 'notifications', 'audit_log'
  ] loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on public.%I from public, anon', table_name);
  end loop;
end;
$$;
-- These helpers run under the table owner so policies can check relationships
-- without recursively evaluating policies on profiles or caregiver_links.
create function medidose_private.role_of(account uuid) returns text
language sql stable security definer set search_path = '' as $$
  select role from public.profiles where id = account and (select auth.uid()) is not null;
$$;

create function medidose_private.caregiver_can(patient uuid, permission text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select auth.uid()) = patient, false) or exists (
    select 1 from public.caregiver_links where patient_id = patient
      and caregiver_id = (select auth.uid()) and status = 'approved'
      and case permission
        when 'schedule' then true
        when 'records' then can_view_records
        when 'upload' then can_upload_prescriptions
        when 'pay' then can_pay
        else false end
  );
$$;

create function medidose_private.assigned_pharmacist(patient uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select medidose_private.role_of((select auth.uid())) = 'pharmacist' and exists (
    select 1 from public.prescriptions where patient_id = patient and pharmacist_id = (select auth.uid())
  );
$$;

create function medidose_private.care_relationship(other_account uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.caregiver_links
    where (patient_id = (select auth.uid()) and caregiver_id = other_account and status = 'approved')
       or (patient_id = other_account and (
         caregiver_id = (select auth.uid()) and status = 'approved'
         or caregiver_id is null and status = 'pending'
           and lower(caregiver_email) = lower((select auth.jwt()) ->> 'email')
       ))
  );
$$;

create function medidose_private.assigned_prescription(rx uuid, patient uuid, verified boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select medidose_private.role_of((select auth.uid())) = 'pharmacist' and exists (
    select 1 from public.prescriptions where id = rx and patient_id = patient
      and pharmacist_id = (select auth.uid()) and (not verified or status = 'verified')
  );
$$;

create function medidose_private.assigned_plan(plan uuid, patient uuid, draft_only boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select medidose_private.role_of((select auth.uid())) = 'pharmacist' and exists (
    select 1 from public.plans where id = plan and patient_id = patient
      and pharmacist_id = (select auth.uid()) and (not draft_only or status = 'draft')
  );
$$;

create function medidose_private.visible_plan(plan uuid, patient uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select medidose_private.caregiver_can(patient, 'schedule') and exists (
    select 1 from public.plans where id = plan and patient_id = patient and status in ('active', 'obsolete')
  );
$$;

create function medidose_private.visible_medicine(medicine uuid, patient uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select medidose_private.caregiver_can(patient, 'schedule') and exists (
    select 1 from public.medicines m join public.plans p on p.patient_id = m.patient_id
    where m.id = medicine and m.patient_id = patient and p.status in ('active','obsolete')
      and (m.is_prn and m.prescription_id = p.prescription_id or exists (
        select 1 from public.schedule_entries s where s.plan_id = p.id and s.medicine_id = m.id
      ))
  );
$$;

create function medidose_private.valid_dose(patient uuid, plan uuid, medicine uuid, entry text, version integer)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select auth.uid()) = patient and exists (
    select 1 from public.plans p join public.medicines m on m.patient_id = p.patient_id
    where p.id = plan and p.patient_id = patient and p.status in ('active', 'obsolete')
      and p.version = $5 and m.id = medicine
      and (m.is_prn and m.prescription_id = p.prescription_id and entry = 'prn_' || m.id::text or exists (
        select 1 from public.schedule_entries s where s.id::text = entry and s.plan_id = p.id and s.medicine_id = m.id
      ))
  );
$$;

create function medidose_private.notification_recipient(recipient uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select (select auth.uid()) = recipient or medidose_private.care_relationship(recipient) or exists (
    select 1 from public.prescriptions p where
      (p.pharmacist_id = recipient and p.submitted_by = (select auth.uid())
       and medidose_private.role_of(recipient) = 'pharmacist')
      or (p.patient_id = recipient and p.pharmacist_id = (select auth.uid())
       and medidose_private.role_of((select auth.uid())) = 'pharmacist')
  );
$$;

create function medidose_private.can_read_rx_file(path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.prescriptions p where p.file_path = path and
    (medidose_private.caregiver_can(p.patient_id, 'schedule') or
     p.pharmacist_id = (select auth.uid()) and medidose_private.role_of((select auth.uid())) = 'pharmacist'));
$$;

create function medidose_private.valid_upload(path text, patient uuid, folder text) returns boolean
language sql stable security definer set search_path = '' as $$
  select split_part(path,'/',1) = patient::text and split_part(path,'/',2) = folder
    and exists (select 1 from storage.objects o where o.bucket_id = 'documents' and o.name = path
      and o.owner_id = (select auth.uid())::text);
$$;

create function medidose_private.create_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id, name, email, role, pharmacy_name, pending_pharmacist_approval)
  values (
    new.id,
    left(coalesce(nullif(new.raw_user_meta_data ->> 'full_name',''),
                  nullif(new.raw_user_meta_data ->> 'name',''),
                  nullif(split_part(new.email,'@',1),''), 'Medidose user'), 160),
    new.email,
    case when new.raw_user_meta_data ->> 'role' = 'caregiver' then 'caregiver' else 'patient' end,
    left(nullif(new.raw_user_meta_data ->> 'pharmacy_name',''), 160),
    coalesce(new.raw_user_meta_data ->> 'role' = 'pharmacist', false)
  ) on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function medidose_private.create_profile();

-- Backfill existing Auth accounts that predate the profiles trigger.
insert into public.profiles (id, name, email, role, pending_pharmacist_approval)
select id, left(coalesce(nullif(raw_user_meta_data->>'full_name',''), nullif(raw_user_meta_data->>'name',''),
       nullif(split_part(email,'@',1),''), 'Medidose user'), 160),
       email, case when raw_user_meta_data->>'role'='caregiver' then 'caregiver' else 'patient' end,
       coalesce(raw_user_meta_data->>'role'='pharmacist',false)
from auth.users on conflict (id) do nothing;

create function medidose_private.guard_profile_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user = 'authenticated' and new.role is distinct from old.role
    and not (old.role = 'patient' and new.role = 'caregiver') then
    raise exception 'This role change requires approval.' using errcode = '42501';
  end if;
  if new.role = 'pharmacist' then new.pending_pharmacist_approval := false; end if;
  return new;
end;
$$;
create trigger guard_profile_update before update on public.profiles
  for each row execute function medidose_private.guard_profile_update();

create function medidose_private.guard_caregiver_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user <> 'authenticated' then return new; end if;

  if (select auth.uid()) = old.patient_id then
    if new.caregiver_id is distinct from old.caregiver_id
       or new.status <> old.status and new.status <> 'revoked' then
      raise exception 'Only the invited caregiver can accept this invitation.' using errcode = '42501';
    end if;
  elsif old.status <> 'pending' or old.caregiver_id is not null
    or new.caregiver_id is distinct from (select auth.uid()) or new.status <> 'approved'
    or new.can_view_records is distinct from old.can_view_records
    or new.can_upload_prescriptions is distinct from old.can_upload_prescriptions
    or new.can_pay is distinct from old.can_pay then
    raise exception 'Caregivers may accept invitations with their existing permissions.' using errcode = '42501';
  end if;
  return new;
end;
$$;
create trigger guard_caregiver_update before update on public.caregiver_links
  for each row execute function medidose_private.guard_caregiver_update();

create function medidose_private.guard_order_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user <> 'authenticated' then return new; end if;

  if (select auth.uid()) = old.pharmacist_id then
    if new.status is distinct from old.status and not (
      old.status = 'quote_pending' and new.status in ('awaiting_payment', 'cancelled') or
      old.status = 'awaiting_payment' and new.status = 'cancelled' or
      old.status = 'paid' and new.status in ('preparing', 'cancelled') or
      old.status = 'preparing' and new.status in ('final_check', 'cancelled') or
      old.status = 'final_check' and new.status in ('dispatched', 'cancelled') or
      old.status = 'dispatched' and new.status in ('out_for_delivery', 'cancelled') or
      old.status = 'out_for_delivery' and new.status in ('delivered', 'cancelled')
    ) then
      raise exception 'Invalid order status transition.' using errcode = '42501';
    end if;
    if old.status <> 'dispatched' and new.status = 'dispatched'
      and not coalesce(new.final_check_checklist @>
        '{"packsMatchPlan":true,"labelsMatch":true,"chartMatches":true,"appScheduleMatches":true}'::jsonb, false) then
      raise exception 'Complete the final checklist before dispatch.' using errcode = '42501';
    end if;
    if old.status <> 'delivered' and new.status = 'delivered' and not new.handover_instructions_given then
      raise exception 'Confirm handover before recording delivery.' using errcode = '42501';
    end if;
  elsif new.status <> 'cancelled' or
    (to_jsonb(new) - array['status','cancel_reason','updated_at']) is distinct from
    (to_jsonb(old) - array['status','cancel_reason','updated_at']) then
    raise exception 'This account can only decline the quote.' using errcode = '42501';
  end if;
  return new;
end;
$$;
create trigger guard_order_update before update on public.orders
  for each row execute function medidose_private.guard_order_update();

-- Discard the existing policies before retiring their public RPC helpers.
drop policy if exists "audit insert" on public.audit_log;
drop policy if exists "audit read" on public.audit_log;
drop policy if exists "links patient insert" on public.caregiver_links;
drop policy if exists "links read" on public.caregiver_links;
drop policy if exists "links patient update" on public.caregiver_links;
drop policy if exists "links caregiver accept" on public.caregiver_links;
drop policy if exists "deliv insert" on public.delivery_events;
drop policy if exists "deliv read" on public.delivery_events;
drop policy if exists "dose insert" on public.dose_logs;
drop policy if exists "dose read" on public.dose_logs;
drop policy if exists "dose update" on public.dose_logs;
drop policy if exists "med write" on public.medicines;
drop policy if exists "med read" on public.medicines;
drop policy if exists "notif insert" on public.notifications;
drop policy if exists "notif read" on public.notifications;
drop policy if exists "notif update" on public.notifications;
drop policy if exists "order pharmacist insert" on public.orders;
drop policy if exists "order pharmacist update" on public.orders;
drop policy if exists "order read" on public.orders;
drop policy if exists "order decline" on public.orders;
drop policy if exists "pay read" on public.payments;
drop policy if exists "plan write" on public.plans;
drop policy if exists "plan read" on public.plans;
drop policy if exists "rx insert" on public.prescriptions;
drop policy if exists "rx read" on public.prescriptions;
drop policy if exists "rx pharmacist update" on public.prescriptions;
drop policy if exists "profiles read" on public.profiles;
drop policy if exists "profiles update own" on public.profiles;
drop policy if exists "rec insert" on public.records;
drop policy if exists "rec read" on public.records;
drop policy if exists "sched write" on public.schedule_entries;
drop policy if exists "sched read" on public.schedule_entries;
drop policy if exists "docs upload" on storage.objects;
drop policy if exists "docs read" on storage.objects;
drop function if exists public.can_view_patient(uuid);
drop function if exists public.caregiver_can(uuid,text);
drop function if exists public.pharmacist_of(uuid);
drop function if exists public.my_role();
drop function if exists public.handle_new_user();

revoke all on public.profiles, public.caregiver_links, public.prescriptions, public.medicines,
  public.plans, public.schedule_entries, public.dose_logs, public.records, public.orders,
  public.payments, public.delivery_events, public.notifications, public.audit_log from authenticated;

grant select on public.profiles, public.caregiver_links, public.prescriptions, public.medicines,
  public.plans, public.schedule_entries, public.dose_logs, public.records, public.orders,
  public.payments, public.delivery_events, public.notifications, public.audit_log to authenticated;
grant insert on public.caregiver_links, public.prescriptions, public.medicines, public.plans,
  public.schedule_entries, public.dose_logs, public.records, public.orders, public.delivery_events,
  public.notifications, public.audit_log to authenticated;
grant delete on public.schedule_entries, public.records to authenticated;
grant update (name, phone, pharmacy_name, role, pending_pharmacist_approval, privacy_notice_accepted_at)
  on public.profiles to authenticated;
grant update (caregiver_id, status, can_view_records, can_upload_prescriptions, can_pay)
  on public.caregiver_links to authenticated;
grant update (status, notes, rejection_reason, verified_by, verified_at)
  on public.prescriptions to authenticated;
grant update (status, published_at) on public.plans to authenticated;
grant update (status, reported_by, reported_at) on public.dose_logs to authenticated;
grant update (status, cancel_reason, final_check_checklist, handover_instructions_given, updated_at)
  on public.orders to authenticated;
grant update (read) on public.notifications to authenticated;

create policy profiles_read on public.profiles for select to authenticated using (
  id = (select auth.uid()) or role = 'pharmacist' or medidose_private.care_relationship(id)
  or medidose_private.assigned_pharmacist(id)
);
create policy profiles_update on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy caregiver_links_read on public.caregiver_links for select to authenticated using (
  patient_id = (select auth.uid()) or caregiver_id = (select auth.uid()) or
  (status = 'pending' and lower(caregiver_email) = lower((select auth.jwt()) ->> 'email'))
);
create policy caregiver_links_invite on public.caregiver_links for insert to authenticated with check (
  patient_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'patient'
  and caregiver_id is null and status = 'pending' and caregiver_email is not null
  and lower(caregiver_email) <> lower((select auth.jwt()) ->> 'email')
);
create policy caregiver_links_update on public.caregiver_links for update to authenticated using (
  patient_id = (select auth.uid()) or
  (status = 'pending' and caregiver_id is null and lower(caregiver_email) = lower((select auth.jwt()) ->> 'email')
    and (select medidose_private.role_of(auth.uid())) = 'caregiver')
) with check (
  patient_id = (select auth.uid()) or
  (status = 'approved' and caregiver_id = (select auth.uid()) and
    lower(caregiver_email) = lower((select auth.jwt()) ->> 'email'))
);

create policy prescriptions_read on public.prescriptions for select to authenticated using (
  medidose_private.caregiver_can(patient_id, 'schedule') or
  (pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist')
);
create policy prescriptions_submit on public.prescriptions for insert to authenticated with check (
  submitted_by = (select auth.uid()) and submitted_by_role = (select medidose_private.role_of(auth.uid()))
  and consent_given and consent_at is not null and status = 'submitted' and verified_by is null and verified_at is null
  and medidose_private.caregiver_can(patient_id, 'upload') and medidose_private.role_of(pharmacist_id) = 'pharmacist'
  and medidose_private.valid_upload(file_path, patient_id, 'prescriptions')
);
create policy prescriptions_review on public.prescriptions for update to authenticated using (
  pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist'
) with check (
  pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist'
  and case when status = 'verified' then verified_by = (select auth.uid()) and verified_at is not null
           else verified_by is null and verified_at is null end
);

create policy medicines_read on public.medicines for select to authenticated using (
  medidose_private.visible_medicine(id, patient_id) or medidose_private.assigned_prescription(prescription_id, patient_id, false)
);
create policy medicines_add on public.medicines for insert to authenticated with check (
  pharmacist_id = (select auth.uid()) and medidose_private.assigned_prescription(prescription_id, patient_id, true)
);

create policy plans_read on public.plans for select to authenticated using (
  (status in ('active','obsolete') and medidose_private.caregiver_can(patient_id, 'schedule')) or
  (pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist')
);
create policy plans_create on public.plans for insert to authenticated with check (
  pharmacist_id = (select auth.uid()) and created_by = (select auth.uid()) and status = 'draft'
  and published_at is null and medidose_private.assigned_prescription(prescription_id, patient_id, true)
);
create policy plans_manage on public.plans for update to authenticated using (
  pharmacist_id = (select auth.uid()) and medidose_private.assigned_prescription(prescription_id, patient_id, true)
) with check (
  pharmacist_id = (select auth.uid()) and medidose_private.assigned_prescription(prescription_id, patient_id, true)
  and (status <> 'active' or published_at is not null)
);

create policy slots_read on public.schedule_entries for select to authenticated using (
  medidose_private.visible_plan(plan_id, patient_id) or medidose_private.assigned_plan(plan_id, patient_id, false)
);
create policy slots_create on public.schedule_entries for insert to authenticated with check (
  pharmacist_id = (select auth.uid()) and medidose_private.assigned_plan(plan_id, patient_id, true)
  and exists (select 1 from public.medicines m
              where m.id = medicine_id and m.patient_id = schedule_entries.patient_id
                and m.pharmacist_id = (select auth.uid()) and not m.is_prn)
);
create policy slots_delete on public.schedule_entries for delete to authenticated using (
  medidose_private.assigned_plan(plan_id, patient_id, true)
);

create policy dose_read on public.dose_logs for select to authenticated using (
  medidose_private.caregiver_can(patient_id, 'schedule') or medidose_private.assigned_plan(plan_id, patient_id, false)
);
create policy dose_insert on public.dose_logs for insert to authenticated with check (
  reported_by = 'patient' and medidose_private.valid_dose(patient_id, plan_id, medicine_id, schedule_entry_id, plan_version)
);
create policy dose_update on public.dose_logs for update to authenticated using (
  patient_id = (select auth.uid())
) with check (
  reported_by = 'patient' and medidose_private.valid_dose(patient_id, plan_id, medicine_id, schedule_entry_id, plan_version)
);

create policy records_read on public.records for select to authenticated
  using (medidose_private.caregiver_can(patient_id, 'records'));
create policy records_insert on public.records for insert to authenticated with check (
  uploaded_by = (select auth.uid()) and uploaded_by_role = (select medidose_private.role_of(auth.uid()))
  and medidose_private.caregiver_can(patient_id, 'records')
  and medidose_private.valid_upload(file_path, patient_id, 'records')
);
create policy records_delete on public.records for delete to authenticated using (
  patient_id = (select auth.uid()) or
  (uploaded_by = (select auth.uid()) and medidose_private.caregiver_can(patient_id, 'records'))
);

create policy orders_read on public.orders for select to authenticated using (
  medidose_private.caregiver_can(patient_id, 'schedule') or
  (pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist')
);
create policy orders_quote on public.orders for insert to authenticated with check (
  pharmacist_id = (select auth.uid()) and created_by = (select auth.uid())
  and status = 'awaiting_payment' and total >= 0 and delivery_fee >= 0 and subtotal >= 0
  and medidose_private.assigned_plan(plan_id, patient_id, false)
  and medidose_private.assigned_prescription(prescription_id, patient_id, true)
);
create policy orders_pharmacist_update on public.orders for update to authenticated using (
  pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist'
) with check (
  pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist'
);
create policy orders_decline on public.orders for update to authenticated using (
  status = 'awaiting_payment' and medidose_private.caregiver_can(patient_id, 'pay')
) with check (status = 'cancelled' and medidose_private.caregiver_can(patient_id, 'pay'));

create policy payments_read on public.payments for select to authenticated using (
  medidose_private.caregiver_can(patient_id, 'pay') or
  (pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist')
);
create policy delivery_read on public.delivery_events for select to authenticated using (
  medidose_private.caregiver_can(patient_id, 'schedule') or
  (pharmacist_id = (select auth.uid()) and (select medidose_private.role_of(auth.uid())) = 'pharmacist')
);
create policy delivery_insert on public.delivery_events for insert to authenticated with check (
  updated_by = (select auth.uid()) and pharmacist_id = (select auth.uid())
  and (select medidose_private.role_of(auth.uid())) = 'pharmacist' and exists (
    select 1 from public.orders o where o.id = order_id and o.pharmacist_id = (select auth.uid())
      and o.patient_id = delivery_events.patient_id and o.status = delivery_events.status
  )
);

create policy notifications_read on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy notifications_update on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy notifications_send on public.notifications for insert to authenticated with check (
  medidose_private.notification_recipient(user_id) and not read and length(message) <= 1000
  and (coalesce(link_path,'') = '' or link_path ~ '^/(patient|caregiver|pharmacist|orders)(/|$)')
);
create policy audit_read on public.audit_log for select to authenticated using (user_id = (select auth.uid()));
create policy audit_insert on public.audit_log for insert to authenticated with check (
  user_id = (select auth.uid()) and user_role = (select medidose_private.role_of(auth.uid()))
);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents', 'documents', false, 10485760, array['application/pdf','image/jpeg','image/png'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy medidose_docs_upload on storage.objects for insert to authenticated with check (
  bucket_id = 'documents' and case
    when (storage.foldername(name))[1] !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      or cardinality(storage.foldername(name)) <> 2 then false
    when (storage.foldername(name))[2] = 'prescriptions' then
      medidose_private.caregiver_can(((storage.foldername(name))[1])::uuid, 'upload')
    when (storage.foldername(name))[2] = 'records' then
      medidose_private.caregiver_can(((storage.foldername(name))[1])::uuid, 'records')
    else false end
);
create policy medidose_docs_read on storage.objects for select to authenticated using (
  bucket_id = 'documents' and case
    when (storage.foldername(name))[1] !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then false
    when (storage.foldername(name))[2] = 'prescriptions' then medidose_private.can_read_rx_file(name)
    when (storage.foldername(name))[2] = 'records' then
      medidose_private.caregiver_can(((storage.foldername(name))[1])::uuid, 'records')
    else false end
);

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'profiles','prescriptions','medicines','plans','schedule_entries','dose_logs','records',
    'caregiver_links','orders','payments','delivery_events','notifications'
  ] loop
    if not exists (select from pg_publication_tables where pubname = 'supabase_realtime'
                   and schemaname = 'public' and tablename = table_name) then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end;
$$;

-- The existing checkout is a test workflow. Charge amounts come from the stored quote.
create function medidose_private.pay_test_order(order_key uuid, payment_method text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  payer uuid := (select auth.uid());
  payer_role text := medidose_private.role_of(payer);
  quote public.orders%rowtype;
  receipt public.payments%rowtype;
  paid_at timestamptz := now();
begin
  if payer is null or payer_role is null or payer_role not in ('patient', 'caregiver') then
    raise exception 'A patient or caregiver must sign in before paying.' using errcode = '42501';
  end if;
  if payment_method is null or payment_method not in ('upi','card','bank','netbanking') then
    raise exception 'Select a valid test payment method.' using errcode = '22023';
  end if;

  select * into quote from public.orders where id = order_key and
    medidose_private.caregiver_can(patient_id,'pay') for update;
  if not found then raise exception 'Order unavailable.' using errcode = '42501'; end if;

  select * into receipt from public.payments
    where order_id = order_key and status = 'success' order by created_at desc limit 1;
  if found then
    return jsonb_build_object('gatewayRef', receipt.gateway_ref, 'verifiedAt', receipt.created_at);
  end if;
  if quote.status <> 'awaiting_payment' or quote.total is null or quote.total <= 0 then
    raise exception 'This quote is not ready for a test payment.' using errcode = '22023';
  end if;

  insert into public.payments
    (order_id, patient_id, pharmacist_id, paid_by, paid_by_role, amount, method, gateway_ref, status, created_at)
    values (quote.id, quote.patient_id, quote.pharmacist_id, payer, payer_role, quote.total, payment_method,
            'pay_test_' || gen_random_uuid()::text, 'success', paid_at)
    returning * into receipt;
  update public.orders set status = 'paid', updated_at = paid_at where id = quote.id;
  insert into public.notifications(user_id, message, type, link_path)
    values (quote.pharmacist_id, 'Test payment received. The order is ready to prepare.',
            'payment_received', '/orders/' || quote.id::text);
  insert into public.audit_log(user_id, user_role, action, target_id, details, timestamp)
    values (payer, payer_role, 'payment_verified_test_mode', quote.id::text, receipt.gateway_ref, paid_at);
  return jsonb_build_object('gatewayRef', receipt.gateway_ref, 'verifiedAt', paid_at);
end;
$$;

create function public.medidose_test_checkout(order_key uuid, payment_method text) returns jsonb
language sql security invoker set search_path = '' as $$
  select medidose_private.pay_test_order(order_key, payment_method);
$$;

revoke execute on all functions in schema medidose_private from public, anon, authenticated;
grant execute on function
  medidose_private.role_of(uuid), medidose_private.caregiver_can(uuid, text),
  medidose_private.assigned_pharmacist(uuid), medidose_private.care_relationship(uuid),
  medidose_private.assigned_prescription(uuid, uuid, boolean),
  medidose_private.assigned_plan(uuid, uuid, boolean), medidose_private.visible_plan(uuid, uuid),
  medidose_private.visible_medicine(uuid, uuid), medidose_private.valid_dose(uuid, uuid, uuid, text, integer),
  medidose_private.notification_recipient(uuid), medidose_private.can_read_rx_file(text),
  medidose_private.valid_upload(text, uuid, text), medidose_private.pay_test_order(uuid, text)
to authenticated;
revoke execute on function public.medidose_test_checkout(uuid, text) from public, anon;
grant execute on function public.medidose_test_checkout(uuid, text) to authenticated;
