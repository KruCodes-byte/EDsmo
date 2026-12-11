# สโมสรนิสิตคณะศึกษาศาสตร์

เว็บไซต์หน้าแรกและระบบสุ่มคำสำหรับสโมสรนิสิตคณะศึกษาศาสตร์ พัฒนาด้วย HTML/CSS/JavaScript แบบ static และใช้ Supabase สำหรับข่าวสาร กิจกรรม และผลสุ่มที่แชร์

## หน้าเว็บ

- `index.html` หน้าแรกและสไลด์ส่วนหัว
- `news.html`, `about.html`, `activities.html`, `contact.html` หน้าแยกข่าวสาร เกี่ยวกับเรา กิจกรรม และติดต่อเรา
- `section-page.css`, `section-page.js` รูปแบบและการโหลดข้อมูลของหน้าเนื้อหา
- `admin.html` เข้าสู่ระบบผู้ดูแลและจัดการข่าว/กิจกรรม
- `randomizer.html` ระบบสุ่มคำเดิมและเมนูบริการนิสิต
- `results.html` รายงานผลการสุ่มที่แชร์
- `supabase-config.js` Project URL และ Publishable Key สำหรับ browser client เท่านั้น ห้ามใส่ `service_role` หรือ secret key

หน้าแอดมินอัปโหลดรูปข่าว กิจกรรม และภาพสไลด์ส่วนหัวขึ้น Supabase Storage bucket `site-media` ได้โดยตรง รองรับ PNG, JPG, WebP และ GIF ขนาดไม่เกิน 5 MB สไลด์ส่วนหัวตั้งค่ารูป ข้อความ ลิงก์ปุ่ม และเลือกภาพเริ่มต้นได้จากเมนู **ตั้งค่าระบบ** จากนั้นภาพจะหมุนอัตโนมัติบนหน้าแรก

## เปิดใช้ข่าวสาร ปฏิทิน และระบบแอดมิน

1. ใน Supabase SQL Editor รัน `supabase-student-union.sql` เพื่อสร้างตาราง `site_news`, `site_events`, `site_hero_slides`, `site_admins`, bucket `site-media`, RLS และนโยบายสิทธิ์แอดมิน หากรันไฟล์นี้ไปก่อนเพิ่มระบบอัปโหลด สไลด์หน้าแรก หรือเลือกภาพเริ่มต้น ให้รันฉบับล่าสุดซ้ำเพื่อสร้างตารางและนโยบายที่เพิ่มเข้ามา
2. สร้างบัญชีอีเมล/รหัสผ่านแอดมินใน Supabase **Authentication → Users** (เว็บไซต์ไม่มีปุ่มสมัครสมาชิกสาธารณะ)
3. ติดตั้ง Supabase CLI แล้วล็อกอินและเชื่อมโปรเจกต์ จากนั้น deploy Edge Function สำหรับล็อกอินและจัดการบัญชีแอดมิน:

   ```sh
   supabase login
   supabase link --project-ref vpuigwzulegejfacmxgp
   supabase functions deploy admin-login --no-verify-jwt
   supabase functions deploy admin-manage-users
   ```

   Edge Function ใช้ secret/service key และ publishable key ที่ Supabase เตรียมไว้ใน environment ของฟังก์ชัน ตรวจใน Supabase Dashboard → Edge Functions → Secrets ว่าคีย์ของโปรเจกต์พร้อมใช้งาน ห้ามนำ service role/secret key ไปใส่ในไฟล์เว็บ

4. เพิ่มชื่อผู้ใช้ให้แอดมินในตาราง แล้วใช้ `user_id` ของ Auth ตามเดิม:

   ```sql
   insert into public.site_admins (user_id, username)
   select id, 'ชื่อผู้ใช้'
   from auth.users where lower(email) = lower('ADMIN_EMAIL')
   on conflict (user_id) do update set username = excluded.username;
   ```

