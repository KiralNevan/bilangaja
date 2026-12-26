begin;

create extension if not exists pgtap;

select plan(12);

insert into auth.users (id) values
  ('00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-00000000000b');

select id as category_a
from categories
where user_id = '00000000-0000-0000-0000-00000000000a'
  and name = 'Makanan'
\gset

select id as wallet_a
from wallets
where user_id = '00000000-0000-0000-0000-00000000000a'
  and name = 'Tunai'
\gset

select id as wallet_b
from wallets
where user_id = '00000000-0000-0000-0000-00000000000b'
  and name = 'Tunai'
\gset

set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';

select lives_ok(
  format(
    $$ insert into recurring_rules
         (category_id, wallet_id, kind, amount, note, freq, start_date)
       values (%L, %L, 'expense', 50000, 'nonton', 'monthly',
         '2027-01-01') $$,
    :'category_a',
    :'wallet_a'
  ),
  'user A bisa membuat rule berulang tanpa user_id'
);

select is(
  (
    select count(*)
    from recurring_rules
    where user_id = '00000000-0000-0000-0000-00000000000a'
      and amount = 50000
      and freq = 'monthly'
  ),
  1::bigint,
  'rule berulang tersimpan dengan user_id dari auth.uid()'
);

select lives_ok(
  $$ update recurring_rules
     set amount = 60000, active = false
     where user_id = '00000000-0000-0000-0000-00000000000a' $$,
  'user A bisa mengubah rule sendiri'
);

select id as rule_a
from recurring_rules
where user_id = '00000000-0000-0000-0000-00000000000a'
limit 1
\gset

select throws_ok(
  format(
    $$ insert into recurring_rules
         (category_id, kind, amount, freq, start_date)
       values (%L, 'expense', 1000, 'daily', '2027-01-01') $$,
    :'category_a'
  ),
  '23514',
  null,
  'freq daily ditolak check'
);

select throws_ok(
  format(
    $$ insert into recurring_rules
         (category_id, kind, amount, freq, start_date)
       values (%L, 'expense', 0, 'weekly', '2027-01-01') $$,
    :'category_a'
  ),
  '23514',
  null,
  'amount 0 ditolak check'
);

set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';

select is(
  (
    select count(*)
    from recurring_rules
    where user_id = '00000000-0000-0000-0000-00000000000a'
  ),
  0::bigint,
  'user B tidak melihat rule user A'
);

select throws_ok(
  format(
    $$ insert into recurring_rules
         (category_id, kind, amount, freq, start_date)
       values (%L, 'expense', 1000, 'weekly', '2027-01-01') $$,
    :'category_a'
  ),
  'P0001',
  'invalid_category',
  'rule dengan kategori user A ditolak trigger'
);

select throws_ok(
  format(
    $$ insert into recurring_rules
         (wallet_id, kind, amount, freq, start_date)
       values (%L, 'expense', 1000, 'weekly', '2027-01-01') $$,
    :'wallet_a'
  ),
  'P0001',
  'invalid_wallet',
  'rule dengan dompet user A ditolak trigger'
);

set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';

select lives_ok(
  format(
    $$ insert into transactions
         (client_id, user_id, recurring_rule_id, recurring_due_date, kind,
          amount, source, occurred_at)
       values ('22222222-2222-4222-8222-222222222222', %L, %L,
         '2027-01-01', 'expense', 50000, 'recurring', now()) $$,
    '00000000-0000-0000-0000-00000000000a',
    :'rule_a'
  ),
  'transaksi berulang dengan rule sendiri tersimpan'
);

select lives_ok(
  $$ update transactions
     set deleted_at = now()
     where id = '22222222-2222-4222-8222-222222222222'::uuid
        or client_id = '22222222-2222-4222-8222-222222222222' $$,
  'transaksi berulang bisa soft delete'
);

select throws_ok(
  format(
    $$ insert into transactions
         (client_id, user_id, recurring_rule_id, recurring_due_date, kind,
          amount, source, occurred_at)
       values ('33333333-3333-4333-8333-333333333333', %L, %L,
         '2027-01-01', 'expense', 50000, 'recurring', now()) $$,
    '00000000-0000-0000-0000-00000000000a',
    :'rule_a'
  ),
  '23505',
  null,
  'due date yang sama tetap unik walau transaksi lama dihapus'
);

set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';

select throws_ok(
  format(
    $$ insert into transactions
         (client_id, user_id, recurring_rule_id, recurring_due_date, kind,
          amount, source, occurred_at)
       values ('44444444-4444-4444-8444-444444444444', %L, %L,
         '2027-01-02', 'expense', 1000, 'recurring', now()) $$,
    '00000000-0000-0000-0000-00000000000b',
    :'rule_a'
  ),
  'P0001',
  'invalid_recurring_rule',
  'transaksi user B tidak bisa memakai rule user A'
);

select * from finish();

rollback;
