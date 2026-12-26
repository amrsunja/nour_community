-- =============================================================================
-- Mosque registration: SIREN for France, official registration number abroad
-- Migration under test: 20261226000000_mosques_foreign_registration_number.sql
--
--   * FR: SIREN mandatory and checksum-verified, RNA rules unchanged
--   * abroad: registration_number mandatory, French identifiers never stored
--   * old apps (6 named arguments, no p_registration_number) keep working,
--     abroad their SIREN field becomes the registration number
--   * country_code is a protected column for mosque admins
--   * admin list exposes the number and a same-country duplicate warning
--   * grants: anon can't call the register / admin functions
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(37);

create schema if not exists nour_test;
grant usage on schema nour_test to public;

create or replace function nour_test.new_user(p_id uuid, p_name text)
returns uuid language plpgsql as $$
begin
  insert into auth.users (id, email, raw_user_meta_data)
  values (p_id, p_id::text || '@test.nour.local', jsonb_build_object('name', p_name));
  update public.profiles set name = p_name where id = p_id;
  return p_id;
end $$;

create or replace function nour_test.login(p_user uuid)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'is_anonymous', false)::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create or replace function nour_test.logout()
returns void language plpgsql as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
end $$;

create table nour_test.kv (k text primary key, v bigint);
grant all on nour_test.kv to public;
create or replace function nour_test.remember(p_k text, p_v bigint)
returns bigint language sql security definer as $$
  insert into nour_test.kv values (p_k, p_v) on conflict (k) do update set v = excluded.v returning v;
$$;
create or replace function nour_test.recall(p_k text)
returns bigint language sql security definer as $$ select v from nour_test.kv where k = p_k; $$;
grant execute on all functions in schema nour_test to public;

-- One fresh account per registration (a registered account becomes 'mosque').
select nour_test.new_user('a1000000-0000-0000-0000-000000000001', 'Paris');
select nour_test.new_user('a1000000-0000-0000-0000-000000000002', 'Dakar');
select nour_test.new_user('a1000000-0000-0000-0000-000000000003', 'Dakar old app');
select nour_test.new_user('a1000000-0000-0000-0000-000000000004', 'Lyon old app');
select nour_test.new_user('a1000000-0000-0000-0000-000000000005', 'Dakar twin');
select nour_test.new_user('a1000000-0000-0000-0000-000000000006', 'Abidjan');
select nour_test.new_user('a1000000-0000-0000-0000-00000000000e', 'Admin');
update public.profiles set is_admin = true where id = 'a1000000-0000-0000-0000-00000000000e';

-- ---------------------------------------------------------------------------
-- 1. SIREN checksum helper
-- ---------------------------------------------------------------------------
select ok(public.fn_is_valid_siren('123456782'), 'valid Luhn SIREN accepted');
select ok(public.fn_is_valid_siren('443061841'), 'real SIREN accepted');
select ok(not public.fn_is_valid_siren('384719288'), 'made-up SIREN rejected');
select ok(not public.fn_is_valid_siren('12345678'), '8 digits rejected');
select ok(not public.fn_is_valid_siren(null), 'null rejected');

-- ---------------------------------------------------------------------------
-- 2. France (new app)
-- ---------------------------------------------------------------------------
select nour_test.login('a1000000-0000-0000-0000-000000000001');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Paris', p_legal_status => 'association_1905', p_rna => 'W751123456',
    p_siren => '384719288', p_country_code => 'FR', p_language => 'fr', p_registration_number => null)$$,
  'P0001', 'invalid_siren', 'FR: SIREN failing the checksum is refused');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Paris', p_legal_status => 'association_1905', p_rna => null,
    p_siren => '123456782', p_country_code => 'FR', p_language => 'fr', p_registration_number => null)$$,
  'P0001', 'invalid_rna', 'FR: RNA still required for an association 1905');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Paris', p_legal_status => 'association_1905', p_rna => 'W751123456',
    p_siren => null, p_country_code => 'FR', p_language => 'fr', p_registration_number => 'ABC123')$$,
  'P0001', 'invalid_siren', 'FR: a registration number does not replace the SIREN');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Paris', p_legal_status => 'other', p_rna => null,
    p_siren => '123456782', p_country_code => 'FRA', p_language => 'fr', p_registration_number => null)$$,
  'P0001', 'invalid_country', 'country code must be ISO alpha-2');

