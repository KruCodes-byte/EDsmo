const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  let username = "";
  let password = "";
  try {
    const body = await request.json();
    username = typeof body.username === "string" ? body.username.trim() : "";
    password = typeof body.password === "string" ? body.password : "";
  } catch {
    return json({ error: "กรุณากรอกชื่อผู้ใช้และรหัสผ่าน" }, 400);
  }
  if (!username || !password || username.length > 80 || password.length > 256) {
    return json({ error: "กรุณากรอกชื่อผู้ใช้และรหัสผ่าน" }, 400);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const secretKeys = Deno.env.get("SUPABASE_SECRET_KEYS");
  const publishableKeys = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
  const serviceKey = secretKeys ? JSON.parse(secretKeys).default : Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const publishableKey = publishableKeys ? JSON.parse(publishableKeys).default : Deno.env.get("SUPABASE_ANON_KEY");
  if (!supabaseUrl || !serviceKey || !publishableKey) {
    console.error("Admin login function is missing Supabase secrets");
    return json({ error: "ระบบเข้าสู่ระบบยังตั้งค่าไม่ครบ" }, 500);
  }

  try {
    const lookup = await fetch(`${supabaseUrl}/rest/v1/rpc/admin_login_email`, {
      method: "POST",
      headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_username: username }),
    });
    if (!lookup.ok) {
      console.error("Admin username lookup failed", lookup.status);
      return json({ error: "ระบบตรวจสอบสิทธิ์ขัดข้อง กรุณาลองใหม่" }, 500);
    }
    const email = await lookup.json();
    if (typeof email !== "string" || !email) return json({ error: "ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง" }, 401);

    const auth = await fetch(`${supabaseUrl}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: publishableKey, "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
    if (!auth.ok) return json({ error: "ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง" }, 401);
    const session = await auth.json();
    return json({ access_token: session.access_token, refresh_token: session.refresh_token });
  } catch (error) {
    console.error("Admin login request failed", error);
    return json({ error: "เชื่อมต่อระบบเข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่" }, 502);
  }
});
