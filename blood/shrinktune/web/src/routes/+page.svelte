<script>
  import { onMount, flushSync, tick } from 'svelte';
  import { app, add, receive, show, post, TABS } from '$lib/state.svelte.js';
  import { fmt, live, note, KINDS } from '$lib/format.js';
  import { enter, pageIn, pageOut, retire } from '$lib/motion.js';
  import Queue from '$lib/Queue.svelte';
  import ImageEditor from '$lib/ImageEditor.svelte';
  import Empty from '$lib/Empty.svelte';

  // What each choice does, in the owner's words. H.264 saves much less than AV1 at the same quality.
  const NAMES = [['light', 'Light'], ['medium', 'Medium'], ['strong', 'Strong']];
  const HINTS = {
    av1: ['Looks the same. Small saving', 'Hard to notice. About half the size', 'Softer picture. About a third of the size'],
    h264: ['Looks the same. Downloaded videos may not shrink', 'Hard to notice. A little smaller', 'Softer picture. Often a bit over half the size']
  };
  const LEVELS = $derived(NAMES.map(([value, text], i) => [value, text, HINTS[app.codec][i]]));
  const RATES = [['128', 'Radio safe · 128', 'About 1 MB per minute. The safest for very old radios'], ['192', 'Better · 192', 'About 1.4 MB per minute. Try one file on your radio first']];
  const choice = $derived(app.tab === 'video' ? { key: 'level', label: 'Compression', list: LEVELS } : app.tab === 'mp3' ? { key: 'rate', label: 'Quality', list: RATES } : null);
  function set(key, value) { app[key] = value; post(key + ':' + value); }

  let picker;
  const side = () => app.side;
  const done = $derived(app.files.filter(f => f.tab === 'video' && f.state === 'done'));
  const smaller = $derived(done.reduce((a, f) => a + f.bytes - parseInt(f.detail), 0));
  const left = $derived(app.files.filter(f => f.tab === 'video' && live(f)).length);
  const path = $derived(app.tab === 'mp3' ? app.folder + '\\Radio' : app.folder);
  const baseName = $derived(app.folder.replace(/[\\/]+$/, '').split(/[\\/]/).pop() || app.folder);
  const shortPath = $derived(app.tab === 'mp3' ? (baseName ? baseName + '\\Radio' : 'Radio') : baseName);
  const skipped = $derived(app.files.filter(f => f.tab === 'image' && f.state === 'unsupported'));
  const hasOptions = $derived(!!choice && !app.missing);

  let optionsOpen = $state(false);
  let optionsBtn = $state(), panel = $state();
  let tipOpen = $state(false);
  let tipPinned = false, tipShowTimer, tipHideTimer;

  // The card belongs to the options of the current tab; never leave it blocking the page.
  $effect(() => { if (!hasOptions && optionsOpen) optionsOpen = false; });

  function openOptions() {
    if (!hasOptions || optionsOpen) return;
    optionsOpen = true;
    tick().then(() => panel?.querySelector('[data-close-options]')?.focus({ preventScroll: true }));
  }
  async function closeOptions(restore = true) {
    if (!optionsOpen) return;
    optionsOpen = false;
    if (restore) {
      await tick();
      optionsBtn?.focus({ preventScroll: true });
    }
  }
  function maskClick(e) { if (e.target === e.currentTarget) closeOptions(true); }
  function toggleRecycle() {
    app.recycle = !app.recycle;
    post('recycle:' + (app.recycle ? 1 : 0));
  }
  function tipEnter() {
    clearTimeout(tipHideTimer);
    if (tipOpen) return;
    clearTimeout(tipShowTimer);
    tipShowTimer = setTimeout(() => { tipOpen = true; }, 500);
  }
  function tipLeave() {
    clearTimeout(tipShowTimer);
    if (!tipOpen || tipPinned) return;
    clearTimeout(tipHideTimer);
    tipHideTimer = setTimeout(() => { if (!tipPinned) tipOpen = false; }, 100);
  }
  function tipFocus() { clearTimeout(tipShowTimer); clearTimeout(tipHideTimer); tipOpen = true; }
  function tipBlur() { clearTimeout(tipShowTimer); if (!tipPinned) tipOpen = false; }
  function tipClick(e) {
    e.stopPropagation();
    if (tipOpen && tipPinned) { tipPinned = false; tipOpen = false; }
    else { tipPinned = true; clearTimeout(tipShowTimer); tipOpen = true; }
  }
  function windowClick(e) {
    if (!tipPinned || (e.target instanceof Element && e.target.closest('.chip'))) return;
    tipPinned = false; tipOpen = false; clearTimeout(tipHideTimer);
  }
  function onKeys(e) {
    if (e.key === 'Escape') {
      if (optionsOpen) { e.preventDefault(); closeOptions(true); return; }
      if (tipOpen) { tipPinned = false; tipOpen = false; }
      return;
    }
    if (e.key !== 'Tab' || !optionsOpen || !panel) return;
    const items = [...panel.querySelectorAll('button, input:not([disabled])')];
    if (!items.length) { e.preventDefault(); return; }
    const first = items[0], last = items[items.length - 1], outside = !panel.contains(document.activeElement);
    if (e.shiftKey ? (document.activeElement === first || outside) : (document.activeElement === last || outside)) {
      e.preventDefault();
      (e.shiftKey ? last : first).focus();
    }
  }
  function showTab(next) {
    optionsOpen = false;
    tipPinned = false; tipOpen = false;
    clearTimeout(tipShowTimer); clearTimeout(tipHideTimer);
    show(next);
  }

  function pick() { picker.accept = KINDS[app.tab].map(x => '.' + x).join(','); picker.click(); }
  function picked() { add(picker.files); picker.value = ''; }
  function tabKeys(event) {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    showTab(TABS[(TABS.indexOf(app.tab) + (event.key === 'ArrowRight' ? 1 : 2)) % 3]);
    flushSync();
    document.querySelector(`[data-tab=${app.tab}]`).focus();
  }
  let depth = 0;
  const veil = on => document.body.classList.toggle('dragging', on);
  function dragenter(e) { e.preventDefault(); depth++; veil(true); }
  function dragleave() { if (--depth <= 0) { depth = 0; veil(false); } }
  function drop(e) { e.preventDefault(); depth = 0; veil(false); add(e.dataTransfer.files); }

  onMount(() => {
    const listen = e => receive(e.data);
    window.chrome?.webview?.addEventListener('message', listen);
    // What the window tests read. The page loads nothing from outside, so this exposes nothing new.
    Object.assign(window, { files: app.files, pictures: app.pictures, live, draw: () => flushSync(), host: window.chrome?.webview, $: id => document.getElementById(id) });
    Object.defineProperty(window, 'folder', { configurable: true, get: () => app.folder, set: v => { app.folder = v; flushSync(); } });
    post('ready');
    return () => window.chrome?.webview?.removeEventListener('message', listen);
  });
