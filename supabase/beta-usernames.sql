-- CampusTogether beta: optional username bylines, not anonymous posting.
-- Apply only to an isolated test Supabase database after the core schema and
-- policies exist. This migration does not change existing RLS, grants, or posts.
begin;

alter table public.messages add column if not exists author_username text;
comment on column public.messages.author_username is
  'Optional, server-set username at posting time. NULL means no byline.';

create or replace function public.beta_set_message_username()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  current_user_id uuid;
  chosen_username text;
begin
  if TG_OP = 'UPDATE' then
    -- Do not add a byline retroactively or replace an existing one.
    new.author_username := old.author_username;
    return new;
  end if;

  if new.author_username is null then
    return new;
  end if;

  -- A non-null input only indicates opt-in. Never trust it as a username.
  current_user_id := auth.uid();
  if current_user_id is null or new.user_id is distinct from current_user_id then
    raise exception using errcode = '42501', message = 'You can only share your own username.';
  end if;

  select p.username into chosen_username
    from public.profiles p
    where p.id = current_user_id;

  if chosen_username is null or chosen_username !~ '^[A-Za-z0-9_]{3,24}$' then
    raise exception using errcode = '22023', message = 'Choose a valid profile username before sharing it.';
  end if;

  new.author_username := chosen_username;
  return new;
end;
$function$;

drop trigger if exists beta_message_username on public.messages;
create trigger beta_message_username
  before insert or update on public.messages
  for each row execute function public.beta_set_message_username();

revoke execute on function public.beta_set_message_username() from public, anon, authenticated;
notify pgrst, 'reload schema';

commit;
