-- 교육 준비 체크 보드: Supabase 준비
-- Supabase의 SQL Editor에 이 파일 내용을 모두 붙여 넣고 Run을 한 번 누릅니다.
-- 여러 번 실행해도 괜찮습니다. 이미 저장된 내용은 지워지지 않습니다.

-- 1. table 만들기 -------------------------------------------------------

-- 교육
create table if not exists public.trainings (
  id            uuid primary key default gen_random_uuid(),
  name          text not null check (length(btrim(name)) > 0),  -- 교육 이름
  training_date date not null,                                  -- 교육일
  created_at    timestamptz not null default now()              -- 등록한 시각
);

-- 준비 항목
create table if not exists public.prep_items (
  id          uuid primary key default gen_random_uuid(),
  training_id uuid not null references public.trainings (id) on delete cascade,  -- 어느 교육의 항목인지
  item_name   text not null,                    -- 준비 항목 이름
  sort_order  int  not null,                    -- 화면에 보이는 순서 (1~6)
  due_date    date not null,                    -- 기한
  is_done     boolean not null default false,   -- 완료 여부
  assignee    text,                             -- 맡은 사람 (비워 둘 수 있음)
  updated_at  timestamptz not null default now(),  -- 마지막으로 바뀐 시각
  unique (training_id, sort_order)
);

create index if not exists prep_items_training_id_idx on public.prep_items (training_id);

-- 2. 교육을 등록하면 준비 항목 여섯 가지를 자동으로 만들기 ---------------

create or replace function public.create_prep_items()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.prep_items (training_id, item_name, sort_order, due_date)
  values
    (new.id, '강의장 예약',    1, new.training_date - 21),
    (new.id, '강사 일정 확정', 2, new.training_date - 14),
    (new.id, '수강 안내 발송', 3, new.training_date - 7),
    (new.id, '교재 인쇄',      4, new.training_date - 5),
    (new.id, '다과 주문',      5, new.training_date - 2),
    (new.id, '장비 점검',      6, new.training_date - 1);
  return new;
end;
$$;

drop trigger if exists trainings_create_prep_items on public.trainings;
create trigger trainings_create_prep_items
  after insert on public.trainings
  for each row execute function public.create_prep_items();

-- 3. 항목이 바뀌면 바뀐 시각을 자동으로 적기 ------------------------------

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists prep_items_touch_updated_at on public.prep_items;
create trigger prep_items_touch_updated_at
  before update on public.prep_items
  for each row execute function public.touch_updated_at();

-- 4. 접근 규칙 ------------------------------------------------------------
-- 로그인이 없으므로 공개용 키(anon)로 접근합니다.
-- 교육: 읽기와 추가만 허용. 수정과 삭제는 막습니다.
-- 준비 항목: 읽기, 그리고 완료 여부와 맡은 사람 수정만 허용. 추가와 삭제는 막습니다.

alter table public.trainings  enable row level security;
alter table public.prep_items enable row level security;

revoke all on public.trainings  from anon, authenticated;
revoke all on public.prep_items from anon, authenticated;

grant select on public.trainings to anon;
grant insert (name, training_date) on public.trainings to anon;

grant select on public.prep_items to anon;
grant update (is_done, assignee) on public.prep_items to anon;

drop policy if exists "trainings read"  on public.trainings;
drop policy if exists "trainings add"   on public.trainings;
drop policy if exists "prep_items read" on public.prep_items;
drop policy if exists "prep_items edit" on public.prep_items;

create policy "trainings read"  on public.trainings  for select to anon using (true);
create policy "trainings add"   on public.trainings  for insert to anon with check (true);
create policy "prep_items read" on public.prep_items for select to anon using (true);
create policy "prep_items edit" on public.prep_items for update to anon using (true) with check (true);
