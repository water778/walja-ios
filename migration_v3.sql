-- Walja Migration v3: Security hardening and booking improvements
-- Idempotent, preserves all existing data
-- Run on walja-test first

-- ============================================
-- 1. BOOKINGS: Add resource_id and constraints
-- ============================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'bookings' AND column_name = 'resource_id'
  ) THEN
    ALTER TABLE bookings ADD COLUMN resource_id TEXT;
  END IF;
END $$;

-- Make essential fields NOT NULL with defaults for existing rows
UPDATE bookings SET time_slot = 'unspecified' WHERE time_slot IS NULL;
UPDATE bookings SET resource_id = 'default' WHERE resource_id IS NULL;

ALTER TABLE bookings ALTER COLUMN time_slot SET DEFAULT 'unspecified';
ALTER TABLE bookings ALTER COLUMN resource_id SET DEFAULT 'default';
ALTER TABLE bookings ALTER COLUMN time_slot SET NOT NULL;
ALTER TABLE bookings ALTER COLUMN resource_id SET NOT NULL;

-- ============================================
-- 2. BOOKING CONFLICT: Per resource, not per business
-- ============================================
DROP INDEX IF EXISTS idx_booking_conflict;
CREATE UNIQUE INDEX idx_booking_resource_conflict 
  ON bookings (business_id, resource_id, date, time_slot) 
  WHERE status IN ('pending', 'confirmed');

-- ============================================
-- 3. PRICE PROTECTION: Enhanced trigger
-- ============================================
CREATE OR REPLACE FUNCTION protect_booking_price()
RETURNS TRIGGER 
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Prevent negative prices
  IF NEW.price < 0 THEN
    RAISE EXCEPTION 'Price cannot be negative';
  END IF;
  
  -- On INSERT: only allow pending status
  IF TG_OP = 'INSERT' THEN
    IF NEW.status NOT IN ('pending') THEN
      RAISE EXCEPTION 'New bookings must have pending status';
    END IF;
    IF NEW.payment_id IS NOT NULL THEN
      RAISE EXCEPTION 'Payment ID must be set by server only';
    END IF;
  END IF;
  
  -- On UPDATE: prevent price and payment_id changes
  IF TG_OP = 'UPDATE' THEN
    IF OLD.price IS DISTINCT FROM NEW.price THEN
      RAISE EXCEPTION 'Price cannot be modified after creation';
    END IF;
    IF OLD.payment_id IS NOT NULL AND OLD.payment_id IS DISTINCT FROM NEW.payment_id THEN
      RAISE EXCEPTION 'Payment ID cannot be modified';
    END IF;
    -- Only allow status transitions: pending -> confirmed/cancelled
    IF OLD.status = 'pending' AND NEW.status NOT IN ('pending', 'confirmed', 'cancelled') THEN
      RAISE EXCEPTION 'Invalid status transition';
    END IF;
    IF OLD.status IN ('confirmed', 'cancelled') AND OLD.status IS DISTINCT FROM NEW.status THEN
      RAISE EXCEPTION 'Cannot change status from confirmed or cancelled';
    END IF;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_protect_booking ON bookings;
CREATE TRIGGER trg_protect_booking
  BEFORE INSERT OR UPDATE ON bookings
  FOR EACH ROW EXECUTE FUNCTION protect_booking_price();

-- ============================================
-- 4. REVOKE EXCESSIVE PRIVILEGES
-- ============================================
REVOKE ALL ON businesses FROM anon;
REVOKE ALL ON bookings FROM anon;
REVOKE ALL ON beach_reports FROM anon;

GRANT SELECT ON businesses TO anon;
GRANT SELECT ON beach_reports TO anon;

REVOKE TRUNCATE ON businesses FROM authenticated;
REVOKE TRUNCATE ON bookings FROM authenticated;
REVOKE TRUNCATE ON beach_reports FROM authenticated;

REVOKE DELETE ON businesses FROM authenticated;
REVOKE DELETE ON bookings FROM authenticated;

-- ============================================
-- 5. AUTO-EXPIRE PENDING BOOKINGS (function)
-- ============================================
CREATE OR REPLACE FUNCTION expire_pending_bookings()
RETURNS void
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE bookings 
  SET status = 'expired' 
  WHERE status = 'pending' 
    AND created_at < NOW() - INTERVAL '30 minutes';
END;
$$ LANGUAGE plpgsql;

-- ============================================
-- 6. SERVER-SIDE PRICE LOOKUP (function)
-- ============================================
CREATE OR REPLACE FUNCTION get_service_price(p_business_id UUID, p_service TEXT)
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

-- ============================================
-- DONE
-- ============================================
SELECT 'Migration v3 complete' AS status;
