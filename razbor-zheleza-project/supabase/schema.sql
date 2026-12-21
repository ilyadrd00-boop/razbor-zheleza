-- РАЗБОР ЖЕЛЕЗА: базовая схема Supabase/PostgreSQL.
create extension if not exists pgcrypto;

create type public.app_role as enum ('user','moderator','admin');
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique not null check (char_length(username) between 2 and 32),
 bio text default '',
 avatar_url text,
 role public.app_role not null default 'user',
 created_at timestamptz not null default now()
);
create table public.posts (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(title) between 4 and 180),
 body text not null check(char_length(body) between 1 and 20000),
 category text not null,
 image_urls text[] not null default '{}',
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.comments (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 parent_id uuid references public.comments(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 5000),
 created_at timestamptz not null default now()
);
create table public.likes (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 unique(post_id,user_id)
);
create table public.favorites (
 user_id uuid not null references public.profiles(id) on delete cascade,
 post_id uuid not null references public.posts(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(user_id,post_id)
);
create table public.conversations (
 id uuid primary key default gen_random_uuid(),
 user_a uuid not null references public.profiles(id) on delete cascade,
 user_b uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 check(user_a <> user_b)
);
create unique index conversations_pair on public.conversations(least(user_a,user_b),greatest(user_a,user_b));
create table public.messages (
 id uuid primary key default gen_random_uuid(),
 conversation_id uuid not null references public.conversations(id) on delete cascade,
 sender_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 5000),
 image_url text,
 read_at timestamptz,
 created_at timestamptz not null default now()
);
create table public.notifications (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 actor_id uuid references public.profiles(id) on delete set null,
 kind text not null check(kind in ('like','comment','reply','message','mention')),
 post_id uuid references public.posts(id) on delete cascade,
 comment_id uuid references public.comments(id) on delete cascade,
 read_at timestamptz,
 created_at timestamptz not null default now()
);
create table public.editorial (
 id uuid primary key default gen_random_uuid(),
 kind text not null check(kind in ('news','article')),
 title text not null,
 slug text unique not null,
 excerpt text not null default '',
 body text not null default '',
 cover_url text,
 category text not null default 'Общее',
 author_id uuid references public.profiles(id) on delete set null,
 published boolean not null default false,
 published_at timestamptz,
 created_at timestamptz not null default now()
);

-- Автоматическое создание профиля после регистрации.
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,username) values(new.id,coalesce(nullif(new.raw_user_meta_data->>'username',''),split_part(new.email,'@',1)))
 on conflict(id) do nothing;
 return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

-- Роль берётся из защищённой таблицы, менять её клиент не может.
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role in ('moderator','admin'))
$$;
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role='admin')
$$;
create or replace function public.current_app_role() returns public.app_role language sql stable security definer set search_path=public as $$
 select role from public.profiles where id=auth.uid()
$$;

alter table public.profiles enable row level security;
alter table public.posts enable row level security;
alter table public.comments enable row level security;
alter table public.likes enable row level security;
alter table public.favorites enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.notifications enable row level security;
alter table public.editorial enable row level security;

create policy "profiles readable" on public.profiles for select using(true);
create policy "profile owner update" on public.profiles for update using(auth.uid()=id) with check(auth.uid()=id and role=public.current_app_role());
create policy "profile insert self" on public.profiles for insert with check(auth.uid()=id and role='user');
create policy "posts public read" on public.posts for select using(true);
create policy "post create auth" on public.posts for insert to authenticated with check(auth.uid()=user_id);
create policy "post owner or staff update" on public.posts for update using(auth.uid()=user_id or public.is_staff()) with check(auth.uid()=user_id or public.is_staff());
create policy "post owner or staff delete" on public.posts for delete using(auth.uid()=user_id or public.is_staff());
create policy "comments public read" on public.comments for select using(true);
create policy "comment create auth" on public.comments for insert to authenticated with check(auth.uid()=user_id);
create policy "comment owner or staff delete" on public.comments for delete using(auth.uid()=user_id or public.is_staff());
create policy "likes read" on public.likes for select using(true);
create policy "like self" on public.likes for insert to authenticated with check(auth.uid()=user_id);
create policy "unlike self" on public.likes for delete using(auth.uid()=user_id);
create policy "favorites own" on public.favorites for all to authenticated using(auth.uid()=user_id) with check(auth.uid()=user_id);
create policy "conversation participants read" on public.conversations for select to authenticated using(auth.uid() in (user_a,user_b));
create policy "conversation participant create" on public.conversations for insert to authenticated with check(auth.uid() in (user_a,user_b));
create policy "conversation participants delete" on public.conversations for delete to authenticated using(auth.uid() in (user_a,user_b));
create policy "message participants read" on public.messages for select to authenticated using(exists(select 1 from public.conversations c where c.id=conversation_id and auth.uid() in(c.user_a,c.user_b)));
create policy "message participant send" on public.messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from public.conversations c where c.id=conversation_id and auth.uid() in(c.user_a,c.user_b)));
create policy "message sender or recipient update" on public.messages for update to authenticated using(exists(select 1 from public.conversations c where c.id=conversation_id and auth.uid() in(c.user_a,c.user_b)));
create policy "notifications owner read" on public.notifications for select to authenticated using(user_id=auth.uid());
create policy "notifications owner update" on public.notifications for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "editorial published read" on public.editorial for select using(published=true or public.is_staff());
create policy "editorial staff manage" on public.editorial for all to authenticated using(public.is_staff()) with check(public.is_staff());

-- Индексы и Realtime для диалогов.
create index posts_created_idx on public.posts(created_at desc);
create index comments_post_idx on public.comments(post_id,created_at);
create index messages_conversation_idx on public.messages(conversation_id,created_at);
create index notifications_user_idx on public.notifications(user_id,created_at desc);
alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.notifications;

-- ВАЖНО: назначьте первого администратора вручную через SQL Editor после создания пользователя:
-- update public.profiles set role='admin' where username='ВАШ_НИКНЕЙМ';
