-- 3Rs assessment, 15 December 2026. Run once in a NEW Supabase project.
begin;
create table public.rs3_profiles (
 user_id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null check (char_length(display_name) between 1 and 120),
 role text not null check (role in ('teacher','admin')),
 grade integer,
 check ((role='admin' and grade is null) or (role='teacher' and grade is not null and grade between 2 and 6))
);
create table public.rs3_scores (
 grade integer not null check (grade between 2 and 6),
 student_no integer not null check (student_no between 1 and 50),
 student_name text not null check (char_length(btrim(student_name)) between 1 and 150),
 oral integer check (oral between 0 and 10),
 reading integer check (reading between 0 and 20),
 dictation integer check (dictation between 0 and 10),
 writing integer check (writing between 0 and 20),
 math integer check (math between 0 and 40),
 note text not null default '' check (char_length(note)<=1000),
 updated_at timestamptz not null default now(),
 updated_by uuid references auth.users(id) on delete set null,
 primary key (grade,student_no)
);
alter table public.rs3_profiles enable row level security;
alter table public.rs3_scores enable row level security;
revoke all on public.rs3_profiles,public.rs3_scores from anon,authenticated;
grant select on public.rs3_profiles to authenticated;
grant select,insert,update,delete on public.rs3_scores to authenticated;
create policy own_profile on public.rs3_profiles for select to authenticated using (user_id=(select auth.uid()));
create policy score_read on public.rs3_scores for select to authenticated using (
 exists (select 1 from public.rs3_profiles p where p.user_id=(select auth.uid()) and (p.role='admin' or p.grade=rs3_scores.grade)));
create policy score_insert on public.rs3_scores for insert to authenticated with check (
 exists (select 1 from public.rs3_profiles p where p.user_id=(select auth.uid()) and (p.role='admin' or p.grade=rs3_scores.grade)));
create policy score_update on public.rs3_scores for update to authenticated using (
 exists (select 1 from public.rs3_profiles p where p.user_id=(select auth.uid()) and (p.role='admin' or p.grade=rs3_scores.grade)))
 with check (exists (select 1 from public.rs3_profiles p where p.user_id=(select auth.uid()) and (p.role='admin' or p.grade=rs3_scores.grade)));
create policy score_delete on public.rs3_scores for delete to authenticated using (
 exists (select 1 from public.rs3_profiles p where p.user_id=(select auth.uid()) and p.role='admin'));
create function public.rs3_stamp() returns trigger language plpgsql set search_path='' as $$
begin
 if TG_OP='UPDATE' then
  if NEW.grade<>OLD.grade or NEW.student_no<>OLD.student_no then raise exception 'Student key cannot be changed'; end if;
 end if;
 NEW.updated_at=now();
 NEW.updated_by=auth.uid();
 return NEW;
end;
$$;
create trigger rs3_stamp before insert or update on public.rs3_scores for each row execute function public.rs3_stamp();
-- POST RPCs (security invoker, RLS remains enforced) keep private data reads
-- out of the existing root service worker's GET cache.
create function public.rs3_my_profile() returns setof public.rs3_profiles
language sql stable security invoker set search_path='' as $
 select * from public.rs3_profiles where user_id=(select auth.uid());
$;
create function public.rs3_read_scores() returns setof public.rs3_scores
language sql stable security invoker set search_path='' as $
 select * from public.rs3_scores order by grade,student_no;
$;
revoke all on function public.rs3_my_profile(),public.rs3_read_scores() from public,anon,authenticated;
grant execute on function public.rs3_my_profile(),public.rs3_read_scores() to authenticated;
commit;

-- After creating each confirmed user in Authentication > Users, execute ONE of these
-- examples after replacing the email and display name with the real account.
-- Do not commit real emails/passwords/student records to GitHub.
-- insert into public.rs3_profiles(user_id,display_name,role,grade)
-- select id,'ครูประจำชั้น ป.2','teacher',2 from auth.users where email='teacher@example.invalid';
-- insert into public.rs3_profiles(user_id,display_name,role,grade)
-- select id,'หัวหน้ากลุ่มบริหารงานวิชาการ','admin',null from auth.users where email='admin@example.invalid';
