-- Finini Dashboard — initial schema
--
-- Single primary user, with per-task access for an occasional helper. That
-- model is baked into the policies below: every row hangs off `owner_id`, and
-- sharing is granted one task at a time.
--
-- IF THE ANSWER TO "WHO USES THIS" TURNS OUT TO BE SEVERAL ADMINISTRATORS,
-- THIS IS WHERE IT CHANGES. You would add an `accounts` table and an
-- `account_members` join table, replace `tasks.owner_id` with `account_id`,
-- and rewrite every policy below to check membership rather than ownership.
-- It is a rewrite of this file, not an addition to it — which is why the
-- question is worth settling before this runs anywhere real.

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  email text not null,
  name text not null default '',
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "read own profile"
  on public.profiles for select
  using (auth.uid() = id);

-- WITH CHECK, not just USING. USING alone decides which rows may be updated;
-- without WITH CHECK the *resulting* row is never validated, so a user could
-- rewrite their own row into something they should not be able to produce.
create policy "update own profile"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- The email on this row is a mirror of the verified address in auth.users and
-- is not the user's to change. It was writable, and sharing used to resolve by
-- matching it against invitations — so setting it to somebody else's address
-- handed over every task ever shared with that address. Sharing now resolves
-- against the verified address in the token instead (see task_permission), and
-- this trigger closes the door behind it.
create function public.freeze_profile_email()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  new.email := old.email;
  return new;
end;
$$;

create trigger profiles_freeze_email
  before update on public.profiles
  for each row execute function public.freeze_profile_email();

