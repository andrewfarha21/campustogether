-- Review and run in Supabase SQL Editor before deploying beta.
-- Separate table avoids assumptions about existing reports schema.
begin;
create table if not exists public.beta_message_reports (
 id bigint generated always as identity primary key,
 message_id text not null,
 reporter_id uuid not null references auth.users(id) on delete cascade,
 reason text not null check (reason in ('harassment','privacy','spam','threat','other')),
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 unique(message_id,reporter_id)
);
alter table public.beta_message_reports enable row level security;
revoke all on public.beta_message_reports from public, anon, authenticated;
create or replace function public.submit_message_report(target_message text, report_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if report_reason is null or report_reason not in ('harassment','privacy','spam','threat','other') then raise exception 'Invalid reason'; end if;
 if not exists(select 1 from public.messages where id::text = target_message) then raise exception 'Message unavailable'; end if;
 insert into public.beta_message_reports(message_id,reporter_id,reason)
 values(target_message,auth.uid(),report_reason)
 on conflict(message_id,reporter_id) do nothing;
end;
$$;
revoke all on function public.submit_message_report(text,text) from public, anon;
grant execute on function public.submit_message_report(text,text) to authenticated;
commit;
-- Initial moderation queue: authorized project owner only, in SQL Editor.
-- select r.*, m.content from public.beta_message_reports r
-- left join public.messages m on m.id::text = r.message_id
-- where r.reviewed_at is null order by r.created_at;
