-- Run with psql using the database owner after applying the migrations.
-- The entire test rolls back, including users, documents and payments.
begin;

insert into auth.users (id,email,raw_user_meta_data) values
  ('00000000-0000-4000-9000-000000000001','medidose-patient@example.invalid','{"full_name":"Test Patient"}'),
  ('00000000-0000-4000-9000-000000000002','medidose-pharmacist@example.invalid','{"role":"pharmacist"}'),
  ('00000000-0000-4000-9000-000000000003','medidose-other@example.invalid','{}'),
  ('00000000-0000-4000-9000-000000000004','medidose-caregiver@example.invalid','{"role":"caregiver"}');

do $$
begin
  if not exists (select 1 from public.profiles where id='00000000-0000-4000-9000-000000000002'
                 and role='patient' and pending_pharmacist_approval) then
    raise exception 'Unverified pharmacist was not put into the approval queue';
  end if;
end;
$$;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000002","email":"medidose-pharmacist@example.invalid"}',true);
do $$
begin
  begin
    update public.profiles set role='pharmacist' where id=(select auth.uid());
    raise exception 'The signup role was able to escalate';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

-- Simulate trusted pharmacist approval by the database owner.
update public.profiles set role='pharmacist' where id='00000000-0000-4000-9000-000000000002';

insert into storage.objects(bucket_id,name,owner_id) values
 ('documents','00000000-0000-4000-9000-000000000001/prescriptions/test.pdf','00000000-0000-4000-9000-000000000001');

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000001","email":"medidose-patient@example.invalid"}',true);
insert into public.prescriptions(id,patient_id,pharmacist_id,submitted_by,submitted_by_role,file_path,consent_given,consent_at)
values ('10000000-0000-4000-9000-000000000001','00000000-0000-4000-9000-000000000001',
        '00000000-0000-4000-9000-000000000002','00000000-0000-4000-9000-000000000001','patient',
        '00000000-0000-4000-9000-000000000001/prescriptions/test.pdf',true,now());

insert into public.caregiver_links(id,patient_id,caregiver_email)
values ('20000000-0000-4000-9000-000000000001','00000000-0000-4000-9000-000000000001',
        'medidose-caregiver@example.invalid');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000004","email":"medidose-caregiver@example.invalid"}',true);
do $$
begin
  begin
    update public.caregiver_links set caregiver_id=(select auth.uid()),status='approved',can_pay=true
      where id='20000000-0000-4000-9000-000000000001';
    raise exception 'Caregiver changed permissions while accepting the invitation';
  exception when insufficient_privilege then null;
  end;
end;
$$;
update public.caregiver_links set caregiver_id=(select auth.uid()),status='approved'
  where id='20000000-0000-4000-9000-000000000001';

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000003","email":"medidose-other@example.invalid"}',true);
do $$
begin
  if exists (select 1 from public.prescriptions where id='10000000-0000-4000-9000-000000000001') or
     exists (select 1 from storage.objects where name='00000000-0000-4000-9000-000000000001/prescriptions/test.pdf') then
    raise exception 'An unrelated user can see a prescription';
  end if;
end;
$$;

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000002","email":"medidose-pharmacist@example.invalid"}',true);
do $$
begin
  if not exists (select 1 from storage.objects where name='00000000-0000-4000-9000-000000000001/prescriptions/test.pdf') then
    raise exception 'Assigned verified pharmacist could not read the prescription';
  end if;
end;
$$;
update public.prescriptions set status='verified',verified_at=now(),verified_by=(select auth.uid())
  where id='10000000-0000-4000-9000-000000000001';

insert into public.medicines (id, prescription_id, patient_id, pharmacist_id, name, strength)
values ('30000000-0000-4000-9000-000000000001','10000000-0000-4000-9000-000000000001',
        '00000000-0000-4000-9000-000000000001','00000000-0000-4000-9000-000000000002','Fictional sample','Test');
insert into public.plans (id, prescription_id, patient_id, pharmacist_id, created_by, version)
values ('40000000-0000-4000-9000-000000000001','10000000-0000-4000-9000-000000000001',
        '00000000-0000-4000-9000-000000000001','00000000-0000-4000-9000-000000000002',(select auth.uid()),1);
insert into public.schedule_entries (id, plan_id, patient_id, pharmacist_id, medicine_id, time, days_of_week)
values ('50000000-0000-4000-9000-000000000001','40000000-0000-4000-9000-000000000001',
        '00000000-0000-4000-9000-000000000001','00000000-0000-4000-9000-000000000002',
        '30000000-0000-4000-9000-000000000001','08:30','{Mon,Wed,Fri}');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000001","email":"medidose-patient@example.invalid"}',true);
do $$
begin
  if exists (select 1 from public.plans where id='40000000-0000-4000-9000-000000000001') then
    raise exception 'Patient can read the draft schedule';
  end if;
end;
$$;

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000002","email":"medidose-pharmacist@example.invalid"}',true);
update public.plans set status='active',published_at=now() where id='40000000-0000-4000-9000-000000000001';
insert into public.orders (id, patient_id, pharmacist_id, prescription_id, plan_id, created_by, total, status)
values ('60000000-0000-4000-9000-000000000001','00000000-0000-4000-9000-000000000001',
        '00000000-0000-4000-9000-000000000002','10000000-0000-4000-9000-000000000001',
        '40000000-0000-4000-9000-000000000001',(select auth.uid()),100,'awaiting_payment');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000004","email":"medidose-caregiver@example.invalid"}',true);
do $$
begin
  begin
    perform public.medidose_test_checkout('60000000-0000-4000-9000-000000000001','upi');
    raise exception 'Caregiver without payment permission could pay';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-9000-000000000001","email":"medidose-patient@example.invalid"}',true);
do $$
declare
  receipt jsonb;
begin
  if not exists (select 1 from public.schedule_entries where id='50000000-0000-4000-9000-000000000001'
                 and minute_of_day=510) then
    raise exception 'Patient cannot read the published schedule';
  end if;
  receipt := public.medidose_test_checkout('60000000-0000-4000-9000-000000000001','upi');
  if receipt->>'gatewayRef' not like 'pay_test_%' or
     receipt is distinct from public.medidose_test_checkout('60000000-0000-4000-9000-000000000001','upi') then
    raise exception 'Test checkout did not return a stable receipt';
  end if;
end;
$$;
reset role;

select 'Medidose authorization checks passed' as result;
rollback;
