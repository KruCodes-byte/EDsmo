const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, POST, DELETE, OPTIONS",
};
const PRIMARY_ADMIN_EMAIL = "edsmotsuweb@gmail.com";

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function keys() {
  const secretKeys = Deno.env.get("SUPABASE_SECRET_KEYS");
  const publishableKeys = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
  return {
    service: secretKeys ? JSON.parse(secretKeys).default : Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
    publishable: publishableKeys ? JSON.parse(publishableKeys).default : Deno.env.get("SUPABASE_ANON_KEY"),
  };
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "GET" && request.method !== "POST" && request.method !== "DELETE") return json({ error: "Method not allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const { service, publishable } = keys();
  const authorization = request.headers.get("Authorization") || "";
  const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!supabaseUrl || !service || !publishable) return json({ error: "ระบบจัดการบัญชียังตั้งค่าไม่ครบ" }, 500);
  if (!token) return json({ error: "กรุณาเข้าสู่ระบบผู้ดูแลก่อน" }, 401);

  try {
    const authResponse = await fetch(`${supabaseUrl}/auth/v1/user`, {
      headers: { apikey: publishable, Authorization: `Bearer ${token}` },
    });
    if (!authResponse.ok) return json({ error: "เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่" }, 401);
    const caller = await authResponse.json();
    const adminResponse = await fetch(`${supabaseUrl}/rest/v1/site_admins?select=user_id,username,created_at,is_primary&order=created_at.asc,user_id.asc`, {
      headers: { apikey: service, Authorization: `Bearer ${service}` },
    });
    if (!adminResponse.ok) {
      console.error("Admin list request failed", adminResponse.status, await adminResponse.text());
      return json({ error: `อ่านรายชื่อผู้ดูแลไม่ได้ (HTTP ${adminResponse.status})` }, 502);
    }
    const admins = await adminResponse.json();
    if (!admins.some((admin: { user_id: string }) => admin.user_id === caller.id)) {
      return json({ error: "บัญชีนี้ไม่มีสิทธิ์จัดการผู้ดูแล" }, 403);
    }

    if (request.method === "DELETE") {
      let body: Record<string, unknown>;
      try {
        body = await request.json();
      } catch {
        return json({ error: "ข้อมูลบัญชีไม่ถูกต้อง" }, 400);
      }
      const userId = typeof body.user_id === "string" ? body.user_id : "";
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
        return json({ error: "ไม่พบบัญชีผู้ดูแลที่เลือก" }, 400);
      }
      const targetAdmin = admins.find((admin: { user_id: string }) => admin.user_id === userId);
      if (!targetAdmin) {
        return json({ error: "ไม่พบบัญชีผู้ดูแลที่เลือก" }, 404);
      }
      if (targetAdmin.is_primary) return json({ error: "ไม่สามารถลบบัญชีแอดมินหลักได้" }, 403);
      const deleteResponse = await fetch(`${supabaseUrl}/auth/v1/admin/users/${userId}`, {
        method: "DELETE",
        headers: { apikey: service, Authorization: `Bearer ${service}` },
      });
      if (!deleteResponse.ok) {
        console.error("Admin account deletion failed", deleteResponse.status, await deleteResponse.text());
        return json({ error: "ลบบัญชีไม่สำเร็จ กรุณาลองใหม่" }, 502);
      }
      return json({ success: true, user_id: userId });
    }

    if (request.method === "GET") {
      const authUsersResponse = await fetch(`${supabaseUrl}/auth/v1/admin/users?page=1&per_page=1000`, {
        headers: { apikey: service, Authorization: `Bearer ${service}` },
      });
      if (!authUsersResponse.ok) return json({ error: "อ่านข้อมูลอีเมลบัญชีไม่ได้" }, 502);
      const authUsers = await authUsersResponse.json();
      const userById = new Map((authUsers.users || []).map((user: { id: string; email?: string }) => [user.id, user.email || ""]));
      const listedAdmins = admins.map((admin: { user_id: string; username: string | null; created_at: string; is_primary?: boolean }) => ({
        ...admin,
        email: userById.get(admin.user_id) || "",
        is_primary: Boolean(admin.is_primary) || String(userById.get(admin.user_id) || "").toLowerCase() === PRIMARY_ADMIN_EMAIL,
      }));
      return json({ admins: listedAdmins, limit: 4 });
    }

    let body: Record<string, unknown>;
    try {
      body = await request.json();
    } catch {
      return json({ error: "ข้อมูลบัญชีไม่ถูกต้อง" }, 400);
    }
    const username = typeof body.username === "string" ? body.username.trim() : "";
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const password = typeof body.password === "string" ? body.password : "";
    if (!/^[a-zA-Z0-9._-]{3,40}$/.test(username)) {
      return json({ error: "ชื่อผู้ใช้ต้องยาว 3–40 ตัว และใช้ a-z, 0-9, จุด, ขีด หรือขีดล่าง" }, 400);
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) return json({ error: "กรุณากรอกอีเมลให้ถูกต้อง" }, 400);
    if (password.length < 10 || password.length > 128) return json({ error: "รหัสผ่านต้องมี 10–128 ตัวอักษร" }, 400);
    if (admins.length >= 4) return json({ error: "จำนวนผู้ดูแลระบบครบ 4 บัญชีแล้ว" }, 409);
    if (admins.some((admin: { username: string | null }) => admin.username?.toLowerCase() === username.toLowerCase())) {
      return json({ error: "ชื่อผู้ใช้นี้ถูกใช้แล้ว" }, 409);
    }

    const createAuthResponse = await fetch(`${supabaseUrl}/auth/v1/admin/users`, {
      method: "POST",
      headers: { apikey: service, Authorization: `Bearer ${service}`, "Content-Type": "application/json" },
      body: JSON.stringify({ email, password, email_confirm: true }),
    });
    const createdAuth = await createAuthResponse.json().catch(() => ({}));
    if (!createAuthResponse.ok || !createdAuth.id) {
      const detail = String(createdAuth.msg || createdAuth.message || createdAuth.error_description || "");
      return json({ error: /already|registered|exists/i.test(detail) ? "อีเมลนี้มีบัญชีอยู่แล้ว" : "สร้างบัญชีไม่สำเร็จ ตรวจสอบอีเมลและรหัสผ่านอีกครั้ง" }, 400);
    }

    const insertResponse = await fetch(`${supabaseUrl}/rest/v1/site_admins`, {
      method: "POST",
      headers: { apikey: service, Authorization: `Bearer ${service}`, "Content-Type": "application/json", Prefer: "return=minimal" },
      body: JSON.stringify({ user_id: createdAuth.id, username }),
    });
    if (!insertResponse.ok) {
      await fetch(`${supabaseUrl}/auth/v1/admin/users/${createdAuth.id}`, {
        method: "DELETE",
        headers: { apikey: service, Authorization: `Bearer ${service}` },
      });
      const detail = await insertResponse.text();
      return json({ error: /จำนวนผู้ดูแลระบบเต็ม|site_admins_limit_four/i.test(detail) ? "จำนวนผู้ดูแลระบบครบ 4 บัญชีแล้ว" : /duplicate key|site_admins_username_ci_idx/i.test(detail) ? "ชื่อผู้ใช้นี้ถูกใช้แล้ว" : "บันทึกสิทธิ์ผู้ดูแลไม่สำเร็จ" }, 409);
    }

    return json({ success: true, admin: { user_id: createdAuth.id, username, email, created_at: new Date().toISOString() } }, 201);
  } catch (error) {
    console.error("Admin user management failed", error);
    return json({ error: "เชื่อมต่อระบบจัดการบัญชีไม่สำเร็จ กรุณาลองใหม่" }, 502);
  }
});
