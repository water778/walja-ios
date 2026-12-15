# Walja Real Testing Requirements

## Current Status
- Local simulation tests: 22/22 passing
- Zero known dependency vulnerabilities
- IndexedDB persistence, isolation, offline recovery, and lock contention covered

## Remaining for Production Readiness

### 1. Supabase RLS (Actual)
Requires:
- Isolated Supabase project (e.g. walja-test)
- Two test user accounts + anonymous
- Anon key only (no service_role in client)
- Policies verified by inserting as User A and reading as User B

### 2. Full 10,000 Report Sync Cycle
- Device writes 10k reports with unique client_ids
- Sync completes
- Server query returns exactly the same 10k client_ids
- Zero missing, zero duplicates

### 3. Memory and Performance
- Peak JS heap during 1k and 10k writes
- Sync duration and reports/second
- Currently measured locally; needs real network

### 4. Long Stability (60 minutes)
- Repeated offline/online cycles
- No memory growth
- Queue drains correctly after each reconnection

### 5. iOS and Android
- Capacitor build
- Real device or emulator
- Verify IndexedDB / local storage behavior matches web

## Next Steps
1. Provide walja-test connection details (URL + anon key) for RLS tests.
2. Add memory measurement (this commit).
3. Plan separate long-running stability job.
