-- Walja Migration v5 Tests
-- Run inside a transaction, then ROLLBACK
-- Tests cover: resource-business match, trusted price, function privileges

BEGIN;

-- Setup
INSERT INTO businesses (id, type, name, beach, country, price, active)
VALUES 
  ('00000000-0000-0000-0000-000000000001', 'rental', 'Business A', 'Beach A', 'Test', 15.00, true),
  ('00000000-0000-0000-0000-000000000002', 'rental', 'Business B', 'Beach B', 'Test', 25.00, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO resources (id, business_id, type, name, active)
VALUES 
  ('00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000001', 'chair', 'Chair 1', true),
  ('00000000-0000-0000-0000-000000000012', '00000000-0000-0000-0000-000000000002', 'chair', 'Chair B1', true)
ON CONFLICT (id) DO NOTHING;

-- Test 1: Wrong price rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 999, CURRENT_DATE, '10:00', 'chair-1', 'Beach A', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Wrong price accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Price must match%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for price: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Wrong price rejected';
END $$;

-- Test 2: Correct price accepted
INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, beach, status)
VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '10:00', 'chair-1', 'Beach A', 'pending');
RAISE NOTICE 'TEST_PASS: Correct price accepted';

-- Test 3: Cross-business resource rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, resource_uuid, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '11:00', 'chair-x', '00000000-0000-0000-0000-000000000012', 'Beach A', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Cross-business resource accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%does not belong%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for cross-business: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Cross-business resource rejected';
END $$;

-- Test 4: Matching resource_uuid accepted
INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, resource_uuid, beach, status)
VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '11:00', 'chair-1', '00000000-0000-0000-0000-000000000011', 'Beach A', 'pending');
RAISE NOTICE 'TEST_PASS: Matching resource_uuid accepted';

-- Test 5: NULL date rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, NULL, '12:00', 'chair-1', 'Beach A', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: NULL date accepted';
  EXCEPTION WHEN not_null_violation THEN
    NULL;
  END;
  RAISE NOTICE 'TEST_PASS: NULL date rejected';
END $$;

-- Test 6: NULL business_id rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, beach, status)
    VALUES (NULL, 'chairs', 15.00, CURRENT_DATE, '12:00', 'chair-1', 'Beach A', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: NULL business_id accepted';
  EXCEPTION WHEN not_null_violation THEN
    NULL;
  END;
  RAISE NOTICE 'TEST_PASS: NULL business_id rejected';
END $$;

-- Test 7: Duplicate resource rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '10:00', 'chair-1', 'Beach A', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Duplicate accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
  RAISE NOTICE 'TEST_PASS: Duplicate rejected';
END $$;

-- Test 8: Function privileges check
DO $$
DECLARE
  v_anon_expire BOOLEAN;
  v_auth_expire BOOLEAN;
  v_anon_price BOOLEAN;
  v_auth_price BOOLEAN;
BEGIN
  SELECT has_function_privilege('anon', 'expire_pending_bookings()', 'EXECUTE') INTO v_anon_expire;
  SELECT has_function_privilege('authenticated', 'expire_pending_bookings()', 'EXECUTE') INTO v_auth_expire;
  SELECT has_function_privilege('anon', 'get_service_price(uuid)', 'EXECUTE') INTO v_anon_price;
  SELECT has_function_privilege('authenticated', 'get_service_price(uuid)', 'EXECUTE') INTO v_auth_price;
  
  IF v_anon_expire OR v_auth_expire OR v_anon_price OR v_auth_price THEN
    RAISE EXCEPTION 'TEST_FAIL: Privileges not revoked. anon_expire=%, auth_expire=%, anon_price=%, auth_price=%', 
      v_anon_expire, v_auth_expire, v_anon_price, v_auth_price;
  END IF;
  RAISE NOTICE 'TEST_PASS: Function privileges correctly revoked';
END $$;

SELECT 'All v5 tests completed' AS result;

ROLLBACK;
