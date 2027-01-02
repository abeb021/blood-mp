(() => {
  const live = document.getElementById('live-region');

  const announce = (message) => {
    if (!live) return;
    live.textContent = '';
    window.setTimeout(() => {
      live.textContent = message;
    }, 30);
  };

  const legacyCopy = (text) => {
    const area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.top = '-1000px';
    document.body.appendChild(area);
    area.select();
    let ok = false;
    try {
      ok = document.execCommand('copy');
    } catch (error) {
      ok = false;
    }
    area.remove();
    return ok;
  };

  const copyText = async (text) => {
    if (navigator.clipboard && window.isSecureContext) {
      try {
        await navigator.clipboard.writeText(text);
        return true;
      } catch (error) {
        // fall through to the legacy path
      }
    }
    return legacyCopy(text);
  };

  document.querySelectorAll('[data-copy]').forEach((button) => {
    const selector = button.getAttribute('data-copy');
    const source = selector ? document.querySelector(selector) : null;
    if (!source) return;
    const original = button.textContent;
    let timer = null;

    button.addEventListener('click', async () => {
      const text = source.textContent.replace(/\s+$/, '');
      if (!text) return;
      const ok = await copyText(text);
      button.textContent = ok ? 'copied' : 'copy failed';
      button.toggleAttribute('data-copied', ok);
      announce(ok ? 'Copied to clipboard' : 'Copy failed');
      window.clearTimeout(timer);
      timer = window.setTimeout(() => {
        button.textContent = original;
        button.removeAttribute('data-copied');
      }, 1600);
    });
  });

  document.querySelectorAll('[data-tabs]').forEach((wrapper) => {
    const tabs = Array.from(wrapper.querySelectorAll('[role="tab"]'));
    if (!tabs.length) return;
    const panels = tabs.map((tab) => document.getElementById(tab.getAttribute('aria-controls') || ''));
    const keyFor = (tab) => (tab.id || '').replace(/^tab-/, '');

    const select = (index, moveFocus, updateUrl) => {
      tabs.forEach((tab, i) => {
        const active = i === index;
        tab.setAttribute('aria-selected', active ? 'true' : 'false');
        tab.tabIndex = active ? 0 : -1;
        if (panels[i]) {
          panels[i].classList.toggle('is-active', active);
        }
      });
      if (updateUrl && tabs[index]) {
        const url = new URL(window.location.href);
        url.searchParams.set('install', keyFor(tabs[index]));
        window.history.replaceState(null, '', url);
      }
      if (moveFocus && tabs[index]) {
        tabs[index].focus();
      }
    };

    const params = new URLSearchParams(window.location.search);
    const requested = params.get('install');
    const requestedIndex = requested
      ? tabs.findIndex((tab) => keyFor(tab) === requested)
      : -1;
    const selectedIndex = Math.max(0, tabs.findIndex((tab) => tab.getAttribute('aria-selected') === 'true'));
    const initial = requestedIndex >= 0 ? requestedIndex : selectedIndex;
    select(initial, false, false);

    tabs.forEach((tab, index) => {
      tab.addEventListener('click', () => select(index, false, true));
      tab.addEventListener('keydown', (event) => {
        let next = index;
        if (event.key === 'ArrowRight' || event.key === 'ArrowDown') {
          next = (index + 1) % tabs.length;
        } else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') {
          next = (index - 1 + tabs.length) % tabs.length;
        } else if (event.key === 'Home') {
          next = 0;
        } else if (event.key === 'End') {
          next = tabs.length - 1;
        } else {
          return;
        }
        event.preventDefault();
        select(next, true, true);
      });
    });
  });

  const mobileMenu = document.querySelector('.nav-mobile');
  if (mobileMenu) {
    mobileMenu.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => {
        mobileMenu.open = false;
      });
    });
    document.addEventListener('click', (event) => {
      if (mobileMenu.open && !mobileMenu.contains(event.target)) {
        mobileMenu.open = false;
      }
    });
    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && mobileMenu.open) {
        mobileMenu.open = false;
        const summary = mobileMenu.querySelector('summary');
        if (summary) summary.focus();
      }
    });
  }

  const dialog = document.getElementById('lightbox');
  const triggers = Array.from(document.querySelectorAll('[data-lightbox]'));

  if (dialog && triggers.length && typeof dialog.showModal === 'function') {
    const image = document.getElementById('lightbox-img');
    const title = document.getElementById('lightbox-title');
    const desc = document.getElementById('lightbox-desc');
    const count = document.getElementById('lightbox-count');
    const closeButton = dialog.querySelector('[data-lightbox-close]');
    const prevButton = dialog.querySelector('[data-lightbox-prev]');
    const nextButton = dialog.querySelector('[data-lightbox-next]');
    let currentIndex = 0;
    let opener = null;

    const render = (index) => {
      currentIndex = (index + triggers.length) % triggers.length;
      const trigger = triggers[currentIndex];
      const heading = trigger.getAttribute('data-title') || 'Screenshot';
      const description = trigger.getAttribute('data-desc') || '';
      const src = trigger.getAttribute('href') || '';
      const innerImage = trigger.querySelector('img');

      image.src = src;
      image.alt = innerImage ? innerImage.alt : heading;
      title.textContent = heading;
      desc.textContent = description;
      count.textContent = `${currentIndex + 1} / ${triggers.length}`;
    };

    const open = (index, trigger) => {
      opener = trigger;
      render(index);
      dialog.showModal();
      if (closeButton) closeButton.focus();
    };

    triggers.forEach((trigger, index) => {
      trigger.addEventListener('click', (event) => {
        if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) {
          return;
        }
        event.preventDefault();
        open(index, trigger);
      });
    });

    if (closeButton) {
      closeButton.addEventListener('click', () => dialog.close());
    }
    if (prevButton) {
      prevButton.addEventListener('click', () => render(currentIndex - 1));
    }
    if (nextButton) {
      nextButton.addEventListener('click', () => render(currentIndex + 1));
    }
    dialog.addEventListener('click', (event) => {
      if (event.target === dialog) {
        dialog.close();
      }
    });
    dialog.addEventListener('keydown', (event) => {
      if (event.key === 'ArrowLeft') {
        event.preventDefault();
        render(currentIndex - 1);
      } else if (event.key === 'ArrowRight') {
        event.preventDefault();
        render(currentIndex + 1);
      }
    });
    dialog.addEventListener('close', () => {
      if (opener && typeof opener.focus === 'function') {
        opener.focus();
      }
    });
  }
})();
