// The owner wants motion even with Windows animations off, so nothing here checks reduced motion.
import { cubicOut, cubicIn } from 'svelte/easing';

/** Entrance on mount, in sequence. Runs on the first screen too, unlike an intro transition. */
export function enter(node, order = 0) {
  node.animate([{ opacity: 0, translate: '0 16px' }, { opacity: 1, translate: '0 0' }],
    { duration: 250, delay: Math.min(order * 40, 300), easing: 'cubic-bezier(.2,0,0,1)', fill: 'backwards' });
}
export const pageIn = (node, { side }) => ({
  duration: 250, easing: cubicOut,
  css: (t, u) => `opacity:${t};translate:${side() * 48 * u}px 0;scale:${1 - .02 * u}`
});
export const pageOut = (node, { side }) => ({
  duration: 150, easing: cubicIn,
  css: (t, u) => `opacity:${t};translate:${-side() * 48 * u}px 0;scale:${1 - .04 * u}`
});
// The leaving row also gives up its space, so what is below moves up with it instead of jumping.
export function slideAway(node) {
  const style = getComputedStyle(node), top = parseFloat(style.paddingTop), bottom = parseFloat(style.paddingBottom), height = node.offsetHeight;
  return {
    duration: 150, easing: cubicOut,
    css: (t, u) => `opacity:${t};translate:${48 * u}px 0;height:${t * height}px;padding-top:${t * top}px;padding-bottom:${t * bottom}px;box-sizing:border-box;overflow:hidden;min-height:0`
  };
}
export const shrinkAway = () => ({ duration: 150, easing: cubicOut, css: t => `opacity:${t};scale:${.4 + .6 * t}` });

/** The page that is leaving must not answer to ids any more. */
export function retire(event) {
  const node = event.target;
  node.classList.add('leaving-page');
  node.removeAttribute('id');
  node.querySelectorAll('[id]').forEach(el => el.removeAttribute('id'));
}
