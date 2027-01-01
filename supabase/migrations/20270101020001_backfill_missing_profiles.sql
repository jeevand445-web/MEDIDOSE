-- Restore profiles for active Auth accounts that predate profile creation.
-- Preserve existing profiles and keep pharmacist requests subject to approval.
insert into public.profiles (id, name, email, role, pharmacy_name, pending_pharmacist_approval)
select u.id,
       left(coalesce(nullif(u.raw_user_meta_data ->> 'full_name', ''),
                     nullif(u.raw_user_meta_data ->> 'name', ''),
                     nullif(split_part(u.email, '@', 1), ''), 'Medidose user'), 160),
       u.email,
       case when u.raw_user_meta_data ->> 'role' = 'caregiver' then 'caregiver' else 'patient' end,
       left(nullif(u.raw_user_meta_data ->> 'pharmacy_name', ''), 160),
       coalesce(u.raw_user_meta_data ->> 'role' = 'pharmacist', false)
from auth.users u
where u.deleted_at is null
  and not exists (select 1 from public.profiles p where p.id = u.id)
on conflict (id) do nothing;