</script>

<svelte:window ondragenter={dragenter} ondragover={e => e.preventDefault()} ondragleave={dragleave} ondrop={drop} oncontextmenu={e => e.preventDefault()} onclick={windowClick} onkeydown={onKeys} />

<div class="win">
  <header inert={optionsOpen ? '' : undefined}>
    <h1>Shrink<span>Tune</span></h1>
    <div class="right">
      <div class="sum" id="sum" aria-live="polite">
        {#if app.tab === 'video' && done.length}<b>{fmt(smaller)} smaller</b>{done.length} converted{left ? `, ${left} to go` : ''}{/if}
      </div>
      <nav class="tabs" role="tablist">
        <i id="pill" style:transform="translateX({TABS.indexOf(app.tab) * 100}%)"></i>
        {#each [['video', 'Video'], ['mp3', 'MP3'], ['image', 'Image']] as [key, label] (key)}
          <button role="tab" data-tab={key} aria-selected={app.tab === key} tabindex={app.tab === key ? 0 : -1} onclick={() => showTab(key)} onkeydown={tabKeys}>{label}</button>
        {/each}
      </nav>
    </div>
  </header>
  <div class="pages" inert={optionsOpen ? '' : undefined}>
    {#key app.tab}
      {@const tab = app.tab}
      <main id="main" in:pageIn={{ side }} out:pageOut={{ side }} onoutrostart={retire}>
        {#if tab !== 'image'}
          <Queue {tab} {pick} />
        {:else if app.pictures.length}
          <ImageEditor {pick} />
        {:else}
          <Empty {tab} {pick} />
          {#each skipped as f, i (i)}<div class="note">{f.name}: {note(f)}</div>{/each}
        {/if}
      </main>
    {/key}
  </div>
  <footer inert={optionsOpen ? '' : undefined}>
    {#key app.tab}
      <div class="footrow" id="foot" use:enter={0}>
        {#if app.missing}
          <span>ffmpeg is not installed. In PowerShell run: <code>winget install Gyan.FFmpeg</code></span>
        {:else}
          <div class="dest">
            <span class="lbl">{app.unusable ? 'Cannot write to' : 'Save to'}</span>
            <span class="chip">
              <svg class="ico" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 5.5A1.5 1.5 0 0 1 3.5 4h2.6l1.4 1.5h5A1.5 1.5 0 0 1 14 7v4.5A1.5 1.5 0 0 1 12.5 13h-9A1.5 1.5 0 0 1 2 11.5z"/></svg>
              <span class="fname" title={path}>{shortPath}</span>
              <button type="button" class="info" aria-label="Show full folder path" aria-describedby="tip-path" aria-expanded={tipOpen}
                      onpointerenter={tipEnter} onpointerleave={tipLeave} onfocus={tipFocus} onblur={tipBlur} onclick={tipClick}>
                <svg class="ico" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.25"/><path d="M8 7.2v3.4"/><path d="M8 5.2h.01"/></svg>
              </button>
              <span class="tip{tipOpen ? ' open' : ''}" id="tip-path" role="tooltip">{path}</span>
            </span>
          </div>
          <div class="acts">
            {#if choice}
              <button type="button" class="btn with-icon" data-options aria-haspopup="dialog" aria-expanded={optionsOpen} aria-controls="options-panel" bind:this={optionsBtn} onclick={openOptions}>
                <svg class="icon" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 5h1.5M6.5 5h7.5M2 11h7.5M12.5 11h1.5"/><circle cx="5" cy="5" r="1.75"/><circle cx="11" cy="11" r="1.75"/></svg>Options
              </button>
            {/if}
            <button type="button" class="btn" data-choose onclick={() => post('choose')}>Change folder</button>
            {#if !app.unusable}<button type="button" class="btn" data-open onclick={() => post(app.tab === 'mp3' ? 'open:radio' : 'open')}>Open folder</button>{/if}
          </div>
        {/if}
      </div>
    {/key}
  </footer>
  {#if hasOptions}
    <!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
    <div class="mask{optionsOpen ? ' open' : ''}" role="presentation" onclick={maskClick}>
      <div class="card" id="options-panel" bind:this={panel} role="dialog" aria-modal="true" aria-labelledby="options-title" inert={!optionsOpen ? '' : undefined}>
        <div class="card-head">
          <h2 class="card-title" id="options-title">Options</h2>
          <button type="button" class="icon-btn" data-close-options aria-label="Close options" onclick={() => closeOptions(true)}>
            <svg class="ico" viewBox="0 0 16 16" aria-hidden="true"><path d="M4 4l8 8M12 4l-8 8"/></svg>
          </button>
        </div>
        <div class="opts">
          <div class="opt">
            <span class="opt-title">{choice.label}</span>
            <div class="seg" role="group" aria-label={choice.label}>
              {#each choice.list as [value, text] (value)}
                <button type="button" {...{ ['data-' + choice.key]: value }} aria-pressed={app[choice.key] === value} onclick={() => set(choice.key, value)}>{text}</button>
              {/each}
            </div>
            <p class="hint" id="opts-hint" aria-live="polite">{choice.list.find(c => c[0] === app[choice.key])[2]}</p>
          </div>
          {#if app.tab === 'video'}
            <div class="opt">
              <span class="opt-title">Format</span>
              <span class="radios" role="radiogroup" aria-label="Format">
                {#each [['av1', 'Smaller (AV1)'], ['h264', 'Plays anywhere (H.264)']] as [value, text] (value)}
                  <label class="radio"><input type="radio" name="codec" {value} checked={app.codec === value} onchange={() => { app.codec = value; post('codec:' + value); }}>{text}</label>
                {/each}
              </span>
            </div>
            <div class="opt">
              <div class="switch-row">
                <label class="lbl" id="recycle-lbl" for="recycle-sw">Move originals to Recycle Bin after conversion</label>
                <button type="button" id="recycle-sw" class="switch" role="switch" aria-checked={app.recycle} aria-labelledby="recycle-lbl" data-recycle onclick={toggleRecycle}><span></span></button>
              </div>
            </div>
          {/if}
        </div>
      </div>
    </div>
  {/if}
  <div class="veil"><b>{ { video: 'Drop to', mp3: 'Drop for', image: 'Drop to' }[app.tab] }<br>{ { video: 'shrink', mp3: 'MP3', image: 'crop' }[app.tab] }</b></div>
</div>
<input type="file" id="picker" multiple hidden bind:this={picker} onchange={picked}>
