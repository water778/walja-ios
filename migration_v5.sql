-- Walja Migration v5: Root fixes for resource matching, trusted price, function privileges
-- Idempotent. Preserves all existing data. No invented IDs.
-- Run on walja-test first.

-- ============================================
-- 1. DROP old get_service_price overloads
-- ============================================
DROP FUNCTION IF EXISTS get_service_price(UUID, TEXT);
DROP FUNCTION IF EXISTS get_service_price(UUID);

-- ============================================
-- 2. Trusted price function (single version)
-- ============================================
CREATE OR REPLACE FUNCTION get_service_price(p_business_id UUID)
RETURNS DECIMAL
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_price DECIMAL;
BEGIN
  SELECT price INTO v_price FROM businesses WHERE id = p_business_id AND active = true;
  IF v_price IS NULL THEN
    RAISE EXCEPTION 'Business not found or inactive';
  END IF;
  RETURN v_price;
END;
$$ LANGUAGE plpgsql;

REVOKE ALL ON FUNCTION get_service_price(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION get_service_price(UUID) FROM anon;
REVOKE ALL ON FUNCTION get_service_price(UUID) FROM authenticated;
GRANT EXECUTE ON FUNCTION get_service_price(UUID) TO service_role;

-- ============================================
-- 3. Resource-business match check function
-- ============================================
CREATE OR REPLACE FUNCTION check_resource_business_match()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_resource_business UUID;
BEGIN
  IF NEW.resource_uuid IS NOT NULL THEN
    SELECT business_id INTO v_resource_business FROM resources WHERE id = NEW.resource_uuid;
    IF v_resource_business IS NULL THEN
      RAISE EXCEPTION 'Resource not found';
    END IF;
    IF v_resource_business IS DISTINCT FROM NEW.business_id THEN
      RAISE EXCEPTION 'Resource does not belong to this business';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_resource_business ON bookings;
CREATE TRIGGER trg_check_resource_business
  BEFORE INSERT OR UPDATE ON bookings
  FOR EACH ROW EXECUTE FUNCTION check_resource_business_match();

REVOKE ALL ON FUNCTION check_resource_business_match() FROM PUBLIC;
REVOKE ALL ON FUNCTION check_resource_business_match() FROM anon;
REVOKE ALL ON FUNCTION check_resource_business_match() FROM authenticated;

-- ============================================
-- 4. Enforce trusted price on INSERT
-- ============================================
CREATE OR REPLACE FUNCTION enforce_trusted_price()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_trusted_price DECIMAL;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_trusted_price := get_service_price(NEW.business_id);
    IF NEW.price IS DISTINCT FROM v_trusted_price THEN
      RAISE EXCEPTION 'Price must match business price. Expected: %, Got: %', v_trusted_price, NEW.price;
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_enforce_trusted_price ON bookings;
CREATE TRIGGER trg_enforce_trusted_price
  BEFORE INSERT ON bookings
  FOR EACH ROW EXECUTE FUNCTION enforce_trusted_price();

REVOKE ALL ON FUNCTION enforce_trusted_price() FROM PUBLIC;
REVOKE ALL ON FUNCTION enforce_trusted_price() FROM anon;
REVOKE ALL ON FUNCTION enforce_trusted_price() FROM authenticated;

-- ============================================
-- 5. Force resource_uuid when resource exists
-- ============================================
-- Note: We do NOT invent resource_uuid for old bookings.
-- New bookings should use resource_uuid. Old bookings keep resource_id text.

-- ============================================
-- 6. Revoke EXECUTE on all security functions from anon/authenticated
-- ============================================
REVOKE ALL ON FUNCTION expire_pending_bookings() FROM PUBLIC;
REVOKE ALL ON FUNCTION expire_pending_bookings() FROM anon;
REVOKE ALL ON FUNCTION expire_pending_bookings() FROM authenticated;

REVOKE ALL ON FUNCTION protect_booking_price() FROM PUBLIC;
REVOKE ALL ON FUNCTION protect_booking_price() FROM anon;
REVOKE ALL ON FUNCTION protect_booking_price() FROM authenticated;

-- Only service_role can call these
GRANT EXECUTE ON FUNCTION expire_pending_bookings() TO service_role;
GRANT EXECUTE ON FUNCTION protect_booking_price() TO service_role;
GRANT EXECUTE ON FUNCTION check_resource_business_match() TO service_role;
GRANT EXECUTE ON FUNCTION enforce_trusted_price() TO service_role;

-- ============================================
-- 7. Cancellation support (user can cancel own pending)
-- ============================================
CREATE OR REPLACE FUNCTION cancel_own_booking(p_booking_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE bookings
  SET status = 'cancelled'
  WHERE id = p_booking_id
    AND user_id = auth.uid()
    AND status = 'pending';
  
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;
  RETURN TRUE;
END;
$$ LANGUAGE plpgsql;

REVOKE ALL ON FUNCTION cancel_own_booking(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION cancel_own_booking(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION cancel_own_booking(UUID) TO authenticated;

-- ============================================
-- DONE
-- ============================================
SELECT 'Migration v5 complete' AS status;
