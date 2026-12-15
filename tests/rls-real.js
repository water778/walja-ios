// Real RLS test against walja-test (anon key only)
// Run: node tests/rls-real.js
// Requires SUPABASE_URL and SUPABASE_ANON_KEY in environment

const { createClient } = require('@supabase/supabase-js');

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_ANON_KEY;

if (!url || !key) {
  console.error('Missing SUPABASE_URL or SUPABASE_ANON_KEY');
  process.exit(1);
}

const supabase = createClient(url, key, { realtime: { transport: require('ws') } });

async function run() {
  console.log('=== Walja-test RLS Check (anon only) ===');

  // 1. Try to read beach_reports as anonymous
  const { data: anonRead, error: anonErr } = await supabase
    .from('beach_reports')
    .select('client_id')
    .limit(5);
  console.log('Anonymous read beach_reports:', anonErr ? 'BLOCKED (' + anonErr.message + ')' : 'ALLOWED rows=' + (anonRead?.length || 0));

  // 2. Try to insert as anonymous
  const testReport = {
    client_id: 'rls-test-' + Date.now(),
    beach: 'RLS Test Beach',
    answers: { chairs: 'yes' },
    user_id: null
  };
  const { error: insertErr } = await supabase
    .from('beach_reports')
    .insert(testReport);
  console.log('Anonymous insert:', insertErr ? 'BLOCKED (' + insertErr.message + ')' : 'ALLOWED (check policy)');

  // 3. Count total rows visible
  const { count, error: countErr } = await supabase
    .from('beach_reports')
    .select('*', { count: 'exact', head: true });
  console.log('Visible row count:', countErr ? 'ERROR ' + countErr.message : count);

  console.log('=== Done ===');
}

run().catch(e => { console.error(e); process.exit(1); });
