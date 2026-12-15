-- Walja Migration v6: Force resource_uuid, reject inactive resources
-- Minimal incremental fix. Preserves all previous gains.
-- Run on walja-test first.

-- ============================================
-- 1. Require resource_uuid on new bookings
-- ============================================
CREATE OR REPLACE FUNCTION require_resource_uuid()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' AND NEW.resource_uuid IS NULL THEN
    RAISE EXCEPTION 'resource_uuid is required for new bookings';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_require_resource_uuid ON bookings;
CREATE TRIGGER trg_require_resource_uuid
  BEFORE INSERT ON bookings
  FOR EACH ROW EXECUTE FUNCTION require_resource_uuid();

REVOKE ALL ON FUNCTION require_resource_uuid() FROM PUBLIC;
REVOKE ALL ON FUNCTION require_resource_uuid() FROM anon;
REVOKE ALL ON FUNCTION require_resource_uuid() FROM authenticated;

-- ============================================
-- 2. Reject inactive resources
-- ============================================
CREATE OR REPLACE FUNCTION check_resource_active()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_active BOOLEAN;
BEGIN
  IF NEW.resource_uuid IS NOT NULL THEN
    SELECT active INTO v_active FROM resources WHERE id = NEW.resource_uuid;
    IF v_active IS NULL THEN
      RAISE EXCEPTION 'Resource not found';
    END IF;
    IF v_active = false THEN
      RAISE EXCEPTION 'Resource is inactive';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_resource_active ON bookings;
CREATE TRIGGER trg_check_resource_active
  BEFORE INSERT OR UPDATE ON bookings
  FOR EACH ROW EXECUTE FUNCTION check_resource_active();

REVOKE ALL ON FUNCTION check_resource_active() FROM PUBLIC;
REVOKE ALL ON FUNCTION check_resource_active() FROM anon;
REVOKE ALL ON FUNCTION check_resource_active() FROM authenticated;

-- ============================================
-- 3. Strengthen unique constraint on resource_uuid
-- ============================================
-- Already exists from v4, but ensure it's there
DROP INDEX IF EXISTS idx_booking_resource_uuid_conflict;
CREATE UNIQUE INDEX IF NOT EXISTS idx_booking_resource_uuid_conflict
  ON bookings (resource_uuid, date, time_slot)
  WHERE status IN ('pending', 'confirmed') AND resource_uuid IS NOT NULL;

-- ============================================
-- 4. Grant service_role execute on new functions
-- ============================================
GRANT EXECUTE ON FUNCTION require_resource_uuid() TO service_role;
GRANT EXECUTE ON FUNCTION check_resource_active() TO service_role;

-- ============================================
-- DONE
-- ============================================
SELECT 'Migration v6 complete' AS status;
