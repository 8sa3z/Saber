-- تصحيح مبلغ الدفعة وتصفير البيانات (آخر ملف لأنه يمسح البيانات)
\set ON_ERROR_STOP 1
reset role;
create or replace function pg_temp.as_user(p_email text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', (select id::text from auth.users where email = p_email), false);
  execute 'set role authenticated';
end $$;
create or replace function pg_temp.expect_error(p_sql text, p_label text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then raise notice 'PASS (rejected): % -> %', p_label, sqlerrm; return; end;
  raise exception 'FAIL: % should have been rejected', p_label;
end $$;
create or replace function pg_temp.expect(p_cond boolean, p_label text) returns void language plpgsql as $$
begin if p_cond then raise notice 'PASS: %', p_label; else raise exception 'FAIL: %', p_label; end if; end $$;

create temp table t_pay as select id, amount, patient_id from payments where status = 'active' order by created_at desc limit 1;
grant select on t_pay to authenticated;

select pg_temp.as_user('sec@test');
select pg_temp.expect_error($$select update_payment_amount((select id from t_pay), 1000, 'غلط')$$, 'secretary cannot edit payment amount');
reset role;

select pg_temp.as_user('doctor@test');
select pg_temp.expect_error($$select update_payment_amount((select id from t_pay), 1000, '')$$, 'reason required');
select pg_temp.expect_error($$select update_payment_amount((select id from t_pay), 0, 'غلط')$$, 'amount must be positive');
select pg_temp.expect_error($$select update_payment_amount((select id from t_pay), 999999999, 'غلط')$$, 'cannot exceed treatment cost');
select update_payment_amount((select id from t_pay), (select amount from t_pay) - 100, 'انكتب 600 والمدفوع 500');
select pg_temp.expect((select amount from payments where id = (select id from t_pay)) = (select amount from t_pay) - 100, 'doctor corrected the amount');
select pg_temp.expect((select notes from payments where id = (select id from t_pay)) like '%تصحيح المبلغ%', 'correction noted on the payment');
select pg_temp.expect(exists (select 1 from audit_log where action = 'payment_amount_corrected'), 'correction in audit log');

-- التصفير
select pg_temp.expect_error($$select reset_clinic_data('نعم')$$, 'reset needs typed confirmation');
select reset_clinic_data('تصفير');
select pg_temp.expect((select count(*) from patients) = 0 and (select count(*) from payments) = 0 and (select count(*) from expenses) = 0, 'clinic data cleared');
select pg_temp.expect((select count(*) from profiles) >= 3 and (select count(*) from accounts) > 0 and (select count(*) from treatment_stages) > 0, 'staff, accounts and stages kept');
select pg_temp.expect((select count(*) from backups where kind = 'pre_restore') >= 1, 'safety backup before reset');
reset role;
select pg_temp.as_user('sec@test');
select pg_temp.expect_error($$select reset_clinic_data('تصفير')$$, 'secretary cannot reset');
reset role;
\echo PAYMENT_EDIT_RESET_DONE
