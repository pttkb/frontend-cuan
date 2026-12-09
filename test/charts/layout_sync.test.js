// @ts-check
/**
 * Unit test assets/charts/layout_sync.js: gambar dilukis ulang setelah skala harga chart
 * menyesuaikan diri (autoscale) tanpa sentuhan user.
 *
 * Jalankan dari folder cuan_app:
 *   node --test "test/charts/*.test.js"
 */
const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const LayoutSync = require('../../assets/charts/layout_sync.js');

/** requestAnimationFrame palsu: frame dijalankan manual lewat `step()`. */
function fakeFrames() {
  /** @type {Map<number, () => void>} */
  const queue = new Map();
  let nextId = 1;
  return {
    /** @param {() => void} cb */
    request: (cb) => { const id = nextId++; queue.set(id, cb); return id; },
    /** @param {number} id */
    cancel: (id) => { queue.delete(id); },
    pending: () => queue.size,
    step() {
      const cbs = [...queue.values()];
      queue.clear();
      cbs.forEach((cb) => cb());
    },
  };
}

describe('createLayoutSync', () => {
  it('melukis ulang saat skala harga berubah beberapa frame setelah gambar diset', () => {
    const frames = fakeFrames();
    /** @type {string | null} */
    let scale = 'awal';
    let renders = 0;
    const sync = LayoutSync.createLayoutSync({
      requestFrame: frames.request,
      cancelFrame: frames.cancel,
      probe: () => scale,
      render: () => { renders++; },
      frames: 10,
    });

    sync.schedule(); // mis. setHorizontalLines dari Flutter saat chart dibuka
    frames.step();
    assert.equal(renders, 1, 'frame pertama selalu melukis');
    frames.step();
    assert.equal(renders, 1, 'skala tidak berubah: tidak melukis lagi');

    scale = 'setelah autoscale';
    frames.step();
    assert.equal(renders, 2, 'skala berubah: lukis ulang');
  });

  it('berhenti setelah jumlah frame habis', () => {
    const frames = fakeFrames();
    let scale = 0;
    let renders = 0;
    const sync = LayoutSync.createLayoutSync({
      requestFrame: frames.request,
      cancelFrame: frames.cancel,
      probe: () => scale,
      render: () => { renders++; },
      frames: 3,
    });
    sync.schedule();
    for (let i = 0; i < 3; i++) { scale++; frames.step(); }
    assert.equal(renders, 3);
    assert.equal(frames.pending(), 0);
    scale++;
    frames.step();
    assert.equal(renders, 3);
  });

  it('dijadwalkan lagi sebelum selesai: hitungan mulai dari awal, hanya satu frame antre', () => {
    const frames = fakeFrames();
    let renders = 0;
    const sync = LayoutSync.createLayoutSync({
      requestFrame: frames.request,
      cancelFrame: frames.cancel,
      probe: () => 'sama',
      render: () => { renders++; },
      frames: 5,
    });
    sync.schedule();
    sync.schedule();
    assert.equal(frames.pending(), 1);
    frames.step();
    assert.equal(renders, 1);
  });

  it('probe null (seri belum ada) tidak melukis', () => {
    const frames = fakeFrames();
    let renders = 0;
    const sync = LayoutSync.createLayoutSync({
      requestFrame: frames.request,
      cancelFrame: frames.cancel,
      probe: () => null,
      render: () => { renders++; },
      frames: 2,
    });
    sync.schedule();
    frames.step();
    frames.step();
    assert.equal(renders, 0);
  });
});
