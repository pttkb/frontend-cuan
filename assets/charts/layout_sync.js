// @ts-check
/**
 * Lukis ulang kanvas gambar setelah skala harga chart menyesuaikan diri tanpa sentuhan user.
 *
 * Lightweight Charts baru menghitung ulang skala harga (autoscale) satu-dua frame setelah data
 * atau gambar diset dari Flutter. Kanvas gambar hanya dilukis ulang saat rentang waktu berubah
 * atau saat user menyentuh chart, jadi gambar tersimpan yang dikirim saat chart dibuka tergambar
 * di posisi skala lama sampai chart disentuh. `schedule()` memantau beberapa frame dan memanggil
 * `render` setiap kali `probe` (posisi harga uji) berubah.
 *
 * - Browser (tv_chart.html): `window.LayoutSync`
 * - Node (unit test):        `require('./layout_sync.js')`
 *
 * Unit test: `node --test "test/charts/*.test.js"` (dari folder cuan_app).
 */
(function (root) {
    'use strict';

    /**
     * @param {{
     *   requestFrame: (cb: () => void) => number,
     *   cancelFrame: (id: number) => void,
     *   probe: () => unknown,
     *   render: () => void,
     *   frames?: number,
     * }} options `probe` mengembalikan nilai yang berubah bila skala berubah (null = belum siap).
     */
    function createLayoutSync(options) {
        const total = options.frames ?? 60;
        /** @type {number | null} */
        let rafId = null;
        let left = 0;
        /** @type {unknown} */
        let last;

        function tick() {
            rafId = null;
            const value = options.probe();
            if (value !== null && value !== undefined && value !== last) {
                last = value;
                options.render();
            }
            if (--left > 0) rafId = options.requestFrame(tick);
        }

        return {
            /** Pantau `frames` frame berikutnya; dipanggil lagi = hitungan mulai dari awal. */
            schedule() {
                if (rafId !== null) options.cancelFrame(rafId);
                left = total;
                last = undefined;
                rafId = options.requestFrame(tick);
            },
        };
    }

    const LayoutSync = Object.freeze({ createLayoutSync });

    // @ts-ignore -- `module` hanya ada di Node (dipakai unit test).
    if (typeof module === 'object' && module.exports) {
        // @ts-ignore
        module.exports = LayoutSync;
    } else {
        /** @type {Record<string, unknown>} */ (root).LayoutSync = LayoutSync;
    }
})(typeof globalThis !== 'undefined' ? globalThis : this);
