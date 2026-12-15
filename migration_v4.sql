-- Walja Migration v4: Hardened bookings, resources, price protection, expiry fix
-- Idempotent. Preserves all existing data.
-- Run on walja-test first.

-- ============================================
-- 1. RESOURCES table (real bookable items)
-- ============================================
CREATE TABLE IF NOT EXISTS resources (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  business_id UUID REFERENCES businesses(id) ON DELETE CASCADE,
  type TEXT NOT NULL,          -- chair, umbrella, table, jetski, etc.
  name TEXT NOT NULL,
  active BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE resources ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view active resources" ON resources;
CREATE POLICY "Anyone can view active resources" ON resources
  FOR SELECT USING (active = true);

DROP POLICY IF EXISTS "Owners manage own resources" ON resources;
CREATE POLICY "Owners manage own resources" ON resources
  FOR ALL USING (
    EXISTS (SELECT 1 FROM businesses b WHERE b.id = resources.business_id AND b.owner_id = auth.uid())
  );

-- ============================================
-- 2. BOOKINGS: Enforce NOT NULL + link to resources
-- ============================================
-- Add resource_uuid if missing (keep old resource_id text for compatibility)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'bookings' AND column_name = 'resource_uuid'
  ) THEN
    ALTER TABLE bookings ADD COLUMN resource_uuid UUID REFERENCES resources(id);
  END IF;
END $$;

-- Backfill essential fields so we can set NOT NULL
UPDATE bookings SET business_id = '00000000-0000-0000-0000-000000000000' WHERE business_id IS NULL;
UPDATE bookings SET date = CURRENT_DATE WHERE date IS NULL;
UPDATE bookings SET status = 'pending' WHERE status IS NULL;
UPDATE bookings SET resource_id = 'default' WHERE resource_id IS NULL OR resource_id = '';

-- Enforce NOT NULL
ALTER TABLE bookings ALTER COLUMN business_id SET NOT NULL;
ALTER TABLE bookings ALTER COLUMN date SET NOT NULL;
ALTER TABLE bookings ALTER COLUMN status SET NOT NULL;
ALTER TABLE bookings ALTER COLUMN resource_id SET NOT NULL;
ALTER TABLE bookings ALTER COLUMN time_slot SET NOT NULL;
ALTER TABLE bookings ALTER COLUMN price SET NOT NULL;

-- ============================================
-- 3. Unique index (idempotent)
-- ============================================
DROP INDEX IF EXISTS idx_booking_resource_conflict;
CREATE UNIQUE INDEX IF NOT EXISTS idx_booking_resource_conflict
  ON bookings (business_id, resource_id, date, time_slot)
  WHERE status IN ('pending', 'confirmed');

-- Optional stronger index using resource_uuid when present
DROP INDEX IF EXISTS idx_booking_resource_uuid_conflict;
CREATE UNIQUE INDEX IF NOT EXISTS idx_booking_resource_uuid_conflict
  ON bookings (resource_uuid, date, time_slot)
  WHERE status IN ('pending', 'confirmed') AND resource_uuid IS NOT NULL;

-- ============================================
-- 4. Price protection trigger (fixed + search_path)
-- ============================================
CREATE OR REPLACE FUNCTION protect_booking_price()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Reject negative prices
  IF NEW.price < 0 THEN
    RAISE EXCEPTION 'Price cannot be negative';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.status NOT IN ('pending') THEN
      RAISE EXCEPTION 'New bookings must have pending status';
    END IF;
    IF NEW.payment_id IS NOT NULL THEN
      RAISE EXCEPTION 'Payment ID must be set by server only';
    END IF;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF OLD.price IS DISTINCT FROM NEW.price THEN
      RAISE EXCEPTION 'Price cannot be modified after creation';
    END IF;
    IF OLD.payment_id IS NOT NULL AND OLD.payment_id IS DISTINCT FROM NEW.payment_id THEN
      RAISE EXCEPTION 'Payment ID cannot be modified';
    END IF;
    -- Allow pending -> confirmed / cancelled / expired
    IF OLD.status = 'pending' AND NEW.status NOT IN ('pending', 'confirmed', 'cancelled', 'expired') THEN
      RAISE EXCEPTION 'Invalid status transition from pending';
    END IF;
    -- Allow confirmed -> cancelled (for refunds) but not back to pending
    IF OLD.status = 'confirmed' AND NEW.status NOT IN ('confirmed', 'cancelled') THEN
      RAISE EXCEPTION 'Invalid status transition from confirmed';
    END IF;
    IF OLD.status IN ('cancelled', 'expired') AND OLD.status IS DISTINCT FROM NEW.status THEN
      RAISE EXCEPTION 'Cannot change status from cancelled or expired';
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
-- 5. Fixed expire function (uses allowed status)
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

-- Restrict EXECUTE
REVOKE ALL ON FUNCTION expire_pending_bookings() FROM PUBLIC;
REVOKE ALL ON FUNCTION protect_booking_price() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION expire_pending_bookings() TO service_role;
GRANT EXECUTE ON FUNCTION protect_booking_price() TO service_role;

-- ============================================
-- 6. Trusted price lookup (server-side)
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
GRANT EXECUTE ON FUNCTION get_service_price(UUID) TO authenticated;

-- ============================================
-- 7. Minimal privileges
-- ============================================
REVOKE ALL ON resources FROM anon;
GRANT SELECT ON resources TO anon;

REVOKE TRUNCATE ON resources FROM authenticated;
REVOKE DELETE ON resources FROM authenticated;

-- ============================================
-- DONE
-- ============================================
SELECT 'Migration v4 complete' AS status;
