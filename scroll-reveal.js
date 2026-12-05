(() => {
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  let observer = null;
  const selector = 'main > section, main article, main .service-card, main .contact-card, main .news-card, main .page-news-card, main .past-activity-card, main .committee-card, main .result-card';
  const candidates = (root) => {
    if (!root || root.nodeType !== Node.ELEMENT_NODE) return [];
    const found = [];
    if (root.matches?.(selector)) found.push(root);
    found.push(...root.querySelectorAll(selector));
    return [...new Set(found)].filter((element) => !element.closest('dialog,[hidden]'));
  };
  const revealAll = (root = document) => {
    candidates(root).forEach((element) => {
      if (element.hasAttribute('data-scroll-reveal')) return;
      element.setAttribute('data-scroll-reveal', '');
      if (observer) observer.observe(element);
      else element.classList.add('is-visible');
    });
  };

  if (reduceMotion || !('IntersectionObserver' in window)) {
    revealAll();
    return;
  }

  observer = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (!entry.isIntersecting) return;
      entry.target.classList.add('is-visible');
      observer.unobserve(entry.target);
    });
  }, { threshold: 0.08, rootMargin: '0px 0px -7% 0px' });

  revealAll();
  const content = document.querySelector('main');
  if (content) {
    new MutationObserver((mutations) => {
      mutations.forEach((mutation) => mutation.addedNodes.forEach((node) => revealAll(node)));
    }).observe(content, { childList: true, subtree: true });
  }
})();
