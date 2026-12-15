-- Walja Migration v6 Tests
-- All RAISE NOTICE inside DO blocks
-- Tests: resource_uuid required, inactive rejected, privileges

BEGIN;

-- Setup
INSERT INTO businesses (id, type, name, beach, country, price, active)
VALUES ('00000000-0000-0000-0000-000000000001', 'rental', 'Test Biz', 'Test Beach', 'Test', 15.00, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO resources (id, business_id, type, name, active)
VALUES 
  ('00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000001', 'chair', 'Active Chair', true),
  ('00000000-0000-0000-0000-000000000012', '00000000-0000-0000-0000-000000000001', 'chair', 'Inactive Chair', false)
ON CONFLICT (id) DO NOTHING;

-- Test 1: Missing resource_uuid rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '10:00', 'text-only', 'Test Beach', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Missing resource_uuid accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%resource_uuid is required%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Missing resource_uuid rejected';
END $$;

-- Test 2: Inactive resource rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, resource_uuid, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '10:00', 'chair-x', '00000000-0000-0000-0000-000000000012', 'Test Beach', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Inactive resource accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%inactive%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Inactive resource rejected';
END $$;

-- Test 3: Active resource with correct price accepted
DO $$
BEGIN
  INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, resource_uuid, beach, status)
  VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '10:00', 'chair-1', '00000000-0000-0000-0000-000000000011', 'Test Beach', 'pending');
  RAISE NOTICE 'TEST_PASS: Active resource accepted';
END $$;

-- Test 4: Duplicate resource_uuid rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, resource_uuid, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 15.00, CURRENT_DATE, '10:00', 'different-text', '00000000-0000-0000-0000-000000000011', 'Test Beach', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Duplicate resource_uuid accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
  RAISE NOTICE 'TEST_PASS: Duplicate resource_uuid rejected';
END $$;

-- Test 5: Wrong price rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (business_id, service, price, date, time_slot, resource_id, resource_uuid, beach, status)
    VALUES ('00000000-0000-0000-0000-000000000001', 'chairs', 999, CURRENT_DATE, '11:00', 'chair-1', '00000000-0000-0000-0000-000000000011', 'Test Beach', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Wrong price accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Price must match%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Wrong price rejected';
END $$;

-- Test 6: Function privileges
DO $$
DECLARE
  v_anon BOOLEAN;
  v_auth BOOLEAN;
BEGIN
  SELECT has_function_privilege('anon', 'require_resource_uuid()', 'EXECUTE') INTO v_anon;
  SELECT has_function_privilege('authenticated', 'require_resource_uuid()', 'EXECUTE') INTO v_auth;
  IF v_anon OR v_auth THEN
    RAISE EXCEPTION 'TEST_FAIL: Privileges not revoked';
  END IF;
  RAISE NOTICE 'TEST_PASS: Privileges revoked';
END $$;

SELECT 'All v6 tests completed' AS result;

ROLLBACK;
