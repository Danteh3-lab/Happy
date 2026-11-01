-- Fix: the watermark jittered values that are not tolerance-safe.
-- AnchorMarkerDetector matches the anchor colours exactly (==), so any nudge to
-- anchor.gr..yb made every licensed client report "marker missing". The flash
-- colour is matched within FlashLiveTolerance (2), so a ±2 nudge also lost live
-- flash hits. Those seven fields now pass through unchanged; the watermark keeps
-- the tolerance-safe fields only (radius, maxpx, parry timings/thresholds,
-- flash cluster tolerance), which is still enough to trace a leaked set.

create or replace function public.license_tuning(p_license_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_secret bytea;
  v_epoch  int;
  v_base   jsonb;
  v_anchor jsonb;
  v_parry  jsonb;
  v_flash  jsonb;
begin
  select blob into v_base from public.app_tuning where id = 1;
  if v_base is null then return null; end if;
  if p_license_id is null then return v_base; end if;
  select secret, epoch into v_secret, v_epoch from public.app_tuning_secret where id = 1;

  v_anchor := v_base->'anchor';
  v_anchor := jsonb_set(v_anchor, '{radius}', to_jsonb(greatest((v_anchor->>'radius')::int        + _tuning_jitter(p_license_id,v_epoch,v_secret,'anchor.radius',3), 1)));
  v_anchor := jsonb_set(v_anchor, '{maxpx}',  to_jsonb(greatest((v_anchor->>'maxpx')::int         + _tuning_jitter(p_license_id,v_epoch,v_secret,'anchor.maxpx',16),1)));

  v_parry := v_base->'parry';
  v_parry := jsonb_set(v_parry, '{start}',   to_jsonb(greatest((v_parry->>'start')::int   + _tuning_jitter(p_license_id,v_epoch,v_secret,'parry.start',3),   0)));
  v_parry := jsonb_set(v_parry, '{end}',     to_jsonb(greatest((v_parry->>'end')::int     + _tuning_jitter(p_license_id,v_epoch,v_secret,'parry.end',3),     1)));
  v_parry := jsonb_set(v_parry, '{minbase}', to_jsonb(greatest((v_parry->>'minbase')::int + _tuning_jitter(p_license_id,v_epoch,v_secret,'parry.minbase',5), 1)));
  v_parry := jsonb_set(v_parry, '{delta}',   to_jsonb(greatest((v_parry->>'delta')::int   + _tuning_jitter(p_license_id,v_epoch,v_secret,'parry.delta',3),   1)));

  v_flash := v_base->'flash';
  v_flash := jsonb_set(v_flash, '{tol}', to_jsonb(greatest((v_flash->>'tol')::int + _tuning_jitter(p_license_id,v_epoch,v_secret,'flash.tol',1), 1)));

  return jsonb_set(jsonb_set(jsonb_set(v_base, '{anchor}', v_anchor), '{parry}', v_parry), '{flash}', v_flash);
end;
$$;

revoke all on function public.license_tuning(uuid) from anon, authenticated;

-- Trace only the fields that still carry the watermark.
create or replace function public.trace_tuning(p_blob jsonb)
returns table(license_id uuid, key_hint text, matched int, total int)
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_paths text[] := array[
    'anchor.radius','anchor.maxpx',
    'parry.start','parry.end','parry.minbase','parry.delta',
    'flash.tol'];
begin
  return query
  with expected as (
    select l.id, l.key_hint, public.license_tuning(l.id) as blob
    from public.licenses l
  )
  select e.id, e.key_hint,
         (select count(*)::int from unnest(v_paths) p
            where (e.blob #>> string_to_array(p,'.')) is not distinct from (p_blob #>> string_to_array(p,'.'))) as matched,
         array_length(v_paths,1) as total
  from expected e
  order by matched desc, e.id;
end;
$$;

revoke all on function public.trace_tuning(jsonb) from anon, authenticated;
