# ffmpeg.wasm assets

These files are vendored so web video export works on static hosting such as
GitHub Pages without cross-origin isolation headers.

| File | Source | Version |
|------|--------|---------|
| `ffmpeg.min.js` | [`@ffmpeg/ffmpeg`](https://www.npmjs.com/package/@ffmpeg/ffmpeg) | 0.11.6 |
| `ffmpeg-core.js` | [`@ffmpeg/core-st`](https://www.npmjs.com/package/@ffmpeg/core-st) | 0.11.1 |
| `ffmpeg-core.wasm` | [`@ffmpeg/core-st`](https://www.npmjs.com/package/@ffmpeg/core-st) | 0.11.1 |

`ffmpeg-core-st` is the single-threaded build, which does not require
`SharedArrayBuffer`.

`ffmpeg-core.worker.js` is an empty placeholder that prevents ffmpeg.wasm from
requesting a worker file that the single-threaded core never uses.