5. เปิด `admin.html` แล้วเข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่านของบัญชี Auth ที่จับคู่ไว้ ในเมนู **ข้อมูลผู้ใช้งาน** ผู้ดูแลเพิ่มบัญชีได้อีกจนมีครบ 4 บัญชี และลบบัญชีอื่นได้ ยกเว้น `edsmotsuweb@gmail.com` ซึ่งเป็นแอดมินหลัก ข่าวและกิจกรรมที่เผยแพร่จะแสดงที่ `index.html`; ฉบับร่างจะเห็นได้เฉพาะแอดมิน
6. เผยแพร่ไฟล์ HTML, `supabase-config.js` และโฟลเดอร์ `img` บน HTTPS โฮสต์ ส่วน Edge Function จะ deploy แยกไปยัง Supabase ตามขั้นตอนที่ 3

บัญชีผู้ดูแลเริ่มต้นสร้างผ่าน Supabase Auth แล้วจับคู่ใน `site_admins`; หลังจากนั้นผู้ดูแลเพิ่มบัญชีที่เหลือได้จากหน้าแอดมิน Edge Function ตรวจสิทธิ์ผู้เรียกและใช้ service key ฝั่งเซิร์ฟเวอร์ ส่วน trigger ในฐานข้อมูลจำกัดจำนวนแอดมินไว้ 4 บัญชี รหัสผ่านใหม่ถูกจัดเก็บโดย Supabase Auth เท่านั้น ไม่เก็บในตารางเว็บไซต์ บัญชี Auth ที่ไม่ได้อยู่ใน `site_admins` จะเข้าสู่หน้าแอดมินไม่ได้

## ระบบสุ่มคำ

- เพิ่มคำทีละคำ หรือนำเข้าจาก Excel `.xlsx`, `.xls` และ CSV
- สุ่มคำปกติหรือสุ่มเต็มจอ พร้อมจับเวลาเดินหน้าหรือถอยหลัง
- กำหนดชื่อรอบ ประเภทผู้เข้าประกวด และจำนวนลำดับ
- สร้างลิงก์รายงาน แชร์ผล และดูประวัติรอบ
- คลังคำและค่าตั้งค่าบันทึกในเบราว์เซอร์ ส่วนรายงานที่แชร์เก็บใน Supabase

ถ้าตั้งฐานข้อมูลสุ่มคำในโปรเจกต์ Supabase ใหม่ ให้รัน `supabase-setup.sql`, `supabase-round-history.sql`, `supabase-contestant-settings.sql`, `supabase-round-management.sql` และ `supabase-keyword-draw-user-states.sql` ตามลำดับ

หน้าระบบจับเวลาใช้ `timer.html` และบันทึกเวลาแยกใน Supabase ให้รัน `supabase-keyword-timer.sql` ฉบับล่าสุดใน SQL Editor ก่อนใช้งาน ทั้งสองชุดใช้ประเภทและหมายเลขคนเดียวกัน โดยดึงประเภท จำนวนหมายเลข และรายชื่อคนไม่มาจาก `keyword_draw_user_states` ของระบบสุ่มคำ หมายเลขจะเลื่อนไปคนถัดไปตามลำดับหลังบันทึกครบทั้งสองชุด ชุดที่ 1 ใช้จับเวลาจัดเตรียมเวทีและชุดที่ 2 ใช้จับเวลาระหว่างการแสดง กด Enter หรือ Space เพื่อเริ่ม หยุด และซ่อนแผงเวลาที่เลื่อนขึ้นจากขอบล่างได้ตามลำดับ เมื่อเปิดเต็มจอจะแสดงภาพปกอย่างเดียวจนกว่าจะเริ่มจับเวลา มีเสียงเตือนตอนเริ่ม หยุด และหมดเวลา หน้าผลแชร์ได้ด้วยลิงก์หรือ QR Code และอัปเดตเวลา/คนไม่มาแบบเรียลไทม์ ผู้ดูแลที่เข้าสู่ระบบแก้ไขรายชื่อคนไม่มาได้จากหน้าผล โดยบันทึกกลับไประบบสุ่มคำ ส่วนภาพปกเก็บในคลัง IndexedDB ของเบราว์เซอร์เดียวกับหน้าสุ่มคำ

การนำเข้าและส่งออก Excel ใช้ SheetJS จาก CDN จึงต้องเชื่อมต่ออินเทอร์เน็ต
