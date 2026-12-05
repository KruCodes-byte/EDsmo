(() => {
  const safeUrl = (value) => {
    try {
      const url = new URL(value, window.location.origin);
      return ['http:', 'https:'].includes(url.protocol) ? url.href : '';
    } catch {
      return '';
    }
  };

  function appendInline(parent, text) {
    const token = /!\[([^\]]*)\]\(([^)]+)\)|\[([^\]]+)\]\(([^)]+)\)|\*\*([\s\S]+?)\*\*|__([\s\S]+?)__|\*([^*\n]+)\*/g;
    let cursor = 0;
    for (const match of text.matchAll(token)) {
      const index = match.index;
      if (index > cursor) parent.append(document.createTextNode(text.slice(cursor, index)));
      if (match[1] !== undefined) {
        const src = safeUrl(match[2]);
        if (src) {
          const image = document.createElement('img');
          image.src = src;
          image.alt = match[1];
          image.loading = 'lazy';
          parent.append(image);
        } else parent.append(document.createTextNode(match[0]));
      } else if (match[3] !== undefined) {
        const href = safeUrl(match[4]);
        if (href) {
          const link = document.createElement('a');
          link.href = href;
          link.target = '_blank';
          link.rel = 'noopener noreferrer';
          link.textContent = match[3];
          parent.append(link);
        } else parent.append(document.createTextNode(match[0]));
      } else {
        const tag = match[5] !== undefined ? 'strong' : match[6] !== undefined ? 'u' : 'em';
        const element = document.createElement(tag);
        element.textContent = match[5] ?? match[6] ?? match[7];
        parent.append(element);
      }
      cursor = index + match[0].length;
    }
    if (cursor < text.length) parent.append(document.createTextNode(text.slice(cursor)));
  }

  const allowedTags = new Set(['P', 'DIV', 'BR', 'STRONG', 'B', 'EM', 'I', 'U', 'A', 'IMG', 'UL', 'OL', 'LI', 'BLOCKQUOTE']);
  function copySafeNode(parent, node) {
    if (node.nodeType === Node.TEXT_NODE) { parent.append(document.createTextNode(node.nodeValue || '')); return; }
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    if (['SCRIPT', 'STYLE', 'IFRAME', 'OBJECT', 'SVG', 'MATH'].includes(node.tagName)) return;
    if (!allowedTags.has(node.tagName)) { node.childNodes.forEach(child => copySafeNode(parent, child)); return; }
    const element = document.createElement(node.tagName.toLowerCase());
    if (node.tagName === 'A') {
      const href = safeUrl(node.getAttribute('href') || '');
      if (href) { element.href = href; element.target = '_blank'; element.rel = 'noopener noreferrer'; }
    }
    if (node.tagName === 'IMG') {
      const src = safeUrl(node.getAttribute('src') || '');
      if (!src) return;
      element.src = src;
      element.alt = node.getAttribute('alt') || '';
      element.loading = 'lazy';
    }
    node.childNodes.forEach(child => copySafeNode(element, child));
    parent.append(element);
  }
  function copySafeMarkup(parent, markup) {
    const parsed = new DOMParser().parseFromString(String(markup || ''), 'text/html');
    parsed.body.childNodes.forEach(node => copySafeNode(parent, node));
  }

  window.renderRichText = (container, value) => {
    container.replaceChildren();
    const source = String(value || '');
    if (/<\/?(?:p|div|br|strong|b|em|i|u|a|img|ul|ol|li|blockquote)\b/i.test(source)) {
      copySafeMarkup(container, source);
      return;
    }
    const lines = source.replace(/\r/g, '').split('\n');
    let paragraph = [];
    let list = null;
    const flushParagraph = () => {
      if (!paragraph.length) return;
      const node = document.createElement('p');
      paragraph.forEach((line, index) => {
        if (index) node.append(document.createElement('br'));
        appendInline(node, line);
      });
      container.append(node);
      paragraph = [];
    };
    const closeList = () => { list = null; };
    for (const line of lines) {
      const match = line.match(/^( *)(?:[-*•]|(\d+)\.)\s+(.*)$/);
      if (match) {
        flushParagraph();
        const ordered = Boolean(match[2]);
        if (!list || list.tag !== (ordered ? 'ol' : 'ul') || list.indent !== match[1].length) {
          const node = document.createElement(ordered ? 'ol' : 'ul');
          node.style.marginLeft = `${Math.min(match[1].length, 12) * 0.5}em`;
          container.append(node);
          list = { tag: ordered ? 'ol' : 'ul', indent: match[1].length, node };
        }
        const item = document.createElement('li');
        appendInline(item, match[3]);
        list.node.append(item);
      } else {
        closeList();
        if (line.trim()) paragraph.push(line);
        else flushParagraph();
      }
    }
    flushParagraph();
  };
  window.getRichTextHtml = (editor) => {
    const clean = document.createElement('div');
    editor.childNodes.forEach(node => copySafeNode(clean, node));
    return clean.innerHTML;
  };
})();
