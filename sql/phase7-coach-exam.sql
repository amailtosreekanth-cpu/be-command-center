-- Phase 7: Coach Exam portal (coach-exam.html)
-- Run once in the Supabase SQL editor (main project). Idempotent.

-- One row per coach attempt. Answers + marks kept as jsonb keyed by question id.
create table if not exists coach_exam_attempts(
  id uuid primary key default gen_random_uuid(),
  exam_key text not null default 'pronunciation-coach-v1',
  username text not null,
  name text,
  status text not null default 'in_progress',   -- in_progress | submitted | reviewed
  answers jsonb not null default '{}'::jsonb,    -- {q1:{choice:'D'}, q7:{audio:'path', text:'...'}}
  auto_score numeric default 0,                  -- MCQ marks, computed on submit
  marks jsonb not null default '{}'::jsonb,      -- reviewer marks for subjective questions {q6:2,...}
  comments jsonb not null default '{}'::jsonb,   -- reviewer comment per question
  total_score numeric,
  max_score numeric,
  overall_note text,
  reviewed_by text,
  reviewed_at timestamptz,
  started_at timestamptz default now(),
  submitted_at timestamptz
);
create index if not exists coach_exam_attempts_user on coach_exam_attempts(username);

alter table coach_exam_attempts enable row level security;
drop policy if exists "open all" on coach_exam_attempts;
create policy "open all" on coach_exam_attempts for all using (true) with check (true);

-- Answer key lives here, NOT in the page source. Only the reviewer view reads it.
-- (RLS is permissive like every BEOS table, so this hides it from view-source, not from a determined REST user.)
create table if not exists coach_exam_key(
  exam_key text not null,
  qid text not null,
  answer jsonb,          -- MCQ: ["D"] or ["A","B"]; subjective: null
  expected text,         -- model answer shown to the reviewer
  primary key (exam_key, qid)
);
alter table coach_exam_key enable row level security;
drop policy if exists "open all" on coach_exam_key;
create policy "open all" on coach_exam_key for all using (true) with check (true);

insert into coach_exam_key (exam_key, qid, answer, expected) values
('pronunciation-coach-v1','q1','["D"]','D. Aitch /eɪtʃ/'),
('pronunciation-coach-v1','q2','["B"]','B. One and two'),
('pronunciation-coach-v1','q3','["A"]','A. First syllable'),
('pronunciation-coach-v1','q4','["D"]','D. Both variations are accepted'),
('pronunciation-coach-v1','q5','["A","B"]','A and B: /ˈɡær.ɑːʒ/ and /ɡəˈrɑːʒ/'),
('pronunciation-coach-v1','q6',null,'Pronouncing the initial unstressed A as /æ/ instead of the schwa /ə/.'),
('pronunciation-coach-v1','q7',null,'Correct American English pronunciation of ham, spam, language, fam (note the American /æ/ raising before m/ng).'),
('pronunciation-coach-v1','q8',null,'"record" is mispronounced: the speaker uses the noun stress (RE-cord) instead of the verb stress re-CORD /rɪˈkɔːrd/.'),
('pronunciation-coach-v1','q9',null,'Tongue between or lightly against the upper and lower teeth. Voiceless /θ/: air only, no vocal cord vibration. Voiced /ð/: same position, vocal cords vibrate.'),
('pronunciation-coach-v1','q10',null,'Correct American English pronunciation of compensatory, regulatory, optimization, improvisation, including vowels and syllable stress.'),
('pronunciation-coach-v1','q11',null,'A non-rhotic vowel sound, particularly /ə/, /ɑː/, /ɔː/ or /ɜː/, and certain centring diphthongs.'),
('pronunciation-coach-v1','read1',null,'Score out of 4: 4 = near-neutral, 0-2 slips · 3 = a few MTI slips · 2 = clear MTI in several areas · 1 = heavy MTI · 0 = not attempted.
Listen for —
Bonus-workshop words: neighbour NAY-ber · film (1 syllable, not FIL-im) · director · salon SAL-on · marine muh-REEN · didn''t DID-unt · narrative NAR-uh-tiv · genre ZHON-ruh · heroine HE-roh-in · antagonist an-TAG-uh-nist · aesthetic es-THET-ik · continuity kon-ti-NYOO-i-tee · cinematographer sin-uh-muh-TOG-ruh-fer · athlete ATH-leet (2 syllables) · technique tek-NEEK · aperture AP-er-chur · canvas KAN-vus · alternative awl-TUR-nuh-tiv · coupon KOO-pon · vegetable VEJ-tuh-bul · receipt ri-SEET · comfortable KUMF-tuh-bul
Lesson rules: Wednesday WENZ-day (silent D) · photography pho-TOG-ra-phy · project PRO-ject (noun) · present pri-ZENT (verb) · village VIL-ij · decision di-SI-zhun (short /ɪ/, /ʒ/) · chocolate CHOK-luht (schwa) · hour (silent H, "an hour") · thought / the / this (TH, tongue between teeth) · hot (short O) vs home (diphthong O) · invited /ɪd/, asked /t/, explained /d/ · very / warm / would (V vs W)
Rhythm & melody: "Did you" → dija, "Would you" → wouldja · "for an hour" weak forms · final "for" strong /fɔː/ · "Would you like to present it next week?" rises')
on conflict (exam_key, qid) do update set answer = excluded.answer, expected = excluded.expected;
-- Q8 and Q12 were the same clip; merged into Q8.
delete from coach_exam_key where exam_key = 'pronunciation-coach-v1' and qid = 'q12';

-- Storage bucket for recorded answers (public read so the reviewer can play them).
insert into storage.buckets (id, name, public)
values ('coach-exam', 'coach-exam', true)
on conflict (id) do nothing;

drop policy if exists "coach-exam read"   on storage.objects;
drop policy if exists "coach-exam insert" on storage.objects;
drop policy if exists "coach-exam update" on storage.objects;
drop policy if exists "coach-exam delete" on storage.objects;
create policy "coach-exam read"   on storage.objects for select using (bucket_id = 'coach-exam');
create policy "coach-exam insert" on storage.objects for insert with check (bucket_id = 'coach-exam');
create policy "coach-exam update" on storage.objects for update using (bucket_id = 'coach-exam');
create policy "coach-exam delete" on storage.objects for delete using (bucket_id = 'coach-exam');

-- make the REST API see the new tables immediately
notify pgrst, 'reload schema';
