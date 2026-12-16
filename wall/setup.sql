-- 課堂共筆牆：Supabase 設定（整段貼進 SQL Editor，按 Run 一次即可；重複執行也安全）
-- 和 CUTe 文案醫院共用同一個 Supabase 專案，不影響原本的 student_progress。
-- 同學不用登入，也不走匿名註冊（同一個 Wi-Fi 很多人同時註冊會被擋），直接用公開金鑰寫入。
-- 學號、姓名只有老師讀得到（靠老師密碼匯出）；牆上只顯示暱稱。

create extension if not exists pgcrypto with schema extensions;

-- 0) 老師密碼：全部的牆共用一組（第一次開牆時設定），只存雜湊
create table if not exists public.wall_teacher (
  id       int primary key default 1 check (id = 1),
  pin_hash text not null
);

-- 1) 牆：每堂課開一面；course 用來把同一門課、同一學期的牆歸在一起
create table if not exists public.wall_rooms (
  room       text primary key check (room ~ '^[A-Za-z0-9_-]{2,20}$'),
  question   text not null default '' check (char_length(question) <= 120),
  created_at timestamptz not null default now()
);
alter table public.wall_rooms add column if not exists course text not null default '' check (char_length(course) <= 40);
alter table public.wall_rooms drop column if exists pin_hash;

-- 2) 發言：每則一列
create table if not exists public.wall_posts (
  id         bigint generated always as identity primary key,
  room       text not null references public.wall_rooms(room) on delete cascade,
  nickname   text not null check (char_length(btrim(nickname)) between 1 and 16),
  body       text not null check (char_length(btrim(body)) between 1 and 200),
  hidden     boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.wall_posts add column if not exists student_id text not null default '' check (char_length(student_id) <= 20);
alter table public.wall_posts add column if not exists real_name  text not null default '' check (char_length(real_name) <= 20);
create index if not exists wall_posts_room_idx on public.wall_posts (room, id);

-- 3) 列級安全：誰都能讀沒被隱藏的發言（只有暱稱和內容）、能發言；不能改、不能刪
alter table public.wall_teacher enable row level security;
alter table public.wall_rooms enable row level security;
alter table public.wall_posts enable row level security;
drop policy if exists "read posts" on public.wall_posts;
drop policy if exists "add posts" on public.wall_posts;
create policy "read posts" on public.wall_posts for select to anon, authenticated using (not hidden);
create policy "add posts" on public.wall_posts for insert to anon, authenticated
  with check (hidden = false and char_length(btrim(student_id)) between 1 and 20 and char_length(btrim(real_name)) between 1 and 20);

revoke all on public.wall_teacher from anon, authenticated;
revoke all on public.wall_rooms from anon, authenticated;
revoke all on public.wall_posts from anon, authenticated;
grant select (id, room, nickname, body, hidden, created_at) on public.wall_posts to anon, authenticated;   -- 學號、姓名不給讀
grant insert (room, nickname, body, student_id, real_name) on public.wall_posts to anon, authenticated;

-- 舊版函式（每面牆各一組密碼）拿掉
drop function if exists public.wall_create(text, text, text);
drop function if exists public.wall_check_pin(text, text);
drop function if exists public.wall_set_question(text, text, text);
drop function if exists public.wall_hide(text, text, bigint);
drop function if exists public.wall_clear(text, text);

-- 4) 讀牆的題目
create or replace function public.wall_info(p_room text)
returns table (room text, question text, course text)
language sql security definer set search_path = '' as $$
  select r.room, r.question, r.course from public.wall_rooms r where r.room = p_room;
$$;

-- 5) 檢查老師密碼
create or replace function public.wall_check_pin(p_pin text)
returns boolean
language sql security definer set search_path = '' as $$
  select exists (select 1 from public.wall_teacher t where t.pin_hash = extensions.crypt(p_pin, t.pin_hash));
$$;

-- 6) 開一面新牆；第一次開牆時，這組密碼就成為老師密碼
--    回傳 'ok'、'taken'（代碼用過了）或 'badpin'（密碼不對）
create or replace function public.wall_create(p_pin text, p_room text, p_question text, p_course text)
returns text
language plpgsql security definer set search_path = '' as $$
begin
  if char_length(coalesce(p_pin, '')) < 4 then return 'badpin'; end if;
  if not exists (select 1 from public.wall_teacher) then
    insert into public.wall_teacher (id, pin_hash) values (1, extensions.crypt(p_pin, extensions.gen_salt('bf')));
  elsif not public.wall_check_pin(p_pin) then
    return 'badpin';
  end if;
  insert into public.wall_rooms (room, question, course) values (p_room, coalesce(p_question, ''), coalesce(p_course, ''));
  return 'ok';
exception when unique_violation then
  return 'taken';
end; $$;

-- 7) 老師用：改題目、隱藏一則、清空整面牆（都要老師密碼）
create or replace function public.wall_set_question(p_pin text, p_room text, p_question text)
returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not public.wall_check_pin(p_pin) then return false; end if;
  update public.wall_rooms set question = left(coalesce(p_question, ''), 120) where room = p_room;
  return true;
end; $$;

create or replace function public.wall_hide(p_pin text, p_room text, p_id bigint)
returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not public.wall_check_pin(p_pin) then return false; end if;
  update public.wall_posts set hidden = true where id = p_id and room = p_room;
  return true;
end; $$;

create or replace function public.wall_clear(p_pin text, p_room text)
returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not public.wall_check_pin(p_pin) then return false; end if;
  update public.wall_posts set hidden = true where room = p_room;
  return true;
end; $$;

-- 8) 老師後台：列出所有牆、匯出全部發言（含學號、姓名、被隱藏的也列出來）
create or replace function public.wall_list(p_pin text)
returns table (room text, course text, question text, created_at timestamptz, posts bigint)
language plpgsql security definer set search_path = '' as $$
begin
  if not public.wall_check_pin(p_pin) then return; end if;
  return query
    select r.room, r.course, r.question, r.created_at, count(p.id)
    from public.wall_rooms r left join public.wall_posts p on p.room = r.room
    group by r.room order by r.created_at;
end; $$;

create or replace function public.wall_export(p_pin text, p_course text)
returns table (course text, room text, question text, student_id text, real_name text, nickname text, body text, hidden boolean, created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  if not public.wall_check_pin(p_pin) then return; end if;
  return query
    select r.course, r.room, r.question, p.student_id, p.real_name, p.nickname, p.body, p.hidden, p.created_at
    from public.wall_posts p join public.wall_rooms r on r.room = p.room
    where p_course is null or p_course = '' or r.course = p_course
    order by r.created_at, p.id;
end; $$;

revoke all on function public.wall_info(text), public.wall_check_pin(text), public.wall_create(text, text, text, text),
  public.wall_set_question(text, text, text), public.wall_hide(text, text, bigint), public.wall_clear(text, text),
  public.wall_list(text), public.wall_export(text, text) from public;
grant execute on function public.wall_info(text), public.wall_check_pin(text), public.wall_create(text, text, text, text),
  public.wall_set_question(text, text, text), public.wall_hide(text, text, bigint), public.wall_clear(text, text),
  public.wall_list(text), public.wall_export(text, text) to anon, authenticated;