-- Supabase creates the auth.users row; this mirrors it into a table we can
-- join against and apply our own policies to.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, email, name)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'name', '')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- tasks
-- ---------------------------------------------------------------------------

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles on delete cascade,
  -- The project this sits inside. Null for a top-level project; deleting a
  -- project takes its parts with it. Depth is capped at one by the trigger
  -- below rather than left to the client.
  parent_id uuid references public.tasks on delete cascade,
  title text not null,
  description text not null default '',
  end_state text not null default '',
  start_date date not null,
  end_date date not null,
  status text not null default 'not_started'
    check (status in ('not_started', 'in_progress', 'done')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index tasks_owner_idx on public.tasks (owner_id);
create index tasks_parent_idx on public.tasks (parent_id);

-- Exactly one level of nesting. A part cannot itself take parts: the client
-- asked for "a project within a project", and arbitrary depth is what turns a
-- self-management tool into the platform he said he didn't want. Enforced here
-- so it holds however the rows arrive — client, SQL editor, or import.
-- SECURITY DEFINER so it can read the proposed parent whatever the caller can
-- see. As an invoker-rights function, a parent hidden by row-level security
-- simply returned no row and every check below silently passed.
create function public.enforce_single_nesting()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
declare
  parent_owner uuid;
  grandparent uuid;
begin
  if new.parent_id is null then
    return new;
  end if;

  if new.parent_id = new.id then
    raise exception 'A project cannot contain itself';
  end if;

  select owner_id, parent_id into parent_owner, grandparent
  from public.tasks where id = new.parent_id;

  if parent_owner is null then
    raise exception 'That project does not exist';
  end if;

  -- A part must belong to the same person as the project holding it.
  --
  -- Nothing checked this before: the row policies validate owner_id and never
  -- looked at parent_id. Because access flows downward, someone with 'edit' on
  -- a part could move it under a project of their own and then share that
  -- project — handing the owner's work to third parties without ever touching
  -- the owner's sharing settings.
  if parent_owner <> new.owner_id then
    raise exception 'A part must belong to the same owner as its project';
  end if;

  if grandparent is not null then
    raise exception 'A sub-project cannot contain further sub-projects';
  end if;

  -- A project that already has parts cannot become a part of something else.
  if exists (select 1 from public.tasks where parent_id = new.id) then
    raise exception 'A project with parts cannot itself become a part';
  end if;

  return new;
end;
$$;

create trigger tasks_single_nesting
  before insert or update of parent_id on public.tasks
  for each row execute function public.enforce_single_nesting();

alter table public.tasks enable row level security;

-- ---------------------------------------------------------------------------
-- sharing
--
-- Invitations are by email, because the helper may not have an account yet
-- when the task is shared. `shared_with` resolves to a profile once they sign
-- up; until then the row is an outstanding invitation.
-- ---------------------------------------------------------------------------

create table public.task_shares (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks on delete cascade,
  invitee_email text not null,
  permission text not null check (permission in ('view', 'comment', 'edit')),
  link_token text not null default encode(gen_random_bytes(9), 'hex'),
  invited_at timestamptz not null default now(),
  -- One row per person per task. Case-insensitivity comes from the trigger
  -- below normalising the address rather than from an expression index,
  -- because PostgREST's upsert can only target a constraint on plain columns
  -- — and re-inviting someone has to change their level, not fail.
  unique (task_id, invitee_email)
);

-- Helper@x.com and helper@x.com are one mailbox. Folding on the way in means
-- the unique constraint above and the profile join below agree on that,
-- whatever case the client sends.
create function public.normalise_invitee_email()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  new.invitee_email := lower(trim(new.invitee_email));
  return new;
end;
$$;

create trigger task_shares_normalise_email
  before insert or update of invitee_email on public.task_shares
  for each row execute function public.normalise_invitee_email();

create index task_shares_email_idx on public.task_shares (invitee_email);

alter table public.task_shares enable row level security;

-- The signed-in user's permission on a task: 'owner', one of the three share
-- tiers, or null. Written as a function so the policies below read as English
-- rather than repeating the same subqueries eight times.
--
-- Access flows downward: sharing a project shares the parts inside it, the way
-- a shared folder carries its contents. A part can still be shared on its own
-- without giving away the project — and a grant made directly on the part wins
-- over the inherited one, since it is the more specific decision.
--
-- Invitations resolve against the *verified* email in the caller's token, not
-- against public.profiles. The profiles table is written by the user; matching
-- on it meant anyone could claim another person's invitations by editing their
-- own row. auth.jwt() comes from the auth system and the user cannot forge it.
--
-- This assumes email confirmation is switched on in Supabase Auth. With it off,
-- a signup can carry an unverified address and this check inherits that
-- weakness — see docs/security.md.
create function public.task_permission(target_task uuid)
returns text
language sql
stable
security definer set search_path = ''
as $$
  with target as (
    select id, parent_id, owner_id from public.tasks where id = target_task
  ),
  granted as (
    select s.task_id, s.permission
    from public.task_shares s
    where s.invitee_email = lower(auth.jwt() ->> 'email')
  )
  select case
    when (select owner_id from target) = auth.uid() then 'owner'
    else coalesce(
      (select permission from granted where task_id = (select id from target) limit 1),
      (select permission from granted where task_id = (select parent_id from target) limit 1)
    )
  end;
$$;

create policy "owner manages own tasks"
  on public.tasks for all
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

create policy "shared users read a task"
  on public.tasks for select
  using (public.task_permission(id) is not null);

-- Only the 'edit' tier may change a task, and only the fields — never the
-- owner. Reassigning ownership is not a thing a helper can do.
create policy "editors update a shared task"
  on public.tasks for update
  using (public.task_permission(id) = 'edit')
  with check (public.task_permission(id) = 'edit' and owner_id = (
    select t.owner_id from public.tasks t where t.id = tasks.id
  ));

create policy "owner manages shares"
  on public.task_shares for all
  using (public.task_permission(task_id) = 'owner')
  with check (public.task_permission(task_id) = 'owner');

-- Their own row, and only their own. The predicate here used to be "has any
-- access to this task", which let a view-only helper read every other invitee's
-- email address — the policy's name was the intent, not the behaviour.
create policy "shared users see their own share"
  on public.task_shares for select
  using (invitee_email = lower(auth.jwt() ->> 'email'));

-- ---------------------------------------------------------------------------
-- notes
--
-- Append-only by design: there is no update policy, so a note cannot be
-- rewritten after the fact. That is what makes the log worth summarising.
-- ---------------------------------------------------------------------------

create table public.task_notes (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks on delete cascade,
  author_id uuid references public.profiles on delete set null,
  body text not null,
  created_at timestamptz not null default now()
);

create index task_notes_task_idx on public.task_notes (task_id, created_at desc);

alter table public.task_notes enable row level security;

create policy "anyone with access reads notes"
  on public.task_notes for select
  using (public.task_permission(task_id) is not null);

-- 'comment' is the tier that exists precisely so a helper can add notes
-- without being able to change the task itself.
create policy "commenters and above write notes"
  on public.task_notes for insert
  with check (
    public.task_permission(task_id) in ('owner', 'comment', 'edit')
    and author_id = auth.uid()
  );

create policy "authors delete their own notes"
  on public.task_notes for delete
  using (author_id = auth.uid() or public.task_permission(task_id) = 'owner');

-- ---------------------------------------------------------------------------
-- activity events
--
-- The TypeScript side models these as a discriminated union; flattened here
-- with from_status/to_status null except on a status change.
--
-- Written by triggers rather than by the client, so the log cannot drift if
-- anything else ever writes to this database. There is deliberately no insert
-- policy: nothing but the triggers below can add to it.
-- ---------------------------------------------------------------------------

create table public.task_events (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks on delete cascade,
  type text not null
    check (type in ('created', 'status_changed', 'note_added', 'dates_changed')),
  from_status text,
  to_status text,
  at timestamptz not null default now()
);

create index task_events_task_idx on public.task_events (task_id, at desc);

alter table public.task_events enable row level security;

create policy "anyone with access reads events"
  on public.task_events for select
  using (public.task_permission(task_id) is not null);

create function public.log_task_change()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  if TG_OP = 'INSERT' then
    insert into public.task_events (task_id, type) values (new.id, 'created');
    return new;
  end if;

  if new.status is distinct from old.status then
    insert into public.task_events (task_id, type, from_status, to_status)
    values (new.id, 'status_changed', old.status, new.status);
  end if;

  if new.start_date is distinct from old.start_date
     or new.end_date is distinct from old.end_date then
    insert into public.task_events (task_id, type) values (new.id, 'dates_changed');
  end if;

  -- Renaming or rewording is housekeeping, not movement, so it logs nothing —
  -- otherwise tidying a stalled task would make it look alive.
  new.updated_at = now();
  return new;
end;
$$;

create trigger tasks_log_insert
  after insert on public.tasks
  for each row execute function public.log_task_change();

create trigger tasks_log_update
  before update on public.tasks
  for each row execute function public.log_task_change();

create function public.log_note_added()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.task_events (task_id, type) values (new.task_id, 'note_added');
  return new;
end;
$$;

-- Deleting a note is a correction, so only the insert is logged.
create trigger task_notes_log_insert
  after insert on public.task_notes
  for each row execute function public.log_note_added();

-- ---------------------------------------------------------------------------
-- column privileges
--
-- Row policies decide which rows a client may touch; they say nothing about
-- which columns. Supabase grants the API roles table-wide access by default, so
-- every column below was writable straight from the browser:
--
--   link_token   the share link itself — a client-chosen token is a guessable
--                one, which defeats the point of it being random
--   updated_at   the timestamp the stall warning reads. An editor could stamp
--                it forward and make abandoned work look busy — exactly the
--                thing the client asked to be warned about
--   owner_id     handing a task to someone else, or taking one
--
-- Order matters and is easy to get wrong: a table-level GRANT beats a column
-- REVOKE, so revoking single columns while the role still holds table-wide
-- UPDATE does nothing at all. The privilege has to be withdrawn at table level
-- first and then granted back column by column.
--
-- These run last for the same reason. Anything that re-grants table-wide access
-- afterwards — a later migration, a dashboard action — silently undoes them.
-- ---------------------------------------------------------------------------

-- Nothing is writable anonymously. Row-level security already refuses, but a
-- signed-out client should not hold the privilege in the first place.
revoke insert, update, delete on public.tasks from anon;
revoke insert, update, delete on public.task_shares from anon;
revoke insert, update, delete on public.task_notes from anon;
revoke insert, update, delete on public.task_events from anon;
revoke insert, update, delete on public.profiles from anon;

-- tasks: the client supplies the fields it authored, and nothing else.
revoke insert, update on public.tasks from authenticated;
grant insert (owner_id, parent_id, title, description, end_state, start_date, end_date, status)
  on public.tasks to authenticated;
grant update (parent_id, title, description, end_state, start_date, end_date, status)
  on public.tasks to authenticated;

-- task_shares: task_id and invitee_email stay writable because PostgREST names
-- every supplied column in the ON CONFLICT UPDATE of an upsert, and re-inviting
-- someone has to change their level rather than fail.
revoke insert, update on public.task_shares from authenticated;
grant insert (task_id, invitee_email, permission) on public.task_shares to authenticated;
grant update (task_id, invitee_email, permission) on public.task_shares to authenticated;

-- task_notes: append-only, so no update privilege at all.
revoke insert, update on public.task_notes from authenticated;
grant insert (task_id, author_id, body) on public.task_notes to authenticated;

-- task_events: written by the triggers above, which run as the definer and are
-- unaffected by this.
revoke insert, update, delete on public.task_events from authenticated;

-- profiles: the display name is the only thing its owner may change. The email
-- mirrors the verified address in auth.users and is what sharing resolves
-- against.
revoke insert, update on public.profiles from authenticated;
grant update (name) on public.profiles to authenticated;

-- Deliberately NOT revoking execute on public.task_permission(uuid): policy
-- expressions are evaluated with the querying role's privileges, so taking
-- EXECUTE away from `authenticated` makes every policy that calls it fail and
-- locks the whole application out.
