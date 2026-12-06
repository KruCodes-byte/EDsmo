const ALLOWED_PROTOCOLS = new Set(['https:', 'http:']);

function parseUrl(value) {
  try {
    const url = new URL(String(value || '').trim());
    return ALLOWED_PROTOCOLS.has(url.protocol) ? url : null;
  } catch {
    return null;
  }
}

function providerFor(url) {
  const host = url.hostname.toLowerCase().replace(/^www\./, '');
  if (host === 'facebook.com' || host.endsWith('.facebook.com') || host === 'fb.watch') return 'Facebook';
  if (host === 'instagram.com' || host.endsWith('.instagram.com')) return 'Instagram';
  if (host === 'tiktok.com' || host.endsWith('.tiktok.com')) return 'TikTok';
  if (host === 'youtu.be' || host === 'youtube.com' || host.endsWith('.youtube.com')) return 'YouTube';
  return '';
}

function youtubeId(url) {
  const host = url.hostname.toLowerCase().replace(/^www\./, '');
  if (host === 'youtu.be') return url.pathname.split('/').filter(Boolean)[0] || '';
  if (url.pathname === '/watch') return url.searchParams.get('v') || '';
  return url.pathname.match(/^\/(?:shorts|embed|live)\/([\w-]+)/)?.[1] || '';
}

function videoEmbed(provider, url) {
  if (provider === 'YouTube') {
    const id = youtubeId(url);
    return id ? `https://www.youtube-nocookie.com/embed/${encodeURIComponent(id)}?autoplay=1&mute=1&playsinline=1&rel=0` : '';
  }
  if (provider === 'TikTok') {
    const id = url.pathname.match(/\/video\/(\d+)/)?.[1] || url.pathname.match(/^\/player\/v1\/(\d+)/)?.[1];
    return id ? `https://www.tiktok.com/player/v1/${id}?autoplay=1&controls=1&play_button=1&volume_control=1&fullscreen_button=1` : '';
  }
  if (provider === 'Instagram') {
    const match = url.pathname.match(/^\/(reel|reels|p|tv)\/([\w-]+)/);
    return match ? `https://www.instagram.com/${match[1]}/${encodeURIComponent(match[2])}/embed/?autoplay=1` : '';
  }
  if (provider === 'Facebook') {
    const isVideo = /\/(?:watch|videos?|reel|reels)\//i.test(url.pathname) || url.hostname.toLowerCase() === 'fb.watch';
    const endpoint = isVideo ? 'video' : 'post';
    const width = Math.max(220, Math.min(500, window.innerWidth - 56));
    const params = new URLSearchParams({ href: url.href, show_text: isVideo ? 'false' : 'true', width: String(width) });
    if (isVideo) params.set('autoplay', '1');
    return `https://www.facebook.com/plugins/${endpoint}.php?${params}`;
  }
  return '';
}

export function makeSocialEmbed(value, title = 'วิดีโอจากโซเชียล') {
  const url = parseUrl(value);
  if (!url) return null;
  const provider = providerFor(url);
  if (!provider) return null;
  const source = videoEmbed(provider, url);
  if (!source) return null;

  const frame = document.createElement('iframe');
  // Keep the player unloaded while the dialog is still closed. Starting the
  // cross-origin player before it becomes visible can cause Safari to wait
  // for a click even when autoplay is enabled.
  frame.dataset.src = source;
  frame.title = `${provider}: ${title}`;
  // These embeds are created only after the user opens the detail dialog, so
  // eagerly loading the player avoids Safari waiting for an extra tap.
  frame.loading = 'eager';
  frame.allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen; web-share';
  frame.allowFullscreen = true;
  frame.referrerPolicy = 'strict-origin-when-cross-origin';
  frame.setAttribute('playsinline', '');
  const wrapper = document.createElement('div');
  wrapper.className = 'social-video-frame';
  wrapper.dataset.provider = provider.toLowerCase();
  wrapper.dataset.type = provider === 'Facebook' && !/\/(?:watch|videos?|reel|reels)\//i.test(url.pathname) && url.hostname.toLowerCase() !== 'fb.watch' ? 'post' : 'video';
  wrapper.append(frame);
  return { provider, url: url.href, element: wrapper };
}

export function activateSocialEmbed(root) {
  requestAnimationFrame(() => {
    root?.querySelectorAll('iframe[data-src]').forEach(frame => {
      frame.src = frame.dataset.src;
      delete frame.dataset.src;
    });
  });
}
