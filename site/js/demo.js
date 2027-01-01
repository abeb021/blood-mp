(() => {
  'use strict';

  const root = document.querySelector('[data-player-demo]');
  if (!root) return;

  const live = document.getElementById('live-region');
  const announce = (message) => {
    if (!live) return;
    live.textContent = '';
    window.setTimeout(() => {
      live.textContent = message;
    }, 30);
  };

  const STAGE_W = 1280;
  const STAGE_H = 720;
  const CLIPS = [
    {
      name: 'Harbor Fog',
      note: 'Lighthouse beam, water reflections and a lantern on the pier.',
      title: 'Harbor Fog: A Lighthouse Signal, the Lantern on the East Pier and the Long Watch Through the Night',
      cues: [],
      mp4: 'assets/demo-harbor-fog.mp4',
      webm: 'assets/demo-harbor-fog.webm',
      poster: 'assets/demo-harbor-fog-poster.webp',
    },
    {
      name: 'North Station',
      note: 'Station clock, platform lights and a signal that turns green at 0:12.',
      title: 'North Station: The Last Train, the Slow Clock and the Signal Through the Fog at the East Pier',
      cues: [],
      mp4: 'assets/demo-north-station.mp4',
      webm: 'assets/demo-north-station.webm',
      poster: 'assets/demo-north-station-poster.webp',
    },
    {
      name: 'Rain Window',
      note: 'Raindrops on glass with bokeh lights and a slow night ride.',
      title: 'Rain Window: Night Lights, Slow Droplets and the Last Train Home Through the Harbor Fog',
      cues: [],
      mp4: 'assets/demo-rain-window.mp4',
      webm: 'assets/demo-rain-window.webm',
      poster: 'assets/demo-rain-window-poster.webp',
    },
  ];
  const POSTER_TIME = 2.2;
  const DEFAULT_SUB_SIZE = 38;
  const SCALE_CONFIRM_MS = 10000;
  const THEME_NAMES = ['blood', 'clean', 'minimal', 'contrast', 'crimson'];
  const VISIBILITY_MODES = ['auto', 'always', 'never'];

  const THEMES = {
    blood: {
      bar: '14,17,22,0.92',
      panel: '20,25,32,0.96',
      tooltip: '11,14,18,0.96',
      surface: '94,111,132,0.97',
      accent: '229,56,59,1',
      text: '244,246,249,1',
      dim: '195,205,218,1',
      track: '255,255,255,0.40',
      hairline: '255,255,255,0.22',
      shadow: '0,0,0,0.45',
    },
    clean: {
      bar: '243,245,248,0.95',
      panel: '251,252,254,0.97',
      tooltip: '255,255,255,0.98',
      surface: '116,128,143,0.96',
      accent: '29,78,216,1',
      text: '16,24,40,1',
      dim: '31,41,55,1',
      track: '15,23,42,0.52',
      hairline: '15,23,42,0.22',
      shadow: '0,0,0,0.28',
    },
    minimal: {
      bar: '23,24,26,0.93',
      panel: '30,32,36,0.97',
      tooltip: '17,18,20,0.97',
      surface: '102,108,117,0.97',
      accent: '147,164,179,1',
      text: '236,238,241,1',
      dim: '185,192,200,1',
      track: '255,255,255,0.38',
      hairline: '255,255,255,0.20',
      shadow: '0,0,0,0.45',
    },
    contrast: {
      bar: '0,0,0,0.96',
      panel: '5,5,5,0.98',
      tooltip: '0,0,0,0.98',
      surface: '107,107,107,0.97',
      accent: '255,212,0,1',
      text: '255,255,255,1',
      dim: '214,214,214,1',
      track: '255,255,255,0.45',
      hairline: '255,255,255,0.34',
      shadow: '0,0,0,0.65',
    },
    crimson: {
      bar: '15,23,32,0.93',
      panel: '21,30,41,0.97',
      tooltip: '10,16,23,0.97',
      surface: '95,112,133,0.97',
      accent: '242,92,61,1',
      text: '242,245,248,1',
      dim: '183,196,211,1',
      track: '255,255,255,0.40',
      hairline: '255,255,255,0.22',
      shadow: '0,0,0,0.45',
    },
  };

  const HARBOR_CUES = [
    { start: 0.4, end: 2.9, en: 'The lighthouse sends its signal through the fog.', fr: 'Le phare envoie son signal à travers le brouillard.' },
    { start: 3.2, end: 5.8, en: 'A red buoy rocks beyond the pier.', fr: 'Une bouée rouge se balance au-delà du quai.' },
    { start: 6.1, end: 8.7, en: 'The tide is turning in the dark.', fr: "La marée tourne dans l'obscurité." },
    { start: 9.0, end: 11.6, en: 'Every window on the shore still burns.', fr: 'Chaque fenêtre de la côte brûle encore.' },
    { start: 12.0, end: 14.4, en: 'Send the signal before the fog rolls in.', fr: "Envoie le signal avant que le brouillard arrive." },
    { start: 14.8, end: 17.2, en: 'Nobody leaves the harbor without a lantern.', fr: 'Personne ne quitte le port sans lanterne.' },
    { start: 17.6, end: 19.9, en: 'Wait for my signal at the east pier.', fr: 'Attends mon signal sur le quai est.' },
  ];

  const STATION_CUES = [
    { start: 0.4, end: 2.9, en: 'The north station clock is still running slow.', fr: "L'horloge de la gare du nord retarde encore." },
    { start: 3.2, end: 5.8, en: 'A train is coming down the east track.', fr: "Un train arrive par la voie de l'est." },
    { start: 6.1, end: 8.7, en: 'The harbor glows behind the fog.', fr: 'Le port rougeoie derrière le brouillard.' },
    { start: 9.0, end: 11.6, en: 'Wait for the signal to turn green.', fr: 'Attends que le signal passe au vert.' },
    { start: 12.0, end: 14.4, en: 'Send the signal before the fog rolls in.', fr: "Envoie le signal avant que le brouillard arrive." },
    { start: 14.8, end: 17.2, en: 'Nobody leaves the station without a lantern.', fr: 'Personne ne quitte la gare sans lanterne.' },
    { start: 17.6, end: 19.9, en: 'Wait for my signal at the east pier.', fr: 'Attends mon signal sur le quai est.' },
  ];

  const RAIN_CUES = [
    { start: 0.4, end: 2.9, en: 'Rain on the glass turns every lamp into a small sun.', fr: 'La pluie sur la vitre change chaque lampe en petit soleil.' },
    { start: 3.2, end: 5.8, en: 'The last train sways between the harbor and the sea.', fr: 'Le dernier train balance entre le port et la mer.' },
    { start: 6.1, end: 8.7, en: 'Lights drift past like signals in the fog.', fr: 'Les lumières glissent comme des signaux dans le brouillard.' },
    { start: 9.0, end: 11.6, en: 'Drop by drop, the station clock slips away.', fr: "Goutte à goutte, l'horloge de la gare s'efface." },
    { start: 12.0, end: 14.4, en: 'Send the signal before the fog rolls in.', fr: "Envoie le signal avant que le brouillard arrive." },
    { start: 14.8, end: 17.2, en: 'Nobody leaves the harbor without a lantern.', fr: 'Personne ne quitte le port sans lanterne.' },
    { start: 17.6, end: 19.9, en: 'Wait for my signal at the east pier.', fr: 'Attends mon signal sur le quai est.' },
  ];

  CLIPS[0].cues = HARBOR_CUES;
  CLIPS[1].cues = STATION_CUES;
  CLIPS[2].cues = RAIN_CUES;

  const CATEGORIES = [
    { name: 'Appearance', hint: 'Theme, visibility, scale and timing' },
    { name: 'Controls', hint: 'Hide bar buttons' },
    { name: 'Subtitles', hint: 'Size, background, dual subtitles and delay' },
  ];

  const SETTINGS = [
    { key: 'ui-style', label: 'Style', kind: 'choice', cat: 0, options: THEME_NAMES },
    { key: 'ui-visibility', label: 'Visibility', kind: 'choice', cat: 0, options: VISIBILITY_MODES },
    { key: 'ui-scale', label: 'UI scale', kind: 'slider', cat: 0, min: 0.5, max: 2, step: 0.05, decimals: 2, format: (v) => v.toFixed(2) },
    { key: 'ui-hide-delay', label: 'Hide delay', kind: 'slider', cat: 0, min: 0, max: 10, step: 0.25, decimals: 2, format: (v) => `${trimFixed(v, 2)} s` },
    { key: 'ui-fade', label: 'Fade', kind: 'slider', cat: 0, min: 0, max: 1, step: 0.02, decimals: 2, format: (v) => `${trimFixed(v, 2)} s` },
    { key: 'ui-hide-previous', label: 'Hide previous', kind: 'toggle', cat: 1 },
    { key: 'ui-hide-next', label: 'Hide next', kind: 'toggle', cat: 1 },
    { key: 'ui-hide-volume', label: 'Hide volume', kind: 'toggle', cat: 1 },
    { key: 'sub-font-size', label: 'Subtitle size', kind: 'slider', cat: 2, min: 0, max: 200, step: 1, decimals: 0, format: (v) => (v < 0.5 ? 'Default' : v.toFixed(0)) },
    { key: 'sub-background', label: 'Subtitle background', kind: 'toggle', cat: 2 },
    { key: 'sub-secondary', label: 'Dual subtitles', kind: 'toggle', cat: 2 },
    { key: 'sub-delay', label: 'Subtitle delay', kind: 'slider', cat: 2, min: -10, max: 10, step: 0.1, decimals: 2, format: (v) => `${signedTrim(v, 2)} s` },
  ];

  const ICONS = {
    play: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="currentColor" d="M8 5.2v13.6L19 12z"/></svg>',
    pause: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><rect x="6.5" y="5" width="4" height="14" rx="1" fill="currentColor"/><rect x="13.5" y="5" width="4" height="14" rx="1" fill="currentColor"/></svg>',
    previous: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="currentColor" d="M7 5h2v14H7zM19 5.5v13L9.5 12z"/></svg>',
    next: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="currentColor" d="M15 5h2v14h-2zM5 5.5v13L14.5 12z"/></svg>',
    volume: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="currentColor" d="M4 9.5h3.4L12 5.6v12.8l-4.6-3.9H4z"/><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M15.3 9.2a4 4 0 0 1 0 5.6M17.9 6.8a7.5 7.5 0 0 1 0 10.4"/></svg>',
    muted: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="currentColor" d="M4 9.5h3.4L12 5.6v12.8l-4.6-3.9H4z"/><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="m15.5 9.5 5 5m0-5-5 5"/></svg>',
    playlist: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M5 7h14M5 12h14M5 17h9"/></svg>',
    settings: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M4 7h7M16 7h4M4 12h3M12 12h8M4 17h11M20 17h0"/><circle cx="13.5" cy="7" r="2.1" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="9.5" cy="12" r="2.1" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="17.5" cy="17" r="2.1" fill="none" stroke="currentColor" stroke-width="2"/></svg>',
    fullscreen: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>',
    back: '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="M19 12H5m6-6-6 6 6 6"/></svg>',
  };

  const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

  function trimFixed(value, decimals) {
    if (!Number.isFinite(value)) return '0';
    let text = value.toFixed(decimals);
    if (text.indexOf('.') >= 0) text = text.replace(/0+$/, '').replace(/\.$/, '');
    return text === '-0' ? '0' : text;
  }

  function signedTrim(value, decimals) {
    if (!Number.isFinite(value)) return '0';
    const rounded = Number(value.toFixed(decimals));
    if (Math.abs(rounded) < 1e-9) return '0';
    const body = trimFixed(Math.abs(rounded), decimals);
    return `${rounded > 0 ? '+' : '-'}${body}`;
  }

  function clock(seconds) {
    const total = Math.max(0, Math.floor(seconds + 1e-6));
    const mins = Math.floor(total / 60);
    const secs = total % 60;
    return `${mins}:${String(secs).padStart(2, '0')}`;
  }

  function escapeHtml(value) {
    return String(value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function cssRgba(parts) {
    const [r, g, b, a] = parts.split(',').map((s) => s.trim());
    return `rgba(${r}, ${g}, ${b}, ${a})`;
  }

  function rgbaFromRgb(rgb, alpha) {
    return `rgba(${rgb}, ${alpha})`;
  }

  function rgbTriplet(parts) {
    return parts
      .split(',')
      .slice(0, 3)
      .map((s) => s.trim())
      .join(', ');
  }

  function hints(items) {
    return `<div class="demo-panel-foot">${items
      .map(([key, label]) => `<span class="demo-hint"><span class="demo-kbd">${escapeHtml(key)}</span> ${escapeHtml(label)}</span>`)
      .join('')}</div>`;
  }

  // --- stage markup ---------------------------------------------------------
  root.innerHTML = `
    <div class="demo-frame" data-demo-frame>
      <div class="demo-stage" data-demo-stage tabindex="0" role="group" aria-roledescription="interactive player demo" aria-label="blood-mp controller preview. Browser recreation of the Blood controller. Click Play demo to start.">
        <video class="demo-video" data-demo-video poster="assets/demo-harbor-fog-poster.webp" preload="auto" playsinline loop><source data-demo-source="mp4" src="assets/demo-harbor-fog.mp4" type="video/mp4"><source data-demo-source="webm" src="assets/demo-harbor-fog.webm" type="video/webm"></video>
        <div class="demo-captions" data-demo-captions aria-live="off">
          <div class="demo-cap primary" data-cap="primary"><span class="cap-text"></span></div>
          <div class="demo-cap secondary" data-cap="secondary"><span class="cap-text"></span></div>
        </div>
        <button type="button" class="demo-start" data-demo-start aria-label="Play demo">
          ${ICONS.play}<span data-demo-start-label>Play demo</span>
        </button>
        <div class="demo-chrome" data-demo-chrome>
          <div class="demo-badges" data-demo-badges aria-hidden="true"></div>
          <div class="demo-bar" data-demo-bar>
            <div class="demo-seek" data-demo-seek role="slider" aria-label="Seek" aria-valuemin="0" aria-valuemax="20" aria-valuenow="0">
              <div class="demo-seek-track"></div>
              <div class="demo-seek-fill" data-seek-fill></div>
              <div class="demo-seek-knob" data-seek-knob></div>
            </div>
            <div class="demo-row">
              <button type="button" class="demo-btn" data-act="play" aria-label="Play">${ICONS.play}</button>
              <button type="button" class="demo-btn is-disabled" data-act="previous" aria-label="Previous" aria-disabled="true" title="Previous (single clip in this demo)" tabindex="-1">${ICONS.previous}</button>
              <button type="button" class="demo-btn is-disabled" data-act="next" aria-label="Next" aria-disabled="true" title="Next (single clip in this demo)" tabindex="-1">${ICONS.next}</button>
              <button type="button" class="demo-btn" data-act="mute" aria-label="Mute">${ICONS.volume}</button>
              <div class="demo-volume" data-demo-volume role="slider" aria-label="Volume" aria-valuemin="0" aria-valuemax="100" aria-valuenow="80">
                <div class="demo-vol-track"></div>
                <div class="demo-vol-fill" data-vol-fill></div>
                <div class="demo-vol-knob" data-vol-knob></div>
              </div>
              <div class="demo-title" data-demo-title title="${escapeHtml(CLIPS[0].title)}">
                <div class="demo-title-track" data-demo-title-track><span>${escapeHtml(CLIPS[0].title)}</span><span aria-hidden="true">${escapeHtml(CLIPS[0].title)}</span></div>
              </div>
              <div class="demo-time" data-demo-time>0:02 / 0:20</div>
              <button type="button" class="demo-btn" data-act="playlist" aria-label="Playlist" aria-expanded="false" title="Playlist (l)">${ICONS.playlist}</button>
              <button type="button" class="demo-btn" data-act="settings" aria-label="Settings" aria-expanded="false" title="Settings (F2)">${ICONS.settings}</button>
              <button type="button" class="demo-btn" data-act="fullscreen" aria-label="Fullscreen" title="Fullscreen (f)">${ICONS.fullscreen}</button>
            </div>
          </div>
        </div>
        <div class="demo-panel demo-settings" data-panel="settings" aria-label="Settings panel" hidden></div>
        <div class="demo-panel demo-tracks" data-panel="tracks" aria-label="Tracks panel" hidden></div>
        <div class="demo-panel demo-playlist" data-panel="playlist" aria-label="Playlist panel" hidden></div>
        <div class="demo-panel demo-study" data-panel="study" aria-label="Dialogue search panel" hidden></div>
        <div class="demo-shield" data-demo-shield hidden></div>
        <div class="demo-panel demo-confirm" data-demo-confirm role="alertdialog" aria-modal="true" aria-labelledby="demo-confirm-title" aria-describedby="demo-confirm-sub" hidden>
          <div class="demo-confirm-title" id="demo-confirm-title"></div>
          <div class="demo-confirm-sub" id="demo-confirm-sub"></div>
          <div class="demo-confirm-actions">
            <button type="button" class="demo-confirm-btn primary" data-confirm="keep">Keep</button>
            <button type="button" class="demo-confirm-btn" data-confirm="revert">Revert</button>
          </div>
        </div>
      </div>
    </div>`;

  const els = {
    frame: root.querySelector('[data-demo-frame]'),
    stage: root.querySelector('[data-demo-stage]'),
    video: root.querySelector('[data-demo-video]'),
    sourceMp4: root.querySelector('[data-demo-source="mp4"]'),
    sourceWebm: root.querySelector('[data-demo-source="webm"]'),
    captions: root.querySelector('[data-demo-captions]'),
    capPrimary: root.querySelector('[data-cap="primary"]'),
    capSecondary: root.querySelector('[data-cap="secondary"]'),
    start: root.querySelector('[data-demo-start]'),
    startLabel: root.querySelector('[data-demo-start-label]'),
    chrome: root.querySelector('[data-demo-chrome]'),
    badges: root.querySelector('[data-demo-badges]'),
    seek: root.querySelector('[data-demo-seek]'),
    seekFill: root.querySelector('[data-seek-fill]'),
    seekKnob: root.querySelector('[data-seek-knob]'),
    playBtn: root.querySelector('[data-act="play"]'),
    prevBtn: root.querySelector('[data-act="previous"]'),
    nextBtn: root.querySelector('[data-act="next"]'),
    muteBtn: root.querySelector('[data-act="mute"]'),
    volume: root.querySelector('[data-demo-volume]'),
    volFill: root.querySelector('[data-vol-fill]'),
    volKnob: root.querySelector('[data-vol-knob]'),
    titleEl: root.querySelector('[data-demo-title]'),
    titleTrack: root.querySelector('[data-demo-title-track]'),
    time: root.querySelector('[data-demo-time]'),
    playlistBtn: root.querySelector('[data-act="playlist"]'),
    settingsBtn: root.querySelector('[data-act="settings"]'),
    fullscreenBtn: root.querySelector('[data-act="fullscreen"]'),
    settingsPanel: root.querySelector('[data-panel="settings"]'),
    tracksPanel: root.querySelector('[data-panel="tracks"]'),
    playlistPanel: root.querySelector('[data-panel="playlist"]'),
    studyPanel: root.querySelector('[data-panel="study"]'),
    shield: root.querySelector('[data-demo-shield]'),
    confirm: root.querySelector('[data-demo-confirm]'),
    confirmTitle: root.querySelector('#demo-confirm-title'),
    confirmSub: root.querySelector('#demo-confirm-sub'),
  };
  const titleSpans = Array.from(els.titleTrack.children);

  const AUDIO_TRACKS = [
    { label: 'English · Stereo', meta: 'AAC' },
    { label: 'Français · Commentary', meta: 'AAC' },
  ];

  const state = {
    panel: null,
    clip: 0,
    pendingPlayOnLoad: false,
    theme: 'blood',
    visibility: 'auto',
    chromeVisible: true,
    audioTrack: 0,
    subTrack: 0,
    subVisible: true,
    subDelay: 0,
    subFontSize: 0,
    subBg: true,
    dual: true,
    uiScale: 1,
    committedScale: 1,
    pendingScale: null,
    confirmOpen: false,
    confirmDeadline: 0,
    confirmShownSeconds: 10,
    hideDelay: 2.5,
    fade: 0.18,
    hidePrev: false,
    hideNext: false,
    hideVol: false,
    volume: 0.8,
    muted: false,
    started: false,
    playing: false,
    ready: false,
    stageScale: 1,
    titleWidths: null,
    draggingSeek: false,
    draggingVolume: false,
    pseudoFullscreen: false,
    onScreen: true,
    lastTimeLabel: '',
    lastStudyMatches: [],
    settingsPage: 0,
    settingsRow: 0,
    settingsEditing: false,
    settingsEditGlobal: 0,
    settingsEditText: '',
    settingsEditInvalid: false,
    trackTab: 0,
    trackRow: 0,
    studyQuery: '',
    studySelected: 0,
    playlistSelected: 0,
  };

  let rafId = 0;
  let hideTimer = 0;
  let lastWakeAt = 0;
  let marqueeStart = 0;
  let currentMode = 'interactive';
  let motionQuery = null;
  let reducedMotion = false;

  // --- settings helpers -----------------------------------------------------
  function settingValue(index) {
    switch (index) {
      case 0: return state.theme;
      case 1: return state.visibility;
      case 2: return state.uiScale;
      case 3: return state.hideDelay;
      case 4: return state.fade;
      case 5: return state.hidePrev;
      case 6: return state.hideNext;
      case 7: return state.hideVol;
      case 8: return state.subFontSize;
      case 9: return state.subBg;
      case 10: return state.dual;
      case 11: return state.subDelay;
      default: return undefined;
    }
  }

  function settingEditText(index) {
    const def = SETTINGS[index];
    const value = settingValue(index);
    if (def.kind === 'choice') return String(value);
    if (def.kind === 'toggle') return '';
    return trimFixed(Number(value), Math.min(def.decimals, 2));
  }

  function choiceIndexFor(index) {
    const def = SETTINGS[index];
    return Math.max(0, def.options.indexOf(settingValue(index)));
  }

  function categoryStart(cat) {
    return SETTINGS.findIndex((item) => item.cat === cat);
  }

  function categoryRows(cat) {
    return SETTINGS.map((item, index) => ({ item, index })).filter((entry) => entry.item.cat === cat);
  }

  function delayLabel() {
    if (!Number.isFinite(state.subDelay) || Math.abs(state.subDelay) < 0.005) return '';
    return `${signedTrim(state.subDelay, 2)}s`;
  }

  // --- theme, scale and subtitle styling ------------------------------------
  function applyTheme(name) {
    const theme = THEMES[name] || THEMES.blood;
    const style = els.stage.style;
    style.setProperty('--bar-bg', cssRgba(theme.bar));
    style.setProperty('--panel-bg', cssRgba(theme.panel));
    style.setProperty('--tooltip-bg', cssRgba(theme.tooltip));
    style.setProperty('--surface', cssRgba(theme.surface));
    style.setProperty('--surface-soft', rgbaFromRgb(rgbTriplet(theme.surface), 0.26));
    style.setProperty('--surface-strong', rgbaFromRgb(rgbTriplet(theme.surface), 0.48));
    style.setProperty('--accent', cssRgba(theme.accent));
    style.setProperty('--accent-soft', rgbaFromRgb(rgbTriplet(theme.accent), 0.22));
    style.setProperty('--accent-soft-strong', rgbaFromRgb(rgbTriplet(theme.accent), 0.42));
    style.setProperty('--accent-mid', rgbaFromRgb(rgbTriplet(theme.accent), 0.58));
    style.setProperty('--text', cssRgba(theme.text));
    style.setProperty('--dim', cssRgba(theme.dim));
    style.setProperty('--track', cssRgba(theme.track));
    style.setProperty('--hairline', cssRgba(theme.hairline));
    style.setProperty('--shadow', cssRgba(theme.shadow));
    els.stage.dataset.theme = name;
  }

  function applyStageScale() {
    els.stage.style.setProperty('--u', String(state.uiScale));
    state.titleWidths = null;
    ensureLoop();
  }

  function applySubtitleStyle() {
    const size = state.subFontSize < 0.5 ? DEFAULT_SUB_SIZE : state.subFontSize;
    els.stage.style.setProperty('--sub-size', `${size}px`);
    els.captions.classList.toggle('is-boxed', state.subBg);
    updateTimelineUi(true);
  }

  function applyFade() {
    els.stage.style.setProperty('--fade', `${Math.max(0, state.fade)}s`);
  }

  function applyVisibility() {
    clearHideTimer();
    if (state.visibility === 'always') {
      state.chromeVisible = true;
      updateChrome();
      ensureLoop();
    } else if (state.visibility === 'never') {
      state.chromeVisible = false;
      updateChrome();
    } else {
      state.chromeVisible = true;
      updateChrome();
      scheduleHide();
      ensureLoop();
    }
  }

  function applySettingValue(index, value) {
    const def = SETTINGS[index];
    if (!def) return;
    if (state.confirmOpen && index !== 2) return;

    switch (index) {
      case 0:
        state.theme = value;
        applyTheme(value);
        renderChrome();
        announce(`Theme ${value}`);
        break;
      case 1:
        state.visibility = value;
        applyVisibility();
        announce(`Controls ${value}`);
        break;
      case 2: {
        const next = Number(value);
        if (!Number.isFinite(next)) return;
        const clamped = clamp(next, 0.5, 2);
        if (Math.abs(clamped - state.committedScale) < 1e-9) {
          state.uiScale = state.committedScale;
          state.pendingScale = null;
          applyStageScale();
          return;
        }
        if (state.confirmOpen) return;
        state.uiScale = clamped;
        applyStageScale();
        openScaleConfirm();
        break;
      }
      case 3:
        state.hideDelay = clamp(Number(value), 0, 10);
        scheduleHide();
        break;
      case 4:
        state.fade = clamp(Number(value), 0, 1);
        applyFade();
        break;
      case 5:
        state.hidePrev = Boolean(value);
        renderChrome();
        break;
      case 6:
        state.hideNext = Boolean(value);
        renderChrome();
        break;
      case 7:
        state.hideVol = Boolean(value);
        renderChrome();
        break;
      case 8:
        state.subFontSize = clamp(Number(value), 0, 200);
        applySubtitleStyle();
        break;
      case 9:
        state.subBg = Boolean(value);
        applySubtitleStyle();
        break;
      case 10:
        state.dual = Boolean(value);
        renderChrome();
        updateTimelineUi(true);
        break;
      case 11:
        state.subDelay = clamp(Number(value), -10, 10);
        renderChrome();
        updateTimelineUi(true);
        break;
      default:
        break;
    }
  }

  // --- scale confirmation modal ---------------------------------------------
  function setBackgroundInert(inert) {
    [els.settingsPanel, els.tracksPanel, els.playlistPanel, els.studyPanel].forEach((panel) => {
      if ('inert' in panel) panel.inert = inert;
    });
  }

  function openScaleConfirm() {
    state.confirmOpen = true;
    state.pendingScale = state.uiScale;
    state.confirmDeadline = performance.now() + SCALE_CONFIRM_MS;
    state.confirmShownSeconds = 10;
    state.settingsEditing = false;
    state.settingsEditInvalid = false;
    clearHideTimer();
    els.shield.hidden = false;
    els.confirm.hidden = false;
    setBackgroundInert(true);
    renderConfirm();
    renderChrome();
    const keepBtn = els.confirm.querySelector('[data-confirm="keep"]');
    if (keepBtn) keepBtn.focus({ preventScroll: true });
    else focusStage();
    ensureLoop();
    announce(`Keep UI scale ${state.pendingScale.toFixed(2)}? Reverting in 10 seconds.`);
  }

  function closeScaleConfirm() {
    state.confirmOpen = false;
    state.pendingScale = null;
    state.confirmDeadline = 0;
    els.shield.hidden = true;
    els.confirm.hidden = true;
    setBackgroundInert(false);
  }

  function keepScale() {
    if (!state.confirmOpen) return;
    state.committedScale = state.pendingScale ?? state.uiScale;
    state.uiScale = state.committedScale;
    const label = state.committedScale.toFixed(2);
    closeScaleConfirm();
    renderChrome();
    if (state.panel === 'settings') {
      renderSettings();
    } else {
      focusStage();
    }
    wake();
    announce(`UI scale kept at ${label}`);
  }

  function revertScale() {
    if (!state.confirmOpen) return;
    state.uiScale = state.committedScale;
    closeScaleConfirm();
    applyStageScale();
    renderChrome();
    if (state.panel === 'settings') {
      renderSettings();
    } else {
      focusStage();
    }
    wake();
    announce(`UI scale reverted to ${state.committedScale.toFixed(2)}`);
  }

  function renderConfirm() {
    if (!state.confirmOpen) {
      els.confirm.hidden = true;
      els.shield.hidden = true;
      return;
    }
    const scale = state.pendingScale ?? state.uiScale;
    els.shield.hidden = false;
    els.confirm.hidden = false;
    els.confirmTitle.textContent = `Keep UI scale ${scale.toFixed(2)}?`;
    els.confirmSub.textContent = `Reverting in ${state.confirmShownSeconds} s`;
  }

  function updateConfirmCountdown() {
    if (!state.confirmOpen) return;
    const remaining = state.confirmDeadline - performance.now();
    if (remaining <= 0) {
      revertScale();
      return;
    }
    const secs = Math.max(1, Math.ceil(remaining / 1000));
    if (secs !== state.confirmShownSeconds) {
      state.confirmShownSeconds = secs;
      els.confirmSub.textContent = `Reverting in ${secs} s`;
    }
  }

  // --- timers, wake and loop -------------------------------------------------
  function clearHideTimer() {
    if (hideTimer) {
      window.clearTimeout(hideTimer);
      hideTimer = 0;
    }
  }

  function scheduleHide() {
    clearHideTimer();
    if (
      state.visibility !== 'auto' ||
      !state.playing ||
      state.panel ||
      state.confirmOpen ||
      state.settingsEditing ||
      state.draggingSeek ||
      state.draggingVolume
    ) {
      return;
    }
    hideTimer = window.setTimeout(() => {
      hideTimer = 0;
      if (
        state.visibility !== 'auto' ||
        !state.playing ||
        state.panel ||
        state.confirmOpen ||
        state.settingsEditing ||
        state.draggingSeek ||
        state.draggingVolume
      ) {
        return;
      }
      state.chromeVisible = false;
      updateChrome();
    }, Math.max(0, state.hideDelay * 1000));
  }

  function wake() {
    if (state.visibility === 'never') {
      clearHideTimer();
      return;
    }
    if (!state.chromeVisible) {
      state.chromeVisible = true;
      updateChrome();
    }
    scheduleHide();
    ensureLoop();
  }

  function updateChrome() {
    const hidden = !state.chromeVisible;
    els.chrome.classList.toggle('is-hidden', hidden);
    if ('inert' in els.chrome) els.chrome.inert = hidden || state.confirmOpen;
    els.chrome.setAttribute('aria-hidden', hidden ? 'true' : 'false');
  }

  function needsLoop() {
    if (currentMode !== 'interactive') return false;
    return (
      state.playing ||
      state.chromeVisible ||
      state.confirmOpen ||
      state.draggingSeek ||
      state.draggingVolume ||
      Boolean(state.panel)
    );
  }

  function ensureLoop() {
    if (!rafId && state.onScreen && currentMode === 'interactive') {
      rafId = window.requestAnimationFrame(tick);
    }
  }

  function tick(timestamp) {
    rafId = 0;
    if (currentMode !== 'interactive') return;
    updateTimelineUi(false);
    if (state.chromeVisible) updateMarquee(timestamp);
    if (state.confirmOpen) updateConfirmCountdown();
    if (needsLoop() && state.onScreen) ensureLoop();
  }

  // --- timeline, captions and marquee ---------------------------------------
  function videoDuration() {
    const d = els.video.duration;
    return Number.isFinite(d) && d > 0 ? d : 20;
  }

  function videoTime() {
    if (!state.ready) return POSTER_TIME;
    const t = els.video.currentTime;
    return Number.isFinite(t) ? t : POSTER_TIME;
  }

  function setCaption(el, text) {
    if (el.dataset.text !== text) {
      el.dataset.text = text;
      el.querySelector('.cap-text').textContent = text;
    }
    el.classList.toggle('is-on', text !== '');
  }

  function updateCaptions(time) {
    let cue = null;
    if (state.subVisible) {
      const t = time - state.subDelay;
      cue = CLIPS[state.clip].cues.find((item) => t >= item.start && t < item.end) || null;
    }
    let primaryText = '';
    let secondaryText = '';
    if (cue) {
      const primaryFr = state.subTrack === 1;
      primaryText = primaryFr ? cue.fr : cue.en;
      if (state.dual) secondaryText = primaryFr ? cue.en : cue.fr;
    }
    setCaption(els.capPrimary, primaryText);
    setCaption(els.capSecondary, state.dual ? secondaryText : '');
  }

  function updateTimelineUi(force) {
    const duration = videoDuration();
    const time = clamp(videoTime(), 0, duration);
    const fraction = duration > 0 ? time / duration : 0;
    const pct = `${(fraction * 100).toFixed(3)}%`;
    els.seekFill.style.width = pct;
    els.seekKnob.style.left = pct;
    els.seek.setAttribute('aria-valuenow', String(Math.round(time)));
    els.seek.setAttribute('aria-valuemax', String(Math.max(1, Math.round(duration))));
    els.seek.setAttribute('aria-valuetext', `${clock(time)} of ${clock(duration)}`);
    const label = `${clock(time)} / ${clock(duration)}`;
    if (force || label !== state.lastTimeLabel) {
      state.lastTimeLabel = label;
      els.time.textContent = label;
    }
    updateCaptions(time);
  }

  function updateMarquee(timestamp) {
    const first = titleSpans[0];
    const second = titleSpans[1];
    if (!first || !second) return;
    const u = state.uiScale;
    const firstWidth = first.offsetWidth;
    const available = els.titleEl.clientWidth;
    if (!state.titleWidths || state.titleWidths.u !== u || state.titleWidths.available !== available || state.titleWidths.firstWidth !== firstWidth) {
      state.titleWidths = { u, available, firstWidth };
    }
    if (firstWidth > available + 1 * u) {
      if (second.style.display === 'none') second.style.display = '';
      if (reducedMotion) {
        els.titleTrack.style.transform = 'translateY(-50%) translateX(0px)';
        return;
      }
      const gap = 48 * u;
      const period = firstWidth + gap;
      if (!marqueeStart) marqueeStart = timestamp;
      const offset = (((timestamp - marqueeStart) / 1000) * 56 * u) % period;
      els.titleTrack.style.transform = `translateY(-50%) translateX(${-offset.toFixed(2)}px)`;
    } else {
      if (second.style.display !== 'none') second.style.display = 'none';
      const centred = Math.max(0, (available - firstWidth) / 2);
      els.titleTrack.style.transform = `translateY(-50%) translateX(${centred.toFixed(2)}px)`;
    }
  }

  // --- chrome rendering ------------------------------------------------------
  function updateVolumeUi() {
    const pct = clamp(state.volume, 0, 1) * 100;
    els.volFill.style.width = `${pct}%`;
    els.volKnob.style.left = `${pct}%`;
    els.volume.setAttribute('aria-valuenow', String(Math.round(pct)));
    els.volume.setAttribute('aria-valuetext', `${Math.round(pct)}%`);
  }

  function updateBadges() {
    const badges = [];
    if (!state.subVisible) badges.push('CC off');
    else badges.push('CC');
    if (state.subVisible && state.dual) badges.push('CC2');
    const delay = delayLabel();
    if (delay) badges.push(delay);
    if (els.badges.dataset.value !== badges.join('|')) {
      els.badges.dataset.value = badges.join('|');
      els.badges.innerHTML = badges.map((text) => `<span class="demo-badge">${escapeHtml(text)}</span>`).join('');
    }
  }

  function renderChrome() {
    const playing = state.playing;
    els.playBtn.innerHTML = playing ? ICONS.pause : ICONS.play;
    els.playBtn.setAttribute('aria-label', playing ? 'Pause' : 'Play');
    const muted = state.muted || state.volume <= 0.001;
    els.muteBtn.innerHTML = muted ? ICONS.muted : ICONS.volume;
    els.muteBtn.setAttribute('aria-label', muted ? 'Unmute' : 'Mute');
    els.prevBtn.hidden = state.hidePrev;
    els.nextBtn.hidden = state.hideNext;
    els.volume.hidden = state.hideVol;
    updateVolumeUi();
    updateBadges();
    els.playlistBtn.classList.toggle('is-open', state.panel === 'playlist');
    els.playlistBtn.setAttribute('aria-expanded', state.panel === 'playlist' ? 'true' : 'false');
    els.settingsBtn.classList.toggle('is-open', state.panel === 'settings');
    els.settingsBtn.setAttribute('aria-expanded', state.panel === 'settings' ? 'true' : 'false');
    state.titleWidths = null;
    updateChrome();
    ensureLoop();
  }

  function renderStart() {
    const show = !state.started && !state.playing;
    els.start.hidden = !show;
  }

  // --- panels ---------------------------------------------------------------
  function settingRowHtml(globalIndex, rowIndex) {
    const def = SETTINGS[globalIndex];
    const selected = state.settingsRow === rowIndex;
    const editing = state.settingsEditing && state.settingsEditGlobal === globalIndex;
    const classes = `demo-setting${selected ? ' is-selected' : ''}${def.kind === 'toggle' ? ' is-toggle' : ''}`;

    if (def.kind === 'toggle') {
      const on = Boolean(settingValue(globalIndex));
      return `<div class="${classes}" data-setting-row="${rowIndex}">
        <span class="demo-setting-label">${escapeHtml(def.label)}</span>
        <span class="demo-toggle-state">${on ? 'On' : 'Off'}</span>
        <button type="button" class="demo-switch" role="switch" aria-checked="${on}" aria-label="${escapeHtml(def.label)}" data-toggle="${globalIndex}"></button>
      </div>`;
    }

    const editPill = `<div class="demo-setting-pill is-editing${state.settingsEditInvalid ? ' is-invalid' : ''}"><input class="demo-inline-input" data-edit-input type="text" value="${escapeHtml(state.settingsEditText)}" maxlength="48" autocomplete="off" spellcheck="false" aria-label="Edit ${escapeHtml(def.label)}"></div>`;
    if (def.kind === 'choice') {
      const current = choiceIndexFor(globalIndex);
      const segments = def.options
        .map(
          (option, optionIndex) =>
            `<button type="button" class="demo-seg${current === optionIndex ? ' is-active' : ''}" data-setting-choice="${globalIndex}" data-choice="${optionIndex}" aria-pressed="${current === optionIndex}">${escapeHtml(option)}</button>`
        )
        .join('');
      return `<div class="${classes}" data-setting-row="${rowIndex}">
        <div class="demo-setting-top">
          <span class="demo-setting-label">${escapeHtml(def.label)}</span>
          ${editing ? editPill : ''}
        </div>
        <div class="demo-segments" role="group" aria-label="${escapeHtml(def.label)}">${segments}</div>
      </div>`;
    }

    const valuePill = `<button type="button" class="demo-setting-pill" data-edit-setting="${globalIndex}" aria-label="Edit ${escapeHtml(def.label)}">${escapeHtml(def.format(settingValue(globalIndex)))}</button>`;
    const pillMarkup = editing ? editPill : valuePill;

    const value = Number(settingValue(globalIndex));
    const frac = clamp((value - def.min) / (def.max - def.min), 0, 1);
    const fill = `${(frac * 100).toFixed(2)}%`;
    return `<div class="${classes}" data-setting-row="${rowIndex}">
      <div class="demo-setting-top">
        <span class="demo-setting-label">${escapeHtml(def.label)}</span>
        ${pillMarkup}
      </div>
      <div class="demo-range-wrap">
        <input type="range" class="demo-range" data-slider="${globalIndex}" min="${def.min}" max="${def.max}" step="${def.step}" value="${value}" aria-label="${escapeHtml(def.label)}" style="--fill:${fill}">
      </div>
    </div>`;
  }

  function renderSettings() {
    const panel = els.settingsPanel;
    if (state.panel !== 'settings') {
      panel.hidden = true;
      return;
    }
    panel.hidden = false;
    const page = state.settingsPage;
    let html = '';

    if (page === 0) {
      html += `<div class="demo-panel-head"><div class="demo-panel-title">Settings</div><div class="demo-panel-sub">Choose a group</div></div>`;
      html += CATEGORIES.map((cat, index) => {
        const selected = state.settingsRow === index;
        return `<button type="button" class="demo-cat${selected ? ' is-selected' : ''}" data-cat="${index}">
          <span class="demo-cat-text"><span class="demo-cat-name">${escapeHtml(cat.name)}</span><span class="demo-cat-hint">${escapeHtml(cat.hint)}</span></span>
          <span class="demo-cat-chevron" aria-hidden="true">›</span>
        </button>`;
      }).join('');
      html += hints([['↑↓', 'Navigate'], ['Enter', 'Open'], ['Esc', 'Close']]);
    } else {
      const cat = CATEGORIES[page - 1];
      const rows = categoryRows(page - 1);
      html += `<div class="demo-panel-head">
        <button type="button" class="demo-panel-back" data-settings-back aria-label="Back to settings">${ICONS.back}</button>
        <div class="demo-crumb"><span class="crumb-parent">Settings</span><span class="crumb-sep" aria-hidden="true">›</span><span class="crumb-current">${escapeHtml(cat.name)}</span></div>
      </div>`;
      html += rows.map((entry, rowIndex) => settingRowHtml(entry.index, rowIndex)).join('');
      html += state.settingsEditing
        ? hints([['Enter', 'Save'], ['Esc', 'Cancel']])
        : hints([['↑↓', 'Navigate'], ['←→', 'Change'], ['Enter', 'Edit'], ['Esc', 'Back']]);
    }

    panel.innerHTML = html;

    if (state.settingsEditing && !state.confirmOpen) {
      const input = panel.querySelector('[data-edit-input]');
      if (input) {
        input.focus({ preventScroll: true });
        const end = input.value.length;
        try {
          input.setSelectionRange(end, end);
        } catch (_error) {
          // Some input states do not support selection ranges.
        }
      }
    } else if (!state.confirmOpen) {
      focusStage();
    }
    scrollSelectedSetting();
  }

  function scrollSelectedSetting() {
    const panel = els.settingsPanel;
    if (panel.hidden || panel.scrollHeight <= panel.clientHeight + 1) return;
    const selected = panel.querySelector('.demo-cat.is-selected, .demo-setting.is-selected');
    if (!selected) return;
    const panelRect = panel.getBoundingClientRect();
    const rowRect = selected.getBoundingClientRect();
    const scale = state.stageScale || 1;
    const pad = 6 * scale;
    if (rowRect.top < panelRect.top + pad) {
      panel.scrollTop -= (panelRect.top + pad - rowRect.top) / scale;
    } else if (rowRect.bottom > panelRect.bottom - pad) {
      panel.scrollTop += (rowRect.bottom - panelRect.bottom + pad) / scale;
    }
  }

  function renderTracks() {
    const panel = els.tracksPanel;
    if (state.panel !== 'tracks') {
      panel.hidden = true;
      return;
    }
    panel.hidden = false;
    const tab = state.trackTab;
    const rows =
      tab === 0
        ? AUDIO_TRACKS.map((track, index) => ({
            label: track.label,
            meta: track.meta,
            current: state.audioTrack === index,
          }))
        : [
            { label: 'Off', meta: '', current: !state.subVisible },
            { label: 'English', meta: 'eng', current: state.subVisible && state.subTrack === 0 },
            { label: 'Français', meta: 'fra', current: state.subVisible && state.subTrack === 1 },
          ];
    const rowCount = rows.length;
    state.trackRow = clamp(state.trackRow, 0, rowCount - 1);

    let html = `<div class="demo-panel-head"><div class="demo-panel-title">Tracks</div><div class="demo-panel-sub">F3</div></div>`;
    html += `<div class="demo-tabbar" role="tablist" aria-label="Track types">
      <button type="button" role="tab" class="demo-tab${tab === 0 ? ' is-active' : ''}" aria-selected="${tab === 0}" data-track-tab="0">Audio</button>
      <button type="button" role="tab" class="demo-tab${tab === 1 ? ' is-active' : ''}" aria-selected="${tab === 1}" data-track-tab="1">Subtitles</button>
    </div>`;
    html += `<div role="tabpanel" aria-label="${tab === 0 ? 'Audio tracks' : 'Subtitle tracks'}">`;
    html += rows
      .map(
        (row, index) =>
          `<button type="button" class="demo-list-row${index === state.trackRow ? ' is-selected' : ''}${row.current ? ' is-current' : ''}" data-track-row="${index}" role="option" aria-selected="${index === state.trackRow}">
            <span class="row-dot" aria-hidden="true"></span>
            <span class="row-text">${escapeHtml(row.label)}</span>
            ${row.meta ? `<span class="row-time">${escapeHtml(row.meta)}</span>` : ''}
          </button>`
      )
      .join('');
    html += `</div>`;
    html += hints([['←→', 'Tab'], ['↑↓', 'Select'], ['Enter', 'Apply'], ['Esc', 'Close']]);
    panel.innerHTML = html;
    focusStage();
  }

  function applyTrackRow(tab, rowIndex) {
    if (tab === 0) {
      state.audioTrack = clamp(rowIndex, 0, AUDIO_TRACKS.length - 1);
      announce(`Audio track: ${AUDIO_TRACKS[state.audioTrack].label}`);
    } else {
      if (rowIndex === 0) {
        state.subVisible = false;
        announce('Subtitles off');
      } else {
        state.subVisible = true;
        state.subTrack = rowIndex - 1;
        announce(`Subtitles: ${rowIndex === 1 ? 'English' : 'Français'}`);
      }
      updateTimelineUi(true);
      updateBadges();
    }
  }

  function renderPlaylist() {
    const panel = els.playlistPanel;
    if (state.panel !== 'playlist') {
      panel.hidden = true;
      return;
    }
    panel.hidden = false;
    panel.innerHTML = `<div class="demo-panel-head"><div class="demo-panel-title">Playlist</div><div class="demo-panel-sub">1 item</div></div>
      <button type="button" class="demo-list-row is-selected is-current" data-playlist-row="0" aria-current="true">
        <span class="row-dot" aria-hidden="true"></span>
        <span class="row-text">${escapeHtml(CLIPS[state.clip].name)} · ${escapeHtml(CLIPS[state.clip].title)}</span>
        <span class="row-time">${clock(videoDuration())}</span>
      </button>
      ${hints([['Enter', 'Play'], ['Esc', 'Close']])}`;
    focusStage();
  }

  function studyMatches() {
    const cues = CLIPS[state.clip].cues;
    const query = state.studyQuery.trim().toLowerCase();
    if (!query) return cues.slice();
    return cues.filter(
      (cue) =>
        cue.en.toLowerCase().includes(query) ||
        cue.fr.toLowerCase().includes(query) ||
        clock(cue.start).includes(query)
    );
  }

  function updateStudyList() {
    if (state.panel !== 'study') return;
    const list = els.studyPanel.querySelector('[data-study-list]');
    const status = els.studyPanel.querySelector('[data-study-status]');
    if (!list || !status) return;
    const matches = studyMatches();
    state.lastStudyMatches = matches;
    if (matches.length === 0) state.studySelected = 0;
    else state.studySelected = clamp(state.studySelected, 0, matches.length - 1);

    const hasQuery = state.studyQuery.trim().length > 0;
    if (!hasQuery) {
      status.textContent = `${matches.length} lines from the sidecar`;
    } else if (matches.length === 0) {
      status.textContent = 'No matching lines';
    } else {
      status.textContent = `${matches.length} ${matches.length === 1 ? 'match' : 'matches'}`;
    }

    if (matches.length === 0) {
      list.innerHTML = `<div class="demo-empty">Try a word like “signal”, “harbor” or a timestamp such as 0:12.</div>`;
      return;
    }
    list.innerHTML = matches
      .map(
        (cue, index) =>
          `<button type="button" class="demo-study-row${index === state.studySelected ? ' is-selected' : ''}" data-study-row="${index}" role="option" aria-selected="${index === state.studySelected}">
            <span class="row-time">${clock(cue.start)}</span>
            <span class="row-text">${escapeHtml(cue.en)}</span>
          </button>`
      )
      .join('');

    const selected = list.querySelector('.demo-study-row.is-selected');
    if (selected) {
      const listRect = list.getBoundingClientRect();
      const rowRect = selected.getBoundingClientRect();
      const scale = state.stageScale || 1;
      if (rowRect.top < listRect.top) list.scrollTop -= (listRect.top - rowRect.top) / scale;
      else if (rowRect.bottom > listRect.bottom) list.scrollTop += (rowRect.bottom - listRect.bottom) / scale;
    }
  }

  function renderStudy() {
    const panel = els.studyPanel;
    if (state.panel !== 'study') {
      panel.hidden = true;
      return;
    }
    panel.hidden = false;
    panel.innerHTML = `<div class="demo-panel-head"><div class="demo-panel-title">Dialogue search</div><div class="demo-panel-sub">F4</div></div>
      <input class="demo-study-input" data-study-input type="search" value="${escapeHtml(state.studyQuery)}" placeholder="Search subtitles or a timestamp…" aria-label="Search subtitles" autocomplete="off" spellcheck="false">
      <div class="demo-study-status" data-study-status role="status"></div>
      <div class="demo-study-list" data-study-list role="listbox" aria-label="Matching subtitle lines"></div>
      ${hints([['↑↓', 'Select'], ['Enter', 'Jump'], ['Esc', 'Close']])}`;
    updateStudyList();
    const input = panel.querySelector('[data-study-input]');
    if (input) {
      input.focus({ preventScroll: true });
      const end = input.value.length;
      try {
        input.setSelectionRange(end, end);
      } catch (_error) {
        // ignore selection unsupported
      }
    }
  }

  function jumpToCue(cue) {
    if (!cue) return;
    closePanel(false);
    const duration = videoDuration();
    const target = clamp(cue.start, 0, Math.max(0, duration - 0.05));
    try {
      els.video.currentTime = target;
    } catch (_error) {
      // ignore seek failure
    }
    state.started = true;
    renderStart();
    const playPromise = els.video.play();
    if (playPromise && typeof playPromise.catch === 'function') playPromise.catch(() => {});
    updateTimelineUi(true);
    wake();
    focusStage();
    announce(`Jumped to ${clock(target)}: ${cue.en}`);
  }

  function renderPanels() {
    renderSettings();
    renderTracks();
    renderPlaylist();
    renderStudy();
  }

  function closePanel(moveFocus) {
    if (!state.panel && !state.settingsEditing) return;
    state.panel = null;
    state.settingsEditing = false;
    state.settingsEditInvalid = false;
    state.settingsEditText = '';
    renderPanels();
    renderChrome();
    wake();
    if (moveFocus !== false) focusStage();
  }

  function togglePanel(name) {
    if (state.confirmOpen) return;
    const opening = state.panel !== name;
    const labels = { settings: 'Settings', tracks: 'Tracks', playlist: 'Playlist', study: 'Dialogue search' };
    state.settingsEditing = false;
    state.settingsEditInvalid = false;
    state.settingsEditText = '';
    if (opening) {
      state.panel = name;
      if (name === 'settings') {
        state.settingsPage = 0;
        state.settingsRow = 0;
      } else if (name === 'tracks') {
        state.trackTab = 0;
        state.trackRow = state.audioTrack;
      } else if (name === 'study') {
        state.studySelected = 0;
      } else if (name === 'playlist') {
        state.playlistSelected = 0;
      }
    } else {
      state.panel = null;
    }
    renderPanels();
    renderChrome();
    wake();
    if (opening) announce(`${labels[name]} panel opened`);
    else announce(`${labels[name]} panel closed`);
    if (opening && name === 'study') {
      // renderStudy focuses the search field.
    } else {
      focusStage();
    }
  }

  // --- inline editing --------------------------------------------------------
  function startInlineEdit(index) {
    state.settingsEditing = true;
    state.settingsEditGlobal = index;
    state.settingsEditText = settingEditText(index);
    state.settingsEditInvalid = false;
    renderSettings();
    announce(`Editing ${SETTINGS[index].label}`);
  }

  function cancelInlineEdit() {
    state.settingsEditing = false;
    state.settingsEditInvalid = false;
    state.settingsEditText = '';
    renderSettings();
    focusStage();
  }

  function commitInlineEdit() {
    if (!state.settingsEditing) return;
    const index = state.settingsEditGlobal;
    const def = SETTINGS[index];
    const raw = state.settingsEditText.trim();
    let parsed;
    let valid = false;

    if (def.kind === 'choice') {
      const low = raw.toLowerCase();
      if (def.options.includes(low)) {
        parsed = low;
        valid = true;
      }
    } else if (def.kind === 'slider' && raw !== '') {
      const clean = raw.replace(',', '.');
      if (/^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(clean)) {
        const numeric = Number(clean);
        if (Number.isFinite(numeric)) {
          parsed = Number(clamp(numeric, def.min, def.max).toFixed(3));
          valid = true;
        }
      }
    }

    if (!valid) {
      state.settingsEditInvalid = true;
      const pill = els.settingsPanel.querySelector('.demo-setting-pill.is-editing');
      if (pill) pill.classList.add('is-invalid');
      announce(`Invalid value for ${def.label}`);
      return;
    }

    state.settingsEditing = false;
    state.settingsEditInvalid = false;
    state.settingsEditText = '';
    state.settingsRow = index - categoryStart(def.cat);
    applySettingValue(index, parsed);
    if (state.panel === 'settings') renderSettings();
  }

  // --- input events ----------------------------------------------------------
  function focusStage() {
    if (!els.stage) return;
    if (document.activeElement === els.stage) return;
    try {
      els.stage.focus({ preventScroll: true });
    } catch (_error) {
      els.stage.focus();
    }
  }

  function setVolume(value) {
    state.volume = clamp(value, 0, 1);
    els.video.volume = state.volume;
    if (state.volume > 0 && state.muted) {
      state.muted = false;
      els.video.muted = false;
    }
    renderChrome();
  }

  function togglePlay() {
    if (els.video.paused) {
      state.started = true;
      renderStart();
      const promise = els.video.play();
      if (promise && typeof promise.catch === 'function') promise.catch(() => {});
    } else {
      els.video.pause();
    }
    wake();
    focusStage();
  }

  function toggleMute() {
    state.muted = !state.muted;
    els.video.muted = state.muted;
    if (!state.muted && state.volume <= 0.001) {
      state.volume = 0.8;
      els.video.volume = state.volume;
    }
    renderChrome();
    wake();
    announce(state.muted ? 'Muted' : 'Unmuted');
  }

  function seekBy(delta) {
    const duration = videoDuration();
    const next = clamp(videoTime() + delta, 0, duration);
    try {
      els.video.currentTime = next;
    } catch (_error) {
      return;
    }
    updateTimelineUi(true);
    wake();
  }

  function adjustVolume(delta) {
    setVolume(state.volume + delta);
    wake();
  }

  // --- settings keyboard and clicks -----------------------------------------
  function settingsOpenCategory(cat) {
    state.settingsPage = cat + 1;
    state.settingsRow = 0;
    state.settingsEditing = false;
    renderSettings();
    announce(`${CATEGORIES[cat].name} settings`);
  }

  function settingsBack() {
    if (state.settingsEditing) {
      cancelInlineEdit();
      return;
    }
    if (state.settingsPage > 0) {
      const from = state.settingsPage - 1;
      state.settingsPage = 0;
      state.settingsRow = from;
      renderSettings();
      announce('Settings');
    } else {
      closePanel();
    }
  }

  function adjustSetting(index, direction) {
    const def = SETTINGS[index];
    if (!def) return;
    if (def.kind === 'choice') {
      const options = def.options;
      const next = (choiceIndexFor(index) + direction + options.length) % options.length;
      applySettingValue(index, options[next]);
    } else if (def.kind === 'toggle') {
      applySettingValue(index, !settingValue(index));
    } else {
      const current = Number(settingValue(index));
      let next = current + direction * def.step;
      next = Math.round(next / def.step) * def.step;
      next = clamp(next, def.min, def.max);
      next = Number(next.toFixed(6));
      applySettingValue(index, next);
    }
    if (state.panel === 'settings') renderSettings();
  }

  function settingsEnterOrRight() {
    if (state.settingsPage === 0) {
      const cat = clamp(state.settingsRow, 0, CATEGORIES.length - 1);
      settingsOpenCategory(cat);
      return;
    }
    const rows = categoryRows(state.settingsPage - 1);
    const entry = rows[clamp(state.settingsRow, 0, rows.length - 1)];
    if (!entry) return;
    if (entry.item.kind === 'toggle') {
      applySettingValue(entry.index, !settingValue(entry.index));
      renderSettings();
    } else {
      startInlineEdit(entry.index);
    }
  }

  function settingsMoveSelection(delta) {
    if (state.settingsEditing) return;
    if (state.settingsPage === 0) {
      state.settingsRow = clamp(state.settingsRow + delta, 0, CATEGORIES.length - 1);
    } else {
      const rows = categoryRows(state.settingsPage - 1);
      state.settingsRow = clamp(state.settingsRow + delta, 0, rows.length - 1);
    }
    renderSettings();
  }

  // --- fullscreen ------------------------------------------------------------
  function setFullscreenUi(active) {
    root.classList.toggle('is-fullscreen', active);
    els.frame.classList.toggle('is-pseudo-fullscreen', active);
    els.fullscreenBtn.classList.toggle('is-open', active);
    els.fullscreenBtn.setAttribute('aria-label', active ? 'Exit fullscreen' : 'Fullscreen');
    window.requestAnimationFrame(fitStage);
  }

  function togglePseudoFullscreen() {
    state.pseudoFullscreen = !state.pseudoFullscreen;
    document.documentElement.style.overflow = state.pseudoFullscreen ? 'hidden' : '';
    setFullscreenUi(state.pseudoFullscreen);
    focusStage();
  }

  function toggleFullscreen() {
    if (document.fullscreenElement === els.frame) {
      if (document.exitFullscreen) document.exitFullscreen().catch(() => {});
      return;
    }
    if (state.pseudoFullscreen) {
      togglePseudoFullscreen();
      return;
    }
    if (typeof els.frame.requestFullscreen === 'function') {
      const result = els.frame.requestFullscreen();
      if (result && typeof result.catch === 'function') {
        result.catch(() => togglePseudoFullscreen());
      }
    } else {
      togglePseudoFullscreen();
    }
    focusStage();
  }

  function fitStage() {
    const width = els.frame.clientWidth || STAGE_W;
    const height = els.frame.clientHeight || STAGE_H;
    const scale = Math.min(width / STAGE_W, height / STAGE_H) || 1;
    state.stageScale = scale;
    els.stage.style.transform = `translate(-50%, -50%) scale(${scale})`;
  }

  // --- pointer handling ------------------------------------------------------
  function fractionFromPointer(element, clientX) {
    const rect = element.getBoundingClientRect();
    if (!rect.width) return 0;
    return clamp((clientX - rect.left) / rect.width, 0, 1);
  }

  function seekFromPointer(clientX) {
    const duration = videoDuration();
    const fraction = fractionFromPointer(els.seek, clientX);
    const target = fraction * duration;
    try {
      els.video.currentTime = target;
    } catch (_error) {
      return;
    }
    updateTimelineUi(true);
  }

  function volumeFromPointer(clientX) {
    const fraction = fractionFromPointer(els.volume, clientX);
    state.volume = fraction;
    els.video.volume = fraction;
    if (fraction > 0 && state.muted) {
      state.muted = false;
      els.video.muted = false;
    }
    renderChrome();
  }

  els.seek.addEventListener('pointerdown', (event) => {
    if (state.confirmOpen) return;
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    event.preventDefault();
    state.draggingSeek = true;
    try {
      els.seek.setPointerCapture(event.pointerId);
    } catch (_error) {
      // ignore pointer capture unsupported
    }
    seekFromPointer(event.clientX);
    wake();
    ensureLoop();
  });
  els.seek.addEventListener('pointermove', (event) => {
    if (!state.draggingSeek) return;
    seekFromPointer(event.clientX);
  });
  const endSeekDrag = (event) => {
    if (!state.draggingSeek) return;
    state.draggingSeek = false;
    try {
      els.seek.releasePointerCapture(event.pointerId);
    } catch (_error) {
      // ignore
    }
    scheduleHide();
  };
  els.seek.addEventListener('pointerup', endSeekDrag);
  els.seek.addEventListener('pointercancel', endSeekDrag);

  els.volume.addEventListener('pointerdown', (event) => {
    if (state.confirmOpen) return;
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    event.preventDefault();
    state.draggingVolume = true;
    try {
      els.volume.setPointerCapture(event.pointerId);
    } catch (_error) {
      // ignore
    }
    volumeFromPointer(event.clientX);
    wake();
  });
  els.volume.addEventListener('pointermove', (event) => {
    if (!state.draggingVolume) return;
    volumeFromPointer(event.clientX);
  });
  const endVolumeDrag = (event) => {
    if (!state.draggingVolume) return;
    state.draggingVolume = false;
    try {
      els.volume.releasePointerCapture(event.pointerId);
    } catch (_error) {
      // ignore
    }
    scheduleHide();
  };
  els.volume.addEventListener('pointerup', endVolumeDrag);
  els.volume.addEventListener('pointercancel', endVolumeDrag);

  // --- stage pointer and click handling ---------------------------------------
  els.stage.addEventListener('pointerdown', (event) => {
    if (!event.target.closest('input, textarea, select')) focusStage();
  });

  els.stage.addEventListener('pointermove', (event) => {
    if (state.confirmOpen) return;
    if (event.pointerType === 'touch') return;
    const now = performance.now();
    if (!state.chromeVisible || now - lastWakeAt > 120) {
      lastWakeAt = now;
      wake();
    }
  });

  els.stage.addEventListener('wheel', (event) => {
    if (state.confirmOpen) return;
    if (event.target.closest('.demo-bar') && !event.target.closest('.demo-panel')) {
      event.preventDefault();
      adjustVolume(event.deltaY < 0 ? 0.05 : -0.05);
    }
  }, { passive: false });

  els.stage.addEventListener('click', (event) => {
    const target = event.target;

    if (state.confirmOpen) {
      const confirmBtn = target.closest('[data-confirm]');
      if (confirmBtn) {
        event.preventDefault();
        if (confirmBtn.dataset.confirm === 'keep') keepScale();
        else revertScale();
      }
      return;
    }

    const startBtn = target.closest('[data-demo-start]');
    if (startBtn) {
      event.preventDefault();
      state.started = true;
      renderStart();
      const promise = els.video.play();
      if (promise && typeof promise.catch === 'function') promise.catch(() => {
        state.started = false;
        renderStart();
        announce('Playback could not start');
      });
      wake();
      focusStage();
      return;
    }

    const actEl = target.closest('[data-act]');
    if (actEl) {
      event.preventDefault();
      const act = actEl.dataset.act;
      if (act === 'play') togglePlay();
      else if (act === 'mute') toggleMute();
      else if (act === 'playlist') togglePanel('playlist');
      else if (act === 'settings') togglePanel('settings');
      else if (act === 'fullscreen') toggleFullscreen();
      if (event.detail > 0) focusStage();
      return;
    }

    if (target === els.video) {
      togglePlay();
      return;
    }

    if (target.closest('.demo-shield')) return;

    // Settings panel
    const catBtn = target.closest('[data-cat]');
    if (catBtn) {
      settingsOpenCategory(Number(catBtn.dataset.cat));
      return;
    }
    if (target.closest('[data-settings-back]')) {
      settingsBack();
      return;
    }
    const choiceBtn = target.closest('[data-setting-choice]');
    if (choiceBtn) {
      const index = Number(choiceBtn.dataset.settingChoice);
      const choice = Number(choiceBtn.dataset.choice);
      const def = SETTINGS[index];
      state.settingsRow = index - categoryStart(def.cat);
      state.settingsEditing = false;
      applySettingValue(index, def.options[choice]);
      renderSettings();
      return;
    }
    const toggleBtn = target.closest('[data-toggle]');
    if (toggleBtn) {
      const index = Number(toggleBtn.dataset.toggle);
      state.settingsRow = index - categoryStart(SETTINGS[index].cat);
      applySettingValue(index, !settingValue(index));
      renderSettings();
      return;
    }
    const editBtn = target.closest('[data-edit-setting]');
    if (editBtn) {
      const index = Number(editBtn.dataset.editSetting);
      state.settingsRow = index - categoryStart(SETTINGS[index].cat);
      startInlineEdit(index);
      return;
    }
    const rowEl = target.closest('[data-setting-row]');
    if (rowEl && !target.closest('input, button')) {
      const rowIndex = Number(rowEl.dataset.settingRow);
      if (state.settingsEditing) {
        state.settingsEditing = false;
        state.settingsEditInvalid = false;
        state.settingsEditText = '';
      }
      if (state.settingsRow !== rowIndex) {
        state.settingsRow = rowIndex;
        renderSettings();
      }
      return;
    }

    // Tracks panel
    const trackTab = target.closest('[data-track-tab]');
    if (trackTab) {
      state.trackTab = Number(trackTab.dataset.trackTab);
      state.trackRow = state.trackTab === 0 ? state.audioTrack : (!state.subVisible ? 0 : state.subTrack + 1);
      renderTracks();
      return;
    }
    const trackRow = target.closest('[data-track-row]');
    if (trackRow) {
      state.trackRow = Number(trackRow.dataset.trackRow);
      applyTrackRow(state.trackTab, state.trackRow);
      renderTracks();
      return;
    }

    // Study panel
    const studyRow = target.closest('[data-study-row]');
    if (studyRow) {
      const index = Number(studyRow.dataset.studyRow);
      const matches = studyMatches();
      state.studySelected = index;
      jumpToCue(matches[index]);
      return;
    }

    // Playlist panel
    if (target.closest('[data-playlist-row]')) {
      closePanel(false);
      try {
        els.video.currentTime = 0;
      } catch (_error) {
        // ignore
      }
      state.started = true;
      renderStart();
      const promise = els.video.play();
      if (promise && typeof promise.catch === 'function') promise.catch(() => {});
      focusStage();
      wake();
      announce(`Playing ${CLIPS[state.clip].name}`);
    }
  });

  // --- input/change events ---------------------------------------------------
  els.stage.addEventListener('input', (event) => {
    const target = event.target;
    if (target.matches('[data-slider]')) {
      const index = Number(target.dataset.slider);
      const def = SETTINGS[index];
      const value = clamp(Number(target.value), def.min, def.max);
      state.settingsRow = index - categoryStart(def.cat);
      const pct = ((value - def.min) / (def.max - def.min)) * 100;
      target.style.setProperty('--fill', `${pct.toFixed(2)}%`);
      const row = target.closest('.demo-setting');
      const pill = row ? row.querySelector('.demo-setting-pill') : null;
      if (pill) pill.textContent = def.format(value);
      return;
    }
    if (target.matches('[data-edit-input]')) {
      state.settingsEditText = target.value;
      if (state.settingsEditInvalid) {
        state.settingsEditInvalid = false;
        const pill = target.closest('.demo-setting-pill');
        if (pill) pill.classList.remove('is-invalid');
      }
      return;
    }
    if (target.matches('[data-study-input]')) {
      state.studyQuery = target.value;
      state.studySelected = 0;
      updateStudyList();
    }
  });

  els.stage.addEventListener('change', (event) => {
    const target = event.target;
    if (target.matches('[data-slider]')) {
      const index = Number(target.dataset.slider);
      const def = SETTINGS[index];
      const value = Number(target.value);
      state.settingsRow = index - categoryStart(def.cat);
      applySettingValue(index, value);
      if (state.panel === 'settings') renderSettings();
    }
  });

  // --- keyboard handling -----------------------------------------------------
  els.stage.addEventListener('keydown', (event) => {
    const key = event.key;
    const target = event.target;
    const withModifier = event.ctrlKey || event.metaKey || event.altKey;

    if (state.confirmOpen) {
      if (target.closest && target.closest('.demo-confirm button') && (key === 'Enter' || key === ' ')) return;
      if (key === 'Enter' || key === 'ArrowRight') {
        event.preventDefault();
        keepScale();
      } else if (key === 'Escape' || key === 'ArrowLeft') {
        event.preventDefault();
        revertScale();
      } else if (key === ' ' || key === 'Tab') {
        if (key === ' ') event.preventDefault();
      } else {
        event.preventDefault();
      }
      return;
    }

    if (target.matches && target.matches('[data-edit-input]')) {
      if (key === 'Enter') {
        event.preventDefault();
        commitInlineEdit();
      } else if (key === 'Escape') {
        event.preventDefault();
        cancelInlineEdit();
      } else if (key === 'Tab') {
        event.preventDefault();
        cancelInlineEdit();
      }
      return;
    }

    if (target.matches && target.matches('[data-study-input]')) {
      if (key === 'F2') {
        event.preventDefault();
        togglePanel('settings');
        return;
      }
      if (key === 'F3') {
        event.preventDefault();
        togglePanel('tracks');
        return;
      }
      if (key === 'F4') {
        event.preventDefault();
        togglePanel('study');
        return;
      }
      if (key === 'ArrowDown' || key === 'ArrowUp') {
        event.preventDefault();
        const matches = studyMatches();
        if (matches.length) {
          const delta = key === 'ArrowDown' ? 1 : -1;
          state.studySelected = clamp(state.studySelected + delta, 0, matches.length - 1);
          updateStudyList();
        }
        return;
      }
      if (key === 'Enter') {
        event.preventDefault();
        jumpToCue(studyMatches()[state.studySelected]);
        return;
      }
      if (key === 'Escape') {
        event.preventDefault();
        closePanel();
        return;
      }
      return;
    }

    if (withModifier) return;

    if (target.matches && target.matches('input[type="range"]')) {
      if (key === 'Escape') {
        event.preventDefault();
        settingsBack();
      }
      return;
    }
    if (target.closest && target.closest('button, a, [role="button"]') && (key === 'Enter' || key === ' ')) {
      return;
    }

    const lower = key.length === 1 ? key.toLowerCase() : key;

    if (key === 'F2') {
      event.preventDefault();
      togglePanel('settings');
      return;
    }
    if (key === 'F3') {
      event.preventDefault();
      togglePanel('tracks');
      return;
    }
    if (key === 'F4') {
      event.preventDefault();
      togglePanel('study');
      return;
    }
    if (key === 'F11') {
      event.preventDefault();
      toggleFullscreen();
      return;
    }
    if (lower === 'l') {
      event.preventDefault();
      togglePanel('playlist');
      return;
    }
    if (lower === 'f') {
      event.preventDefault();
      toggleFullscreen();
      return;
    }
    if (lower === 'm') {
      event.preventDefault();
      toggleMute();
      return;
    }
    if (key === ' ' || lower === 'k') {
      event.preventDefault();
      togglePlay();
      return;
    }

    if (key === 'Escape') {
      event.preventDefault();
      if (state.settingsEditing) {
        cancelInlineEdit();
      } else if (state.panel === 'settings' && state.settingsPage > 0) {
        settingsBack();
      } else if (state.panel) {
        closePanel();
      } else if (document.fullscreenElement === els.frame && document.exitFullscreen) {
        document.exitFullscreen().catch(() => {});
      } else if (state.pseudoFullscreen) {
        togglePseudoFullscreen();
      } else if (state.chromeVisible) {
        state.chromeVisible = false;
        clearHideTimer();
        updateChrome();
      } else {
        wake();
      }
      return;
    }

    if (state.panel === 'settings') {
      if (key === 'ArrowDown') {
        event.preventDefault();
        settingsMoveSelection(1);
      } else if (key === 'ArrowUp') {
        event.preventDefault();
        settingsMoveSelection(-1);
      } else if (key === 'ArrowRight') {
        event.preventDefault();
        if (state.settingsPage === 0) settingsOpenCategory(state.settingsRow);
        else {
          const rows = categoryRows(state.settingsPage - 1);
          const entry = rows[state.settingsRow];
          if (entry) adjustSetting(entry.index, 1);
        }
      } else if (key === 'ArrowLeft') {
        event.preventDefault();
        if (state.settingsPage === 0) {
          // Stay on the category list.
        } else {
          const rows = categoryRows(state.settingsPage - 1);
          const entry = rows[state.settingsRow];
          if (entry) adjustSetting(entry.index, -1);
        }
      } else if (key === 'Enter') {
        event.preventDefault();
        settingsEnterOrRight();
      }
      return;
    }

    if (state.panel === 'tracks') {
      if (key === 'ArrowLeft' || key === 'ArrowRight') {
        event.preventDefault();
        state.trackTab = state.trackTab === 0 ? 1 : 0;
        state.trackRow = state.trackTab === 0 ? state.audioTrack : (!state.subVisible ? 0 : state.subTrack + 1);
        renderTracks();
      } else if (key === 'ArrowDown' || key === 'ArrowUp') {
        event.preventDefault();
        const count = state.trackTab === 0 ? AUDIO_TRACKS.length : 3;
        state.trackRow = clamp(state.trackRow + (key === 'ArrowDown' ? 1 : -1), 0, count - 1);
        renderTracks();
      } else if (key === 'Enter') {
        event.preventDefault();
        const count = state.trackTab === 0 ? AUDIO_TRACKS.length : 3;
        state.trackRow = clamp(state.trackRow, 0, count - 1);
        applyTrackRow(state.trackTab, state.trackRow);
        renderTracks();
      }
      return;
    }

    if (state.panel === 'study') {
      if (key === 'Enter') {
        event.preventDefault();
        jumpToCue(studyMatches()[state.studySelected]);
      }
      return;
    }

    if (state.panel === 'playlist') {
      if (key === 'Enter') {
        event.preventDefault();
        closePanel(false);
        try {
          els.video.currentTime = 0;
        } catch (_error) {
          // ignore
        }
        state.started = true;
        renderStart();
        const promise = els.video.play();
        if (promise && typeof promise.catch === 'function') promise.catch(() => {});
        focusStage();
        wake();
      }
      return;
    }

    // Playback shortcuts when no panel is open.
    if (key === 'ArrowLeft') {
      event.preventDefault();
      seekBy(-5);
    } else if (key === 'ArrowRight') {
      event.preventDefault();
      seekBy(5);
    } else if (key === 'ArrowUp') {
      event.preventDefault();
      adjustVolume(0.05);
    } else if (key === 'ArrowDown') {
      event.preventDefault();
      adjustVolume(-0.05);
    } else if (key === 'Home') {
      event.preventDefault();
      try {
        els.video.currentTime = 0;
      } catch (_error) {
        // ignore
      }
      updateTimelineUi(true);
      wake();
    } else if (key === 'End') {
      event.preventDefault();
      try {
        els.video.currentTime = Math.max(0, videoDuration() - 0.1);
      } catch (_error) {
        // ignore
      }
      updateTimelineUi(true);
      wake();
    }
  });

  // --- video, fullscreen and resize events -----------------------------------
  function initVideo() {
    state.ready = true;
    try {
      els.video.currentTime = POSTER_TIME;
    } catch (_error) {
      // ignore
    }
    updateTimelineUi(true);
    const shouldPlay = state.pendingPlayOnLoad;
    state.pendingPlayOnLoad = false;
    if (shouldPlay) {
      const promise = els.video.play();
      if (promise && typeof promise.catch === 'function') promise.catch(() => {});
    } else {
      if (state.visibility !== 'never') state.chromeVisible = true;
      updateChrome();
      renderChrome();
    }
    ensureLoop();
  }

  els.video.addEventListener('loadedmetadata', initVideo);
  if (els.video.readyState >= 1) initVideo();

  els.video.addEventListener('play', () => {
    state.playing = true;
    state.started = true;
    renderStart();
    renderChrome();
    wake();
  });
  els.video.addEventListener('pause', () => {
    state.playing = false;
    clearHideTimer();
    if (state.visibility !== 'never') state.chromeVisible = true;
    renderChrome();
    updateChrome();
    ensureLoop();
  });
  els.video.addEventListener('seeking', () => updateTimelineUi(true));
  els.video.addEventListener('timeupdate', () => updateTimelineUi(false));
  els.video.addEventListener('error', () => {
    els.start.hidden = false;
    els.startLabel.textContent = 'Video unavailable';
    els.start.disabled = true;
  });

  document.addEventListener('fullscreenchange', () => {
    const active = document.fullscreenElement === els.frame;
    setFullscreenUi(active);
    if (active) focusStage();
    if (rec.video) recSync();
  });

  if (typeof ResizeObserver === 'function') {
    const resizeObserver = new ResizeObserver(() => fitStage());
    resizeObserver.observe(els.frame);
  }
  window.addEventListener('resize', fitStage);
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && state.onScreen) ensureLoop();
  });

  if (typeof IntersectionObserver === 'function') {
    const intersectionObserver = new IntersectionObserver(
      (entries) => {
        const entry = entries[entries.length - 1];
        state.onScreen = Boolean(entry && entry.isIntersecting);
        if (!state.onScreen) {
          clearHideTimer();
          if (state.playing) els.video.pause();
        } else {
          ensureLoop();
        }
      },
      { threshold: 0.05 }
    );
    intersectionObserver.observe(root);
  }

  motionQuery = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : null;
  reducedMotion = Boolean(motionQuery && motionQuery.matches);
  if (motionQuery && typeof motionQuery.addEventListener === 'function') {
    motionQuery.addEventListener('change', (event) => {
      reducedMotion = event.matches;
      ensureLoop();
    });
  }

  // --- demo mode (interactive recreation vs recorded native app) -------------
  const modeButtons = Array.from(document.querySelectorAll('[data-demo-mode]'));
  const panes = {
    interactive: document.querySelector('[data-demo-pane="interactive"]'),
    recording: document.querySelector('[data-demo-pane="recording"]'),
  };
  const rec = {
    frame: document.querySelector('[data-rec-frame]'),
    video: document.querySelector('[data-rec-video]'),
    overlay: document.querySelector('[data-rec-overlay]'),
    playBtn: document.querySelector('[data-rec-play]'),
    seek: document.querySelector('[data-rec-seek]'),
    time: document.querySelector('[data-rec-time]'),
    fsBtn: document.querySelector('[data-rec-fullscreen]'),
    scrubbing: false,
  };
  const recordingVideo = rec.video;

  function recSync() {
    if (!rec.video) return;
    const rawDuration = rec.video.duration;
    const duration = Number.isFinite(rawDuration) && rawDuration > 0 ? rawDuration : 12;
    const time = clamp(Number.isFinite(rec.video.currentTime) ? rec.video.currentTime : 0, 0, duration);
    const pct = duration > 0 ? (time / duration) * 100 : 0;
    if (!rec.scrubbing) rec.seek.value = String(pct);
    rec.seek.style.setProperty('--fill', `${pct.toFixed(2)}%`);
    rec.time.textContent = `${clock(time)} / ${clock(duration)}`;
    const playing = !rec.video.paused;
    rec.playBtn.innerHTML = playing ? ICONS.pause : ICONS.play;
    rec.playBtn.setAttribute('aria-label', playing ? 'Pause recording' : 'Play recording');
    rec.playBtn.setAttribute('title', playing ? 'Pause recording' : 'Play recording');
    rec.overlay.hidden = playing || time > 0.05;
    const fullscreen = document.fullscreenElement === rec.frame;
    rec.fsBtn.classList.toggle('is-open', fullscreen);
    rec.fsBtn.setAttribute('aria-label', fullscreen ? 'Exit fullscreen recording' : 'Fullscreen recording');
  }

  function recToggle() {
    if (!rec.video) return;
    if (rec.video.paused) {
      const promise = rec.video.play();
      if (promise && typeof promise.catch === 'function') promise.catch(() => {});
    } else {
      rec.video.pause();
    }
  }

  if (rec.video) {
    rec.video.addEventListener('loadedmetadata', recSync);
    rec.video.addEventListener('timeupdate', recSync);
    rec.video.addEventListener('seeked', recSync);
    rec.video.addEventListener('play', recSync);
    rec.video.addEventListener('pause', recSync);
    rec.video.addEventListener('click', recToggle);
    rec.overlay.addEventListener('click', (event) => {
      event.preventDefault();
      recToggle();
    });
    rec.playBtn.addEventListener('click', (event) => {
      event.preventDefault();
      recToggle();
    });
    rec.seek.addEventListener('pointerdown', () => {
      rec.scrubbing = true;
    });
    rec.seek.addEventListener('input', () => {
      const rawDuration = rec.video.duration;
      const duration = Number.isFinite(rawDuration) && rawDuration > 0 ? rawDuration : 12;
      const pct = clamp(Number(rec.seek.value), 0, 100);
      rec.seek.style.setProperty('--fill', `${pct.toFixed(2)}%`);
      const time = (pct / 100) * duration;
      rec.time.textContent = `${clock(time)} / ${clock(duration)}`;
      try {
        rec.video.currentTime = time;
      } catch (_error) {
        // ignore seek failure
      }
    });
    const endScrub = () => {
      if (!rec.scrubbing) return;
      rec.scrubbing = false;
      recSync();
    };
    rec.seek.addEventListener('change', endScrub);
    rec.seek.addEventListener('pointerup', endScrub);
    rec.seek.addEventListener('pointercancel', endScrub);
    rec.fsBtn.addEventListener('click', () => {
      if (document.fullscreenElement === rec.frame) {
        if (document.exitFullscreen) document.exitFullscreen().catch(() => {});
      } else if (typeof rec.frame.requestFullscreen === 'function') {
        rec.frame.requestFullscreen().catch(() => {});
      }
    });
    recSync();
  }

  function selectMode(mode, options = {}) {
    if (!panes[mode]) return;
    currentMode = mode;
    modeButtons.forEach((button) => {
      const active = button.dataset.demoMode === mode;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', active ? 'true' : 'false');
    });
    Object.keys(panes).forEach((name) => {
      if (panes[name]) panes[name].hidden = name !== mode;
    });
    if (mode === 'recording') {
      clearHideTimer();
      if (!els.video.paused) els.video.pause();
    } else {
      if (recordingVideo && !recordingVideo.paused) recordingVideo.pause();
      state.onScreen = true;
      window.requestAnimationFrame(() => {
        fitStage();
        ensureLoop();
      });
    }
    if (!options.silent) {
      if (mode === 'interactive') focusStage();
      announce(mode === 'recording' ? 'Recorded native app demo' : 'Interactive demo');
    }
  }

  modeButtons.forEach((button) => {
    button.addEventListener('click', () => selectMode(button.dataset.demoMode));
  });
  if (panes.recording && window.matchMedia && window.matchMedia('(max-width: 960px)').matches) {
    selectMode('recording', { silent: true });
  }

  // --- clip selector --------------------------------------------------------
  const clipButtons = Array.from(document.querySelectorAll('[data-demo-clip]'));

  function applyClipTitle() {
    const title = CLIPS[state.clip].title;
    titleSpans.forEach((span) => {
      span.textContent = title;
    });
    els.titleEl.title = title;
    state.titleWidths = null;
    marqueeStart = performance.now();
  }

  function applyClipButtons() {
    clipButtons.forEach((button) => {
      const active = Number(button.dataset.demoClip) === state.clip;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', active ? 'true' : 'false');
    });
  }

  function setClip(index, options = {}) {
    if (state.confirmOpen) return;
    const clip = CLIPS[index];
    if (!clip || index === state.clip) return;
    const wasPlaying = state.playing && !els.video.paused;
    state.clip = index;
    state.ready = false;
    state.pendingPlayOnLoad = wasPlaying;
    state.studySelected = 0;
    try {
      els.video.pause();
    } catch (_error) {
      // ignore
    }
    els.video.poster = clip.poster;
    els.sourceMp4.src = clip.mp4;
    els.sourceWebm.src = clip.webm;
    els.video.load();
    els.start.disabled = false;
    els.startLabel.textContent = 'Play demo';
    applyClipButtons();
    applyClipTitle();
    updateTimelineUi(true);
    renderChrome();
    if (state.panel === 'playlist') renderPlaylist();
    else if (state.panel === 'study') renderStudy();
    if (state.visibility !== 'never') state.chromeVisible = true;
    updateChrome();
    wake();
    ensureLoop();
    if (!options.silent) {
      announce(`Clip: ${clip.name}. ${clip.note}`);
      if (state.panel !== 'study') focusStage();
    }
  }

  clipButtons.forEach((button) => {
    button.addEventListener('click', () => {
      setClip(Number(button.dataset.demoClip));
    });
  });
  applyClipButtons();

  // --- external panel launchers ---------------------------------------------
  document.querySelectorAll('[data-demo-panel]').forEach((button) => {
    button.addEventListener('click', () => {
      const name = button.getAttribute('data-demo-panel');
      if (!name || state.confirmOpen) return;
      togglePanel(name);
      if (name === 'study') {
        window.requestAnimationFrame(() => {
          const input = els.studyPanel.querySelector('[data-study-input]');
          if (input) input.focus({ preventScroll: true });
        });
      } else {
        focusStage();
      }
    });
  });

  // --- initial paint ---------------------------------------------------------
  els.video.volume = state.volume;
  els.video.muted = false;
  applyTheme(state.theme);
  applyStageScale();
  applyFade();
  applySubtitleStyle();
  renderPanels();
  renderChrome();
  renderStart();
  updateChrome();
  updateTimelineUi(true);
  fitStage();
  window.requestAnimationFrame(fitStage);
  ensureLoop();
})();
