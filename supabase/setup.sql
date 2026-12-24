-- CUTe 文案醫院：Supabase 設定（整段貼進 SQL Editor，按 Run 一次即可；重複執行也安全）

-- 1) 學生進度表：每位學生（每個匿名身分）一列
create table if not exists public.student_progress (
  user_id      uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  class_code   text not null check (char_length(class_code) between 2 and 20),
  nickname     text not null check (char_length(nickname) between 1 and 16),
  pre_score    int,
  post_score   int,
  floors_done  int not null default 0,
  state        jsonb not null check (octet_length(state::text) < 400000),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
create index if not exists student_progress_class_idx on public.student_progress (class_code);

-- 2) 列級安全（RLS）：學生只能讀寫自己那一列
alter table public.student_progress enable row level security;
drop policy if exists "own select" on public.student_progress;
drop policy if exists "own insert" on public.student_progress;
drop policy if exists "own update" on public.student_progress;
create policy "own select" on public.student_progress for select to authenticated using (user_id = auth.uid());
create policy "own insert" on public.student_progress for insert to authenticated with check (user_id = auth.uid());
create policy "own update" on public.student_progress for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

revoke all on public.student_progress from anon;
grant select, insert, update on public.student_progress to authenticated;

-- 3) 老師用的檢視表（在 Supabase 後台 Table Editor 看，可匯出 CSV；學生端讀不到別人的資料）
create or replace view public.teacher_overview with (security_invoker = true) as
  select class_code, nickname, floors_done, pre_score, post_score,
         (post_score - pre_score) as gain, updated_at
  from public.student_progress
  order by class_code, nickname;

create or replace view public.teacher_writings with (security_invoker = true) as
  select p.class_code, p.nickname, (w.key)::int as floor, w.value->>'topic' as topic, w.value->>'text' as copy_text, w.value->>'at' as written_at
  from public.student_progress p, jsonb_each(coalesce(p.state->'ownRx', '{}'::jsonb)) w
  order by p.class_code, p.nickname, floor;

revoke all on public.teacher_overview, public.teacher_writings from anon, authenticated;

-- 4) 保持專案「有活動」用的小函式（GitHub Actions 每幾天呼叫一次，不含任何資料）
create or replace function public.ping() returns timestamptz
language sql security definer set search_path = '' as $$ select now(); $$;
revoke all on function public.ping() from public;
grant execute on function public.ping() to anon, authenticated;

-- 5) （v29 新增）加診題與提示使用紀錄：老師在 Table Editor 看每位學生完成幾題、作答次數、提示次數
create or replace view public.teacher_bonus with (security_invoker = true) as
  select p.class_code, p.nickname,
         (select count(*) from jsonb_each(coalesce(p.state->'bonus'->'done', '{}'::jsonb))) as bonus_done,
         (select coalesce(sum(value::int), 0) from jsonb_each_text(coalesce(p.state->'bonus'->'tries', '{}'::jsonb))) as bonus_tries,
         (select coalesce(sum(value::int), 0) from jsonb_each_text(coalesce(p.state->'bonus'->'hints', '{}'::jsonb))) as hints_used,
         p.updated_at
  from public.student_progress p
  order by p.class_code, p.nickname;
revoke all on public.teacher_bonus from anon, authenticated;
