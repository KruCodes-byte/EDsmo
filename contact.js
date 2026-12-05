import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.118.0';

const form = document.querySelector('#contactForm');
const status = document.querySelector('#contactFormStatus');
const submit = form?.querySelector('[type="submit"]');

if (form && status) {
  const db = createClient(window.SUPABASE_CONFIG.url, window.SUPABASE_CONFIG.publishableKey);

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (!form.reportValidity()) return;

    submit.disabled = true;
    status.textContent = 'กำลังส่งข้อความ…';
    const values = new FormData(form);
    const { error } = await db.from('site_contact_messages').insert({
      name: String(values.get('name') || '').trim(),
      email: String(values.get('email') || '').trim(),
      phone: String(values.get('phone') || '').trim(),
      topic: String(values.get('topic') || '').trim(),
      message: String(values.get('message') || '').trim()
    });

    if (error) {
      status.textContent = error.code === '42P01' || error.code === 'PGRST205'
        ? 'ระบบรับข้อความยังไม่พร้อม กรุณาแจ้งผู้ดูแลให้ติดตั้งตารางข้อความติดต่อ'
        : `ส่งข้อความไม่สำเร็จ: ${error.message}`;
      submit.disabled = false;
      return;
    }

    form.reset();
    status.textContent = 'ส่งข้อความเรียบร้อยแล้ว ทีมงานจะติดต่อกลับโดยเร็ว';
    submit.disabled = false;
  });
}
