import { sveltekit } from '@sveltejs/kit/vite';
import adapter from '@sveltejs/adapter-static';
export default {
  plugins: [sveltekit({ adapter: adapter({ fallback: 'index.html' }), alias: { $lib: 'src/lib' }, router: { type: 'hash' }, output: { bundleStrategy: 'inline' } })],
  // Minifying folds font-stretch percentages into the `font` shorthand, which browsers reject.
  build: { assetsInlineLimit: Infinity, cssMinify: false }
};
