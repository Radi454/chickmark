-- Bind these psql variables to the verified customer/hatchery pair before running.
begin;
create temporary table gh_scope on commit drop as
select customer_id,id as hatchery_id from public.hatcheries
where customer_id=:'customer_id' and id=:'hatchery_id' and name='الغريب';
do $$begin if (select count(*) from gh_scope)<>1 then raise exception 'Hatchery scope mismatch'; end if; end$$;
create temporary view gh_input as select e.*, s.* from chickmark_private.hatchery_import_evidence e cross join gh_scope s
where e.source_set='gharib-clean-20261119';

-- Use only typed ISO dates and nonnegative integral counts. Other source representations stay in evidence.
create or replace function pg_temp.gh_date(v text) returns date language sql immutable as $$
 select case when v ~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}( 00:00:00)?$' and pg_input_is_valid(left(v,10),'date') then left(v,10)::date end $$;
create or replace function pg_temp.gh_count(v text) returns integer language sql immutable as $$
 select case when v ~ '^[0-9]{1,9}$' then v::integer end $$;
insert into public.hatchery_egg_intakes(customer_id,hatchery_id,station_name,receipt_date,production_date,eggs_received,misshapen,cracked,discarded,eggs_racked,notes,source_key)
select customer_id,hatchery_id,fields->>'محطة',pg_temp.gh_date(fields->>'تاريخ الوارد'),pg_temp.gh_date(fields->>'تاريخ الانتاج'),
 pg_temp.gh_count(fields->>'الوارد'),pg_temp.gh_count(fields->>'مشوه'),pg_temp.gh_count(fields->>'كسر'),pg_temp.gh_count(fields->>'معدم'),pg_temp.gh_count(fields->>'المرصوص'),fields->>'ملحوظات','excel:intake:'||(fields->>'المرفق')||':'||(fields->>'صف المصدر')
from gh_input where sheet_name='البيض التفصيلي' and fields->>'محطة' is not null and pg_temp.gh_count(fields->>'الوارد')>0
 and pg_temp.gh_date(fields->>'تاريخ الوارد') is not null and pg_temp.gh_count(fields->>'المرصوص')<=pg_temp.gh_count(fields->>'الوارد')
 and (fields->>'تاريخ الانتاج' is null or pg_temp.gh_date(fields->>'تاريخ الانتاج')<=pg_temp.gh_date(fields->>'تاريخ الوارد'))
on conflict(hatchery_id,source_key) do nothing;

insert into public.hatchery_batches(customer_id,hatchery_id,station_name,batch_number,set_date,actual_hatch_date,eggs_set,healthy_chicks,second_grade,dead_chicks,notes,source_key)
select customer_id,hatchery_id,fields->>'محطة',fields->>'الدفعة',
case when fields->>'الدفعة'='196' then date '2026-10-29' end,date '2026-11-19',
case when fields->>'الدفعة'='196' then 19200 end,(fields->>'سليم')::int,(fields->>'فرزة')::int,(fields->>'نافق')::int,fields->>'ملحوظات','wa:3819:hatch:'||(fields->>'الدفعة')
from gh_input where sheet_name='دفعات 19 نوفمبر'
on conflict(hatchery_id,source_key) do nothing;
insert into public.hatchery_batches(customer_id,hatchery_id,station_name,set_date,expected_hatch_date,eggs_set,source_key)
select customer_id,hatchery_id,fields->>'المحطة',date '2026-11-19',date '2026-12-10',(fields->>'بيض مودع')::int,'wa:3819:set:'||(fields->>'المحطة')
from gh_input where sheet_name='إيداعات 19 نوفمبر' on conflict(hatchery_id,source_key) do nothing;

insert into public.hatchery_batch_details(customer_id,hatchery_id,batch_id,detail_type,house_number,sample_label,eggs_examined,healthy_chicks,second_grade,dead_chicks,clears,early_deaths,mid_deaths,late_deaths,live_pips,dead_pips,contaminated,source_key)
select g.customer_id,g.hatchery_id,b.id,case when fields ? 'عنبر' then 'house' else 'sample' end,
fields->>'عنبر',fields->>'العينة',coalesce(fields->>'بيض',fields->>'حجم العينة')::int,(fields->>'سليم')::int,(fields->>'فرزة')::int,(fields->>'نافق')::int,
(fields->>'لايح')::int,(fields->>'مبكر')::int,(fields->>'وسط')::int,(fields->>'متأخر')::int,(fields->>'ناقر حي')::int,(fields->>'ناقر ميت')::int,(fields->>'ملوث')::int,
'wa:'||(fields->>'المصدر')||':'||coalesce(fields->>'عنبر',fields->>'العينة')
from gh_input g join public.hatchery_batches b on b.hatchery_id=g.hatchery_id and b.source_key='wa:3819:hatch:196'
where sheet_name='عنابر ميت خضير 19 نوفمبر' or (sheet_name='عينات 19 نوفمبر' and fields->>'المحطة'='ميت خضير')
on conflict(hatchery_id,source_key) do nothing;
-- The report explicitly states the placement counts for these two batches.
update public.hatchery_batches b set eggs_set=9600 from gh_input g
where g.sheet_name='دفعات 19 نوفمبر' and g.fields->>'ملحوظات'='9600 بيضة'
 and b.hatchery_id=g.hatchery_id and b.source_key='wa:3819:hatch:'||(g.fields->>'الدفعة') and b.eggs_set is null;

