/* blood-mp landing page — vanilla JS, no dependencies, no network requests. */
(() => {
  'use strict';

  const root = document.documentElement;
  const THEME_KEY = 'blood-mp-theme';
  const live = document.getElementById('live-region');

  /* ---------------- Live announcements ---------------- */
  const announce = (message) => {
    if (!live) return;
    live.textContent = '';
    window.setTimeout(() => { live.textContent = message; }, 40);
  };

  /* ---------------- Theme (dark ink / light bone) ---------------- */
  const themeMeta = document.querySelector('meta[name="theme-color"]');
  const themeToggle = document.querySelector('[data-theme-toggle]');

  const applyTheme = (theme, persist) => {
    const next = theme === 'light' ? 'light' : 'dark';
    root.setAttribute('data-theme', next);
    if (themeMeta) themeMeta.setAttribute('content', next === 'light' ? '#f4f0e8' : '#0b0d11');
    if (themeToggle) {
      const label = next === 'light' ? 'Switch to dark theme' : 'Switch to light theme';
      themeToggle.setAttribute('aria-label', label);
      themeToggle.setAttribute('title', label);
    }
    if (persist) {
      try { localStorage.setItem(THEME_KEY, next); } catch (e) { /* storage unavailable */ }
    }
  };

  applyTheme(root.getAttribute('data-theme'), false);

  if (themeToggle) {
    themeToggle.addEventListener('click', () => {
      applyTheme(root.getAttribute('data-theme') === 'light' ? 'dark' : 'light', true);
    });
  }

  if (window.matchMedia) {
    const media = window.matchMedia('(prefers-color-scheme: light)');
    const onChange = (event) => {
      let stored = null;
      try { stored = localStorage.getItem(THEME_KEY); } catch (e) { /* ignore */ }
      if (!stored) applyTheme(event.matches ? 'light' : 'dark', false);
    };
    if (media.addEventListener) media.addEventListener('change', onChange);
  }

  /* ---------------- Mobile navigation ---------------- */
  const mobileMenus = Array.from(document.querySelectorAll('.nav-mobile'));
  mobileMenus.forEach((menu) => {
    menu.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => { menu.open = false; });
    });
    menu.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && menu.open) {
        menu.open = false;
        const summary = menu.querySelector('summary');
        if (summary) summary.focus();
      }
    });
  });
  if (mobileMenus.length) {
    document.addEventListener('click', (event) => {
      mobileMenus.forEach((menu) => {
        if (menu.open && !menu.contains(event.target)) menu.open = false;
      });
    });
  }

  /* ---------------- Copy-to-clipboard ---------------- */
  const legacyCopy = (text) => {
    const area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.top = '-2000px';
    area.style.left = '0';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    document.body.removeChild(area);
    return ok;
  };

  const copyText = (text) => {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text).then(
        () => true,
        () => legacyCopy(text)
      );
    }
    return Promise.resolve(legacyCopy(text));
  };

  document.querySelectorAll('[data-copy]').forEach((button) => {
    const label = button.querySelector('[data-copy-label]');
    const original = label ? label.textContent : button.textContent;
    const originalAria = button.getAttribute('aria-label');
    const timers = { revert: null };

    button.addEventListener('click', () => {
      const selector = button.getAttribute('data-copy');
      const source = selector ? document.querySelector(selector) : null;
      const text = source ? source.textContent.replace(/\s+$/, '') : '';
      if (!text) return;

      copyText(text).then((ok) => {
        if (timers.revert) window.clearTimeout(timers.revert);
        button.classList.toggle('is-copied', ok);
        button.setAttribute('data-state', ok ? 'copied' : 'failed');
        if (label) label.textContent = ok ? 'Copied' : 'Copy failed';
        if (originalAria) {
          const what = originalAria.replace(/^Copy\s+/i, '');
          button.setAttribute('aria-label', ok ? 'Copied: ' + what : 'Copy failed: ' + what);
        }
        announce(ok
          ? (button.getAttribute('data-copy-announce') || 'Copied to clipboard')
          : 'Could not copy automatically. Select the command and copy it manually.');
        timers.revert = window.setTimeout(() => {
          button.classList.remove('is-copied');
          button.removeAttribute('data-state');
          if (label) label.textContent = original;
          if (originalAria) button.setAttribute('aria-label', originalAria);
        }, ok ? 2000 : 2600);
      });
    });
  });

  /* ---------------- Install tabs ---------------- */
  document.querySelectorAll('[data-tabs]').forEach((wrap) => {
    const tabs = Array.from(wrap.querySelectorAll('[role="tab"]'));
    if (!tabs.length) return;
    const panels = tabs.map((tab) => document.getElementById(tab.getAttribute('aria-controls')));

    const select = (index, moveFocus) => {
      tabs.forEach((tab, i) => {
        const on = i === index;
        tab.setAttribute('aria-selected', on ? 'true' : 'false');
        tab.tabIndex = on ? 0 : -1;
        if (panels[i]) panels[i].hidden = !on;
      });
      if (moveFocus) tabs[index].focus();
    };

    tabs.forEach((tab, i) => {
      tab.addEventListener('click', () => select(i, false));
      tab.addEventListener('keydown', (event) => {
        let next = null;
        if (event.key === 'ArrowRight' || event.key === 'ArrowDown') next = (i + 1) % tabs.length;
        else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') next = (i - 1 + tabs.length) % tabs.length;
        else if (event.key === 'Home') next = 0;
        else if (event.key === 'End') next = tabs.length - 1;
        if (next !== null) {
          event.preventDefault();
          select(next, true);
        }
      });
    });

    const initial = Math.max(0, tabs.findIndex((tab) => tab.getAttribute('aria-selected') === 'true'));
    select(initial, false);
    wrap.classList.add('is-ready');
  });

  /* ---------------- Screenshot frames: real image over CSS preview ---------------- */
  const shots = Array.from(document.querySelectorAll('[data-shot]'));

  shots.forEach((shot) => {
    const img = shot.querySelector('[data-shot-img]');
    if (!img) return;

    const markLoaded = () => {
      shot.classList.remove('is-missing');
      shot.classList.add('is-loaded');
    };
    const markMissing = () => {
      shot.classList.remove('is-loaded');
      shot.classList.add('is-missing');
    };

    img.addEventListener('load', () => {
      if (img.naturalWidth > 0) markLoaded();
      else markMissing();
    });
    img.addEventListener('error', markMissing);

    if (img.complete) {
      if (img.naturalWidth > 0) markLoaded();
      else markMissing();
    }
  });

  /* ---------------- Gallery lightbox ---------------- */
  const dialog = document.getElementById('lightbox');
  const triggers = Array.from(document.querySelectorAll('[data-lightbox]'));

  if (dialog && triggers.length && typeof dialog.showModal === 'function') {
    const stage = document.getElementById('lightbox-stage');
    const caption = document.getElementById('lightbox-caption');
    const desc = document.getElementById('lightbox-desc');
    const count = document.getElementById('lightbox-count');
    const closeBtn = dialog.querySelector('[data-lightbox-close]');
    const prevBtn = dialog.querySelector('[data-lightbox-prev]');
    const nextBtn = dialog.querySelector('[data-lightbox-next]');
    let index = 0;
    let returnFocus = null;

    const render = (nextIndex) => {
      index = (nextIndex + triggers.length) % triggers.length;
      const trigger = triggers[index];
      const item = trigger.closest('.gallery-item');
      const shot = item ? item.querySelector('[data-shot]') : null;
      const img = shot ? shot.querySelector('[data-shot-img]') : null;
      const titleEl = item ? item.querySelector('.gallery-cap h3') : null;
      const descEl = item ? item.querySelector('.gallery-cap p') : null;
      const title = titleEl ? titleEl.textContent.trim() : 'Screenshot';
      const description = descEl ? descEl.textContent.trim() : '';

      const frame = document.createElement('div');
      frame.className = 'shot shot--lightbox';

      if (shot && shot.classList.contains('is-loaded') && img) {
        const big = document.createElement('img');
        big.className = 'shot-img shot-img--static';
        big.src = img.getAttribute('src');
        big.alt = title + ' — blood-mp screenshot';
        big.width = 1600;
        big.height = 1000;
        frame.appendChild(big);
      } else {
        const fallback = shot ? shot.querySelector('.shot-fallback') : null;
        if (fallback) frame.appendChild(fallback.cloneNode(true));
      }

      stage.replaceChildren(frame);
      if (caption) caption.textContent = title;
      if (desc) desc.textContent = description;
      if (count) count.textContent = (index + 1) + ' / ' + triggers.length;

      const current = triggers[index];
      if (current && current.getAttribute('href')) {
        const label = current.getAttribute('aria-label') || 'screenshot';
        if (img && shot && shot.classList.contains('is-loaded') && img.complete && img.naturalWidth > 0) {
          frame.querySelector('img').alt = label.replace(/^Enlarge screenshot:\s*/i, '') + ' — blood-mp screenshot';
        }
      }
    };

    const open = (nextIndex, trigger) => {
      returnFocus = trigger || null;
      render(nextIndex);
      dialog.showModal();
      root.classList.add('lightbox-open');
    };

    const close = () => {
      if (dialog.open) dialog.close();
    };

    triggers.forEach((trigger, i) => {
      trigger.addEventListener('click', (event) => {
        if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
        event.preventDefault();
        open(i, trigger);
      });
    });

    if (closeBtn) closeBtn.addEventListener('click', close);
    if (prevBtn) prevBtn.addEventListener('click', () => render(index - 1));
    if (nextBtn) nextBtn.addEventListener('click', () => render(index + 1));

    dialog.addEventListener('keydown', (event) => {
      if (event.key === 'ArrowLeft') { event.preventDefault(); render(index - 1); }
      else if (event.key === 'ArrowRight') { event.preventDefault(); render(index + 1); }
    });

    dialog.addEventListener('click', (event) => {
      if (event.target === dialog) close();
    });

    dialog.addEventListener('close', () => {
      root.classList.remove('lightbox-open');
      stage.replaceChildren();
      if (returnFocus && typeof returnFocus.focus === 'function') returnFocus.focus();
      returnFocus = null;
    });
  }
})();
