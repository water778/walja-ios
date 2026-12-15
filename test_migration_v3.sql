-- Walja Migration v3 Tests
-- Run inside a transaction, then ROLLBACK
-- All tests should pass

BEGIN;

-- Setup: Create test business
INSERT INTO businesses (id, type, name, beach, country, price, active)
VALUES ('00000000-0000-0000-0000-000000000001', 'rental', 'Test Chairs', 'Test Beach', 'Test', 15.00, true);

-- Test 1: Negative price rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (service, price, date, time_slot, resource_id, beach, status)
    VALUES ('chairs', -10, CURRENT_DATE, '10:00', 'chair-1', 'Test Beach', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Negative price accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%negative%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for negative price: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Negative price rejected';
END $$;

-- Test 2: Direct confirmed status rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (service, price, date, time_slot, resource_id, beach, status)
    VALUES ('chairs', 15, CURRENT_DATE, '10:00', 'chair-1', 'Test Beach', 'confirmed');
    RAISE EXCEPTION 'TEST_FAIL: Direct confirmed accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%pending%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for status: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Direct confirmed rejected';
END $$;

-- Test 3: Payment ID on insert rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (service, price, date, time_slot, resource_id, beach, status, payment_id)
    VALUES ('chairs', 15, CURRENT_DATE, '10:00', 'chair-1', 'Test Beach', 'pending', 'pi_fake');
    RAISE EXCEPTION 'TEST_FAIL: Payment ID on insert accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Payment%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for payment_id: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Payment ID on insert rejected';
END $$;

-- Test 4: Valid booking accepted
INSERT INTO bookings (service, price, date, time_slot, resource_id, beach, status)
VALUES ('chairs', 15, CURRENT_DATE, '10:00', 'chair-1', 'Test Beach', 'pending');

-- Test 5: Duplicate resource booking rejected
DO $$
BEGIN
  BEGIN
    INSERT INTO bookings (service, price, date, time_slot, resource_id, beach, status)
    VALUES ('chairs', 15, CURRENT_DATE, '10:00', 'chair-1', 'Test Beach', 'pending');
    RAISE EXCEPTION 'TEST_FAIL: Duplicate resource accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
  RAISE NOTICE 'TEST_PASS: Duplicate resource rejected';
END $$;

-- Test 6: Different resource same time accepted
INSERT INTO bookings (service, price, date, time_slot, resource_id, beach, status)
VALUES ('chairs', 15, CURRENT_DATE, '10:00', 'chair-2', 'Test Beach', 'pending');

-- Test 7: Price update rejected
DO $$
BEGIN
  BEGIN
    UPDATE bookings SET price = 999 WHERE resource_id = 'chair-1';
    RAISE EXCEPTION 'TEST_FAIL: Price update accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Price%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for price update: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Price update rejected';
END $$;

-- Test 8: Valid status transition accepted
UPDATE bookings SET status = 'confirmed' WHERE resource_id = 'chair-1';

-- Test 9: Status change from confirmed rejected
DO $$
BEGIN
  BEGIN
    UPDATE bookings SET status = 'cancelled' WHERE resource_id = 'chair-1';
    RAISE EXCEPTION 'TEST_FAIL: Status change from confirmed accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%confirmed%' THEN
      RAISE EXCEPTION 'TEST_FAIL: Wrong error for status change: %', SQLERRM;
    END IF;
  END;
  RAISE NOTICE 'TEST_PASS: Status change from confirmed rejected';
END $$;

SELECT 'All tests passed' AS result;

ROLLBACK;
