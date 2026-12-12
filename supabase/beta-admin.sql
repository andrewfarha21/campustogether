begin;
create table if not exists public.beta_moderators (
 user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.beta_moderators enable row level security;
revoke all on public.beta_moderators from public, anon, authenticated;
create or replace function public.beta_is_moderator()
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.beta_moderators where user_id = auth.uid());
$$;
create or replace function public.beta_report_queue()
returns table(report_id text, message_id text, reason text, content text, created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
 if not public.beta_is_moderator() then raise exception 'Access denied'; end if;
 return query select r.id::text,r.message_id,r.reason,m.content,r.created_at
 from public.beta_message_reports r left join public.messages m on m.id::text=r.message_id
 where r.reviewed_at is null order by r.created_at limit 100;
end;
$$;
create or replace function public.beta_resolve_report(target_report text, remove_message boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare mid text;
begin
 if not public.beta_is_moderator() then raise exception 'Access denied'; end if;
 select r.message_id into mid from public.beta_message_reports r where r.id::text=target_report and r.reviewed_at is null for update;
 if not found then raise exception 'Report unavailable'; end if;
 if remove_message is true then
 delete from public.messages where id::text=mid;
 update public.beta_message_reports set reviewed_at=now() where message_id=mid and reviewed_at is null;
 else
 update public.beta_message_reports set reviewed_at=now() where id::text=target_report;
 end if;
end;
$$;
revoke all on function public.beta_is_moderator(), public.beta_report_queue(), public.beta_resolve_report(text,boolean) from public, anon;
grant execute on function public.beta_is_moderator(), public.beta_report_queue(), public.beta_resolve_report(text,boolean) to authenticated;
commit;
-- Assign moderator separately using verified account UUID in SQL Editor.