select nour_test.remember('paris', public.fn_register_mosque(
  p_legal_name => 'Mosquée de Paris', p_legal_status => 'association_1905', p_rna => 'w751123456',
  p_siren => ' 123456782 ', p_country_code => 'fr', p_language => 'fr', p_registration_number => null));
select nour_test.logout();

select is((select siren from public.mosques where id = nour_test.recall('paris')), '123456782', 'FR: SIREN stored trimmed');
select is((select rna from public.mosques where id = nour_test.recall('paris')), 'W751123456', 'FR: RNA stored upper-case');
select is((select country_code from public.mosques where id = nour_test.recall('paris')), 'FR', 'FR: country upper-cased');
select is((select legal_registrations from public.mosques where id = nour_test.recall('paris')),
  '{"siren":"123456782","rna":"W751123456"}'::jsonb, 'FR: identifiers mirrored in legal_registrations');

-- ---------------------------------------------------------------------------
-- 3. Abroad (new app)
-- ---------------------------------------------------------------------------
select nour_test.login('a1000000-0000-0000-0000-000000000002');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Dakar', p_legal_status => 'other', p_rna => null,
    p_siren => null, p_country_code => 'SN', p_language => 'fr', p_registration_number => '  ')$$,
  'P0001', 'invalid_registration_number', 'abroad: registration number required');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Dakar', p_legal_status => 'other', p_rna => null,
    p_siren => null, p_country_code => 'SN', p_language => 'fr', p_registration_number => '<script>')$$,
  'P0001', 'invalid_registration_number', 'abroad: unexpected characters refused');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Dakar', p_legal_status => 'other', p_rna => null,
    p_siren => null, p_country_code => 'SN', p_language => 'fr', p_registration_number => 'A-1')$$,
  'P0001', 'invalid_registration_number', 'abroad: fewer than 3 letters or digits refused');
select throws_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Dakar', p_legal_status => 'other', p_rna => null,
    p_siren => null, p_country_code => 'SN', p_language => 'fr', p_registration_number => repeat('1', 51))$$,
  'P0001', 'invalid_registration_number', 'abroad: more than 50 characters refused');

-- Forged French fields are ignored abroad.
select nour_test.remember('dakar', public.fn_register_mosque(
  p_legal_name => 'Mosquée de Dakar', p_legal_status => 'association_1901', p_rna => 'W751123456',
  p_siren => '123456782', p_country_code => 'SN', p_language => 'fr',
  p_registration_number => ' RC/DKR  2019.B-123 '));
select nour_test.logout();

select is((select siren from public.mosques where id = nour_test.recall('dakar')), null, 'abroad: no SIREN stored');
select is((select rna from public.mosques where id = nour_test.recall('dakar')), null, 'abroad: no RNA stored');
select is((select legal_status::text from public.mosques where id = nour_test.recall('dakar')), 'other', 'abroad: legal status forced to other');
select is((select legal_registrations from public.mosques where id = nour_test.recall('dakar')),
  '{"registration_number":"RC/DKR 2019.B-123"}'::jsonb, 'abroad: number stored trimmed, spaces collapsed');
select is((select country_code from public.profiles where id = 'a1000000-0000-0000-0000-000000000002'), 'SN', 'abroad: profile country set');

-- ---------------------------------------------------------------------------
-- 4. Old apps: 6 named arguments, SIREN field always filled
-- ---------------------------------------------------------------------------
select nour_test.login('a1000000-0000-0000-0000-000000000003');
select nour_test.remember('dakar_old', public.fn_register_mosque(
  p_legal_name => 'Mosquée Dakar Plateau', p_legal_status => 'other', p_rna => null,
  p_siren => '987654321', p_country_code => 'SN', p_language => 'fr'));
select nour_test.logout();
select is((select siren from public.mosques where id = nour_test.recall('dakar_old')), null,
  'old app abroad: SIREN column stays empty (no unique-index squatting)');
