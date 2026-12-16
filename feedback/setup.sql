-- 學生回饋表：Supabase 設定（整段貼進 SQL Editor，按 Run 一次即可；重複執行也安全）
-- 和遊戲、共筆牆共用同一個 Supabase 專案。學生用公開金鑰「只能新增」，不能讀、不能改、不能刪。
-- 老師用「共筆牆的老師密碼」在 /feedback/?teacher 匯出；也可直接在 Supabase 後台 Table Editor 匯出 CSV。

create extension if not exists pgcrypto with schema extensions;

-- 老師密碼表（與共筆牆共用；若共筆牆已設定過就不會動它）
create table if not exists public.wall_teacher (
  id       int primary key default 1 check (id = 1),
  pin_hash text not null
);
alter table public.wall_teacher enable row level security;
revoke all on public.wall_teacher from anon, authenticated;

create or replace function public.wall_check_pin(p_pin text)
returns boolean
language sql security definer set search_path = '' as $$
  select exists (select 1 from public.wall_teacher t where t.pin_hash = extensions.crypt(p_pin, t.pin_hash));
$$;
revoke all on function public.wall_check_pin(text) from public;
grant execute on function public.wall_check_pin(text) to anon, authenticated;

-- 回饋表
create table if not exists public.student_feedback (
  id            bigint generated always as identity primary key,
  created_at    timestamptz not null default now(),
  course        text not null default '' check (char_length(course) <= 40),
  nickname      text not null default '' check (char_length(nickname) <= 16),
  consent       boolean not null check (consent),
  likert        jsonb not null default '{}'::jsonb check (octet_length(likert::text) < 1000),
  helpful_floors text not null default '' check (char_length(helpful_floors) <= 60),
  q_gain        text not null default '' check (char_length(q_gain) <= 1000),
  q_skill       text not null default '' check (char_length(q_skill) <= 1000),
  q_mechanic    text not null default '' check (char_length(q_mechanic) <= 1000),
  q_difficulty  text not null default '' check (char_length(q_difficulty) <= 1000),
  q_suggest     text not null default '' check (char_length(q_suggest) <= 1000),
  q_compare     text not null default '' check (char_length(q_compare) <= 1000),
  q_recommend   text not null default '' check (char_length(q_recommend) <= 1000),
  q_message     text not null default '' check (char_length(q_message) <= 500),
  user_agent    text not null default '' check (char_length(user_agent) <= 200)
);

alter table public.student_feedback enable row level security;
drop policy if exists "add feedback" on public.student_feedback;
create policy "add feedback" on public.student_feedback for insert to anon, authenticated with check (consent);

revoke all on public.student_feedback from anon, authenticated;
grant insert (course, nickname, consent, likert, helpful_floors, q_gain, q_skill, q_mechanic, q_difficulty, q_suggest, q_compare, q_recommend, q_message, user_agent)
  on public.student_feedback to anon, authenticated;
-- 沒有 select / update / delete 權限：學生看不到任何人的回饋（含自己剛送出的）

-- 老師匯出（要老師密碼）
create or replace function public.feedback_export(p_pin text)
returns setof public.student_feedback
language plpgsql security definer set search_path = '' as $$
begin
  if not public.wall_check_pin(p_pin) then return; end if;
  return query select * from public.student_feedback order by id;
end; $$;
revoke all on function public.feedback_export(text) from public;
grant execute on function public.feedback_export(text) to anon, authenticated;
