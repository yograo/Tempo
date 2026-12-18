// A local, muted app recording. No analytics, storage, or remote scripts.
const video = document.querySelector('#app-preview');
const toggle = document.querySelector('.preview-toggle');
if (video && toggle) {
  const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const update = () => { toggle.textContent = video.paused ? 'Play preview' : 'Pause preview'; };
  const play = async () => {
    if (!video.getAttribute('src')) video.src = video.dataset.src;
    try { await video.play(); } catch { /* Autoplay may be blocked; keep Play available. */ }
    update();
  };
  toggle.hidden = false;
  toggle.addEventListener('click', () => { if (video.paused) void play(); else video.pause(); });
  video.addEventListener('play', update);
  video.addEventListener('pause', update);
  video.addEventListener('error', () => { toggle.hidden = true; video.removeAttribute('src'); video.load(); });
  motion.addEventListener('change', () => { if (motion.matches) video.pause(); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) video.pause(); });
  if (!motion.matches && !navigator.connection?.saveData) void play();
}