select is((select legal_registrations ->> 'registration_number' from public.mosques where id = nour_test.recall('dakar_old')),
  '987654321', 'old app abroad: typed value kept as the registration number');

select nour_test.login('a1000000-0000-0000-0000-000000000004');
select lives_ok($$select public.fn_register_mosque(
    p_legal_name => 'Mosquée de Lyon', p_legal_status => 'other', p_rna => '',
    p_siren => '732829320', p_country_code => 'FR', p_language => 'fr')$$,
  'old app in France: unchanged call still registers');
select nour_test.logout();

-- ---------------------------------------------------------------------------
-- 5. Same-country duplicate warning in the admin list
-- ---------------------------------------------------------------------------
select nour_test.login('a1000000-0000-0000-0000-000000000005');
select nour_test.remember('dakar_twin', public.fn_register_mosque(
  p_legal_name => 'Mosquée Dakar bis', p_legal_status => 'other', p_rna => null,
  p_siren => null, p_country_code => 'SN', p_language => 'fr', p_registration_number => 'rc dkr 2019 b 123'));
select nour_test.logout();
select nour_test.login('a1000000-0000-0000-0000-000000000006');
select nour_test.remember('abidjan', public.fn_register_mosque(
  p_legal_name => 'Mosquée Abidjan', p_legal_status => 'other', p_rna => null,
  p_siren => null, p_country_code => 'CI', p_language => 'fr', p_registration_number => 'RC/DKR 2019.B-123'));
select throws_ok($$select * from public.fn_admin_mosque_requests(null)$$,
  'P0001', 'forbidden', 'non-admin cannot list requests');
select nour_test.logout();

select nour_test.login('a1000000-0000-0000-0000-00000000000e');
select is((select duplicate_registration from public.fn_admin_mosque_requests(null) r where r.id = nour_test.recall('dakar')),
  true, 'same number, same country (case and punctuation ignored): flagged');
select is((select duplicate_registration from public.fn_admin_mosque_requests(null) r where r.id = nour_test.recall('abidjan')),
  false, 'same number in another country: not flagged');
select is((select registration_number from public.fn_admin_mosque_requests(null) r where r.id = nour_test.recall('dakar')),
  'RC/DKR 2019.B-123', 'admin list exposes the registration number');
select is((select duplicate_registration from public.fn_admin_mosque_requests(null) r where r.id = nour_test.recall('paris')),
  false, 'French mosque: no registration-number warning');
select is((select duplicate_siren from public.fn_admin_mosque_requests(null) r where r.id = nour_test.recall('paris')),
  false, 'duplicate_siren column still returned for old admin builds');
-- Approve Dakar (mosque admins can only edit an approved mosque).
update public.mosques set status = 'approved' where id = nour_test.recall('dakar');
select nour_test.logout();

-- ---------------------------------------------------------------------------
-- 6. country_code is protected
-- ---------------------------------------------------------------------------
select nour_test.login('a1000000-0000-0000-0000-000000000002');
select throws_ok(format($$update public.mosques set country_code = 'FR' where id = %s$$, nour_test.recall('dakar')),
  'P0001', 'column protected', 'mosque admin cannot change the country');
select throws_ok(format($$update public.mosques set legal_registrations = '{}' where id = %s$$, nour_test.recall('dakar')),
  'P0001', 'column protected', 'mosque admin cannot change the registration number');
select lives_ok(format($$update public.mosques set description = 'Bienvenue' where id = %s$$, nour_test.recall('dakar')),
  'mosque admin can still edit the profile');
select nour_test.logout();

-- ---------------------------------------------------------------------------
-- 7. Grants
-- ---------------------------------------------------------------------------
select ok(not has_function_privilege('anon',
  'public.fn_register_mosque(text, public.mosque_legal_status, text, text, text, text, text)', 'execute'),
  'anon cannot register a mosque');
select ok(not has_function_privilege('anon', 'public.fn_admin_mosque_requests(public.mosque_status)', 'execute'),
  'anon cannot list mosque requests');
select ok(not has_function_privilege('authenticated', 'public.fn_is_valid_siren(text)', 'execute'),
  'SIREN helper is internal');

select * from finish();
rollback;
