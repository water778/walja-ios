const { createClient } = require('@supabase/supabase-js');
const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_ANON_KEY;
const supabase = createClient(url, key, { realtime: { transport: require('ws') } });

async function createOrSignIn(email, password) {
  const { data, error } = await supabase.auth.signUp({ email, password });
  if (error && error.message.includes('already')) {
    const signIn = await supabase.auth.signInWithPassword({ email, password });
    return signIn;
  }
  return { data, error };
}

(async () => {
  const a = await createOrSignIn('testa@example.com', 'TestPass123!');
  console.log('User A:', a.error ? a.error.message : 'OK id=' + a.data?.user?.id);
  const b = await createOrSignIn('testb@example.com', 'TestPass123!');
  console.log('User B:', b.error ? b.error.message : 'OK id=' + b.data?.user?.id);
})();
