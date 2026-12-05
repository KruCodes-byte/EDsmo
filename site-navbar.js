document.querySelectorAll('.site-header .menu-toggle, .page-header .menu-toggle').forEach(button=>{
  const header=button.closest('.site-header,.page-header');
  const nav=header?.querySelector('.nav-links,.page-nav');
  if(!nav)return;
  button.addEventListener('click',()=>{
    const open=nav.classList.toggle('is-open');
    button.setAttribute('aria-expanded',String(open));
    button.setAttribute('aria-label',open?'ปิดเมนู':'เปิดเมนู');
  });
  nav.addEventListener('click',event=>{
    if(!event.target.closest('a'))return;
    nav.classList.remove('is-open');
    button.setAttribute('aria-expanded','false');
    button.setAttribute('aria-label','เปิดเมนู');
  });
  document.addEventListener('click',event=>{
    if(header.contains(event.target))return;
    nav.classList.remove('is-open');
    button.setAttribute('aria-expanded','false');
    button.setAttribute('aria-label','เปิดเมนู');
  });
});
