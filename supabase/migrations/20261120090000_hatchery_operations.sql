-- Operational records have their own lifecycle; legacy approved daily reports remain valid.
create unique index hatcheries_customer_pair on public.hatcheries(customer_id,id);
create domain public.hatchery_count as integer check (value >= 0);

create table public.hatchery_egg_intakes (
 id uuid primary key default gen_random_uuid(), customer_id text not null, hatchery_id text not null,
 station_name text not null, receipt_date date, production_date date,
 eggs_received public.hatchery_count, misshapen public.hatchery_count, cracked public.hatchery_count,
 discarded public.hatchery_count, eggs_racked public.hatchery_count, notes text,
 source_key text not null, unique(hatchery_id,source_key),
 foreign key(customer_id,hatchery_id) references public.hatcheries(customer_id,id)
);
create table public.hatchery_batches (
 id uuid primary key default gen_random_uuid(), customer_id text not null, hatchery_id text not null,
 station_name text not null, batch_number text, breed text, production_date date,
 set_date date, expected_hatch_date date, actual_hatch_date date,
 eggs_set public.hatchery_count, healthy_chicks public.hatchery_count,
 second_grade public.hatchery_count, dead_chicks public.hatchery_count, condemned public.hatchery_count,
 notes text, source_key text not null, unique(hatchery_id,source_key), unique(customer_id,hatchery_id,id),
 foreign key(customer_id,hatchery_id) references public.hatcheries(customer_id,id),
 check(actual_hatch_date >= set_date), check(healthy_chicks <= eggs_set)
);
create table public.hatchery_batch_details (
 id uuid primary key default gen_random_uuid(), customer_id text not null, hatchery_id text not null,
 batch_id uuid not null, detail_type text not null check(detail_type in ('house','machine','sample')),
 house_number text, setter_number text, hatcher_number text, sample_label text,
 eggs_examined public.hatchery_count, healthy_chicks public.hatchery_count, second_grade public.hatchery_count,
 dead_chicks public.hatchery_count, condemned public.hatchery_count, clears public.hatchery_count,
 early_deaths public.hatchery_count, mid_deaths public.hatchery_count, late_deaths public.hatchery_count,
 live_pips public.hatchery_count, dead_pips public.hatchery_count, contaminated public.hatchery_count,
 egg_weight_g numeric check(egg_weight_g>0), transfer_weight_g numeric check(transfer_weight_g>0),
 chick_weight_g numeric check(chick_weight_g>0), notes text, source_key text not null,
 unique(hatchery_id,source_key), foreign key(customer_id,hatchery_id,batch_id)
 references public.hatchery_batches(customer_id,hatchery_id,id)
);
-- Source evidence stays inaccessible to app accounts until its scope and mapping are verified.
create table chickmark_private.hatchery_import_evidence (
 source_set text not null, sheet_name text not null, source_row integer not null,
 fields jsonb not null, primary key(source_set,sheet_name,source_row)
);
revoke all on chickmark_private.hatchery_import_evidence from public,anon,authenticated;
do $$
declare t text;
begin
 foreach t in array array['hatchery_egg_intakes','hatchery_batches','hatchery_batch_details'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public, anon, authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('grant select,insert,update,delete on public.%I to service_role',t);
 execute format('create policy scoped_read on public.%I for select to authenticated using (chickmark_private.app_can_read_customer(customer_id))',t);
 end loop;
end $$;
create index hatchery_ops_batch_search on public.hatchery_batches(customer_id,hatchery_id,station_name,actual_hatch_date);
create index hatchery_ops_detail_parent on public.hatchery_batch_details(batch_id);
create view public.hatchery_ops_station_day with (security_invoker=true) as
 select customer_id,hatchery_id,station_name,actual_hatch_date,count(*) batch_count,
 sum(healthy_chicks) healthy_chicks,
 round(100.0*sum(healthy_chicks) filter(where eggs_set>0)/nullif(sum(eggs_set) filter(where healthy_chicks is not null and eggs_set>0),0),2) healthy_pct,
 count(*) filter(where eggs_set>0 and healthy_chicks is not null) ratio_batch_count
 from public.hatchery_batches where actual_hatch_date is not null group by 1,2,3,4;
revoke all on public.hatchery_ops_station_day from public,anon,authenticated;
grant select on public.hatchery_ops_station_day to authenticated,service_role;
