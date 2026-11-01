-- The watermark is gone, so leak tracing has nothing to compare against.
drop function if exists public.burn_tuning(jsonb);
drop function if exists public.trace_tuning(jsonb);
