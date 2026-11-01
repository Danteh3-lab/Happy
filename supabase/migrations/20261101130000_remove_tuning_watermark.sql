-- Remove the per-license tuning watermark: every active grant now receives the
-- exact base blob (the values the exe shipped with before the tuning gate).
-- The monthly epoch rotation is unscheduled since there is nothing to rotate.
-- trace_tuning()/burn_tuning() remain but can no longer tell licenses apart.
-- License-sharing alerts (flag_license_abuse) are unaffected.

create or replace function public.license_tuning(p_license_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select blob from public.app_tuning where id = 1;
$$;

revoke all on function public.license_tuning(uuid) from anon, authenticated;

select cron.unschedule('rotate-tuning-epoch');