-- These are machine lots, with one source row per lot. The station-level
-- placement sheet can overlap these lots and is retained as evidence.
create temporary table gh_lots on commit drop as
with typed as (
 select g.*, pg_temp.gh_date(fields->>'تاريخ الإنتاج (بيان ضروري)') produced,
 pg_temp.gh_date(fields->>'تاريخ الإيداع') placed, pg_temp.gh_date(fields->>'تاريخ الفقس') hatched,
 pg_temp.gh_count(fields->>'عدد البيض المودع ( دفعات )') eggs,
 pg_temp.gh_count(fields->>'كتاكيت سليمه') healthy,pg_temp.gh_count(fields->>'الفرزة') seconds,
 pg_temp.gh_count(fields->>'المعدم') rejected,pg_temp.gh_count(fields->>'إجمالي الانتاج') total,
 'excel:placement:'||(fields->>'المرفق')||':'||(fields->>'صف المصدر') lot_key
 from gh_input g where sheet_name='الكتاكيت التفصيلي'
)
select * from typed where eggs>0 and placed<=date '2026-11-05' and hatched-placed between 19 and 23
 and (not (fields ? 'تاريخ الإنتاج (بيان ضروري)') or produced<=placed)
 and ((hatched<=date '2026-11-05' and healthy is not null and healthy+coalesce(seconds,0)+coalesce(rejected,0)<=eggs
 and (total is null or total=healthy+coalesce(seconds,0)+coalesce(rejected,0)))
 or (hatched>date '2026-11-05' and hatched<>date '2026-11-19' and healthy is null and seconds is null and rejected is null and total is null));

insert into public.hatchery_batches(customer_id,hatchery_id,station_name,breed,production_date,set_date,expected_hatch_date,actual_hatch_date,eggs_set,healthy_chicks,second_grade,condemned,notes,source_key)
select customer_id,hatchery_id,fields->>'المحطة',fields->>'السلالة',produced,placed,
 case when healthy is null then hatched end,case when healthy is not null then hatched end,
 eggs,healthy,seconds,rejected,fields->>'ملاحظات',lot_key from gh_lots
on conflict(hatchery_id,source_key) do nothing;

create or replace function pg_temp.gh_weight(v text) returns numeric language sql immutable as $$
 select case when v ~ '^[0-9]{1,3}([.][0-9]+)?$' then nullif(v::numeric,0) end $$;
insert into public.hatchery_batch_details(customer_id,hatchery_id,batch_id,detail_type,setter_number,hatcher_number,eggs_examined,clears,early_deaths,mid_deaths,late_deaths,live_pips,dead_pips,contaminated,egg_weight_g,transfer_weight_g,chick_weight_g,source_key)
select l.customer_id,l.hatchery_id,b.id,'machine',fields->>'رقم الحضانة',fields->>'رقم المفرخ',case when healthy is not null then eggs end,
 pg_temp.gh_count(fields->>'بيض لايح'),pg_temp.gh_count(fields->>'مبكر'),pg_temp.gh_count(fields->>'وسط'),
 pg_temp.gh_count(fields->>'متاخر'),pg_temp.gh_count(fields->>'ناقر حي'),pg_temp.gh_count(fields->>'ناقر ميت'),
 pg_temp.gh_count(fields->>'ملوث'),pg_temp.gh_weight(fields->>'وزن البيضة عند الايداع'),
 pg_temp.gh_weight(fields->>'الوزن عند النقل'),pg_temp.gh_weight(fields->>'وزن الكتكوت'),lot_key
from gh_lots l join public.hatchery_batches b on b.hatchery_id=l.hatchery_id and b.source_key=l.lot_key
on conflict(hatchery_id,source_key) do nothing;
drop view gh_input;
commit;
