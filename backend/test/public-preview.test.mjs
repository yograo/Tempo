import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { runInNewContext } from 'node:vm';
import { test } from 'node:test';

const source = await readFile('../release/web/preview.js', 'utf8');
function preview({ reducedMotion = false, saveData = false, blocked = false } = {}) {
  const video = new EventTarget();
  Object.assign(video, { paused: true, dataset: { src: 'assets/app-preview.mp4' }, getAttribute: () => video.src,
    play: async () => { if (blocked) throw new Error('Autoplay denied'); video.paused = false; video.dispatchEvent(new Event('play')); },
    pause: () => { video.paused = true; video.dispatchEvent(new Event('pause')); },
    removeAttribute: () => { delete video.src; }, load: () => {} });
  const toggle = Object.assign(new EventTarget(), { hidden: true, textContent: 'Play preview' });
  const motion = Object.assign(new EventTarget(), { matches: reducedMotion });
  const document = Object.assign(new EventTarget(), { hidden: false, querySelector: selector => selector === '#app-preview' ? video : toggle });
  runInNewContext(source, { document, window: { matchMedia: () => motion }, navigator: { connection: { saveData } } });
  return { video, toggle, motion, document };
}
test('preview plays silently through the native video element and can be paused/resumed', async () => {
  const { video, toggle } = preview();
  await Promise.resolve();
  assert.equal(video.src, 'assets/app-preview.mp4');
  assert.equal(video.paused, false);
  assert.equal(toggle.textContent, 'Pause preview');
  toggle.dispatchEvent(new Event('click'));
  assert.equal(video.paused, true);
  assert.equal(toggle.textContent, 'Play preview');
  toggle.dispatchEvent(new Event('click'));
  await Promise.resolve();
  assert.equal(video.paused, false);
});
test('reduced motion and data-saving keep a still poster without loading video until requested', async () => {
  for (const options of [{ reducedMotion: true }, { saveData: true }]) {
    const { video, toggle } = preview(options);
    assert.equal(video.src, undefined);
    assert.equal(video.paused, true);
    assert.equal(toggle.hidden, false);
    toggle.dispatchEvent(new Event('click'));
    await Promise.resolve();
    assert.equal(video.paused, false);
  }
});
test('preference changes and hidden tabs pause playback; denied autoplay keeps a Play action', async () => {
  const { video, motion, document } = preview();
  await Promise.resolve();
  motion.matches = true; motion.dispatchEvent(new Event('change'));
  assert.equal(video.paused, true);
  await video.play();
  document.hidden = true; document.dispatchEvent(new Event('visibilitychange'));
  assert.equal(video.paused, true);
  const blocked = preview({ blocked: true });
  await Promise.resolve(); await Promise.resolve();
  assert.equal(blocked.toggle.textContent, 'Play preview');
  assert.equal(blocked.video.paused, true);
});
