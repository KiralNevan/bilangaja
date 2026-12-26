begin;

create extension if not exists pgtap;

select plan(9);

insert into auth.users (id) values
  ('00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-00000000000b');

select id as category_a
from categories
where user_id = '00000000-0000-0000-0000-00000000000a'
  and name = 'Makanan'
\gset

select id as category_global
from categories
where user_id is null
  and name = 'Makanan'
\gset

set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';

select lives_ok(
  format(
    $$ insert into budgets (category_id, month, limit_amount)
       values (%L, '2027-01-01', 500000) $$,
    :'category_a'
  ),
  'user A bisa membuat budget tanpa user_id'
);

select is(
  (
    select count(*)
    from budgets
    where user_id = '00000000-0000-0000-0000-00000000000a'
      and category_id = :'category_a'::uuid
      and month = '2027-01-01'
      and limit_amount = 500000
  ),
  1::bigint,
  'budget tersimpan dengan user_id dari auth.uid()'
);

select lives_ok(
  format(
    $$ update budgets
       set limit_amount = 600000
       where user_id = %L
         and category_id = %L
         and month = '2027-01-01' $$,
    '00000000-0000-0000-0000-00000000000a',
    :'category_a'
  ),
  'user A bisa mengubah budget sendiri'
);

select throws_ok(
  format(
    $$ insert into budgets (category_id, month, limit_amount)
       values (%L, '2027-01-02', 100000) $$,
    :'category_a'
  ),
  '23514',
  null,
  'month bukan tanggal 1 ditolak check'
);

select throws_ok(
  format(
    $$ insert into budgets (category_id, month, limit_amount)
       values (%L, '2027-02-01', 0) $$,
    :'category_a'
  ),
  '23514',
  null,
  'limit_amount 0 ditolak check'
);

set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';

select is(
  (
    select count(*)
    from budgets
    where user_id = '00000000-0000-0000-0000-00000000000a'
  ),
  0::bigint,
  'user B tidak melihat budget user A'
);

select is_empty(
  $$ update budgets
     set limit_amount = 1
     where user_id = '00000000-0000-0000-0000-00000000000a'
     returning user_id $$,
  'user B tidak bisa mengubah budget user A'
);

select throws_ok(
  format(
    $$ insert into budgets (category_id, month, limit_amount)
       values (%L, '2027-02-01', 100000) $$,
    :'category_a'
  ),
  'P0001',
  'invalid_category',
  'budget dengan kategori user A ditolak trigger'
);

select throws_ok(
  format(
    $$ insert into budgets (user_id, category_id, month, limit_amount)
       values (%L, %L, '2027-03-01', 100000) $$,
    '00000000-0000-0000-0000-00000000000a',
    :'category_global'
  ),
  '42501',
  null,
  'user B tidak bisa menulis budget atas nama user A'
);

select * from finish();

rollback;
