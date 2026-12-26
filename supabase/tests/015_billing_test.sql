begin;

create extension if not exists pgtap;

select plan(7);

select has_column(
  'public',
  'profiles',
  'premium_until',
  'profiles.premium_until ada'
);

insert into auth.users (id) values
  ('00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-00000000000b');

set local role service_role;

select lives_ok(
  $$ insert into billing_events (id, user_id, type, payload)
     values (
       'evt-1',
       '00000000-0000-0000-0000-00000000000a',
       'INITIAL_PURCHASE',
       '{"id":"evt-1"}'::jsonb
     ) $$,
  'service role bisa mencatat billing event'
);

select throws_ok(
  $$ insert into billing_events (id, user_id, type, payload)
     values (
       'evt-1',
       '00000000-0000-0000-0000-00000000000a',
       'RENEWAL',
       '{"id":"evt-1"}'::jsonb
     ) $$,
  '23505',
  null,
  'event id duplikat ditolak primary key'
);

select lives_ok(
  $$ update profiles
     set plan = 'premium', premium_until = now() + interval '30 days'
     where id = '00000000-0000-0000-0000-00000000000a' $$,
  'service role bisa mengaktifkan premium'
);

set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';

select throws_ok(
  $$ select * from billing_events $$,
  '42501',
  null,
  'authenticated tidak bisa membaca billing_events'
);

select throws_ok(
  $$ update profiles
     set premium_until = now()
     where id = '00000000-0000-0000-0000-00000000000a' $$,
  '42501',
  null,
  'user tidak bisa mengubah premium_until'
);

set local role anon;

select throws_ok(
  $$ select * from billing_events $$,
  '42501',
  null,
  'anon tidak bisa membaca billing_events'
);

select * from finish();

rollback;
