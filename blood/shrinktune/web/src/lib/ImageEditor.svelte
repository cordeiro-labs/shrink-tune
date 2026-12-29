<script>
  import { app, frameOf, moveFrame, jobOf, save, removePicture } from './state.svelte.js';
  import { fmt, live, note, FORMATS } from './format.js';
  import { enter, shrinkAway } from './motion.js';
  let { pick } = $props();

  // Kept from the last picture while this view is leaving.
  let last;
  const pic = $derived(last = app.pictures[app.current] ?? last);
  const frame = $derived(pic && frameOf(pic, app.format));
  const job = $derived(pic && jobOf(pic));
  const busy = $derived(!!job && live(job));
  // A spinner that already showed stays for 300ms: it starts at 200ms, so a save ending before 500ms waits.
  let held = $state(null);
  $effect(() => {
    if (!busy) return;
    const target = job, start = performance.now();
    return () => {
      const elapsed = performance.now() - start;
      if (elapsed <= 200 || elapsed >= 500) return;
      held = target;
      setTimeout(() => { if (held === target) held = null; }, 500 - elapsed);
    };
  });
  const spinning = $derived(busy || (!!job && held === job));
  const saved = $derived(!spinning && job?.state === 'done');
  const nothing = $derived(!spinning && job?.state === 'kept');
  // The button says what happened: the same crop and quality would only make an identical copy.
  const idle = $derived(nothing ? 'Nothing to save' : job?.state === 'failed' ? 'Try again' : 'Save copy');
  // Busy and finished stay usable-looking; only the click is refused, so a second copy cannot be made.
  const locked = $derived(spinning || saved || nothing);
  const skipped = $derived(app.files.filter(f => f.tab === 'image' && f.state === 'unsupported'));
  let broken = $state(0);
  const status = $derived(
    !pic ? ''
    : broken === pic.id ? 'This picture cannot be shown. Original untouched'
    : spinning && !busy ? 'Saving…'
    : !job ? (frame ? 'Drag the frame to choose what stays. Drag the red corner to resize' : 'No cropping. Original untouched')
    : job.state === 'done' ? 'Saved a copy in your output folder. Original untouched'
    : job.state === 'waiting' && app.files.some(o => o !== job && live(o)) ? 'Waiting for the current conversion to finish'
    : job.state === 'duplicate' ? 'Already being saved' : note(job));

  let box;
  function loaded(event) { pic.ratio = event.target.naturalWidth / event.target.naturalHeight; }
  function grab(event) {
    if (event.button !== 0) return;
    event.preventDefault();
    const node = event.currentTarget, target = pic, key = app.format;
    node.focus();
    app.glide = false;
    const size = event.target.classList.contains('grip'), rect = box.getBoundingClientRect();
    const from = { ...frameOf(target, key) }, x = event.clientX, y = event.clientY;
    const move = e => {
      const dx = (e.clientX - x) / rect.width, dy = (e.clientY - y) / rect.height;
      moveFrame(target, key, from, size ? 0 : dx, size ? 0 : dy, size ? dx : 0);
    };
    const up = () => { removeEventListener('pointermove', move); removeEventListener('pointerup', up); };
    addEventListener('pointermove', move);
    addEventListener('pointerup', up);
  }
  function keys(event) {
    const step = event.shiftKey ? .05 : .01;
    const dx = { ArrowLeft: -step, ArrowRight: step }[event.key] || 0, dy = { ArrowUp: -step, ArrowDown: step }[event.key] || 0;
    const grow = { '+': step, '=': step, '-': -step }[event.key] || 0;
    if (!dx && !dy && !grow) return;
    event.preventDefault();
    app.glide = false;
    moveFrame(pic, app.format, { ...frame }, dx, dy, grow);
  }
  function choose(key) { app.glide = true; app.format = key; }
</script>

{#if pic}
  <div class="row" role="group" aria-label="Format" use:enter={0}>
    {#each Object.entries(FORMATS) as [key, f] (key)}
      <button class="btn" data-format={key} aria-pressed={key === app.format} onclick={() => choose(key)}>{f.label}</button>
    {/each}
    <button class="btn" data-pick style:margin-left="auto" onclick={pick}>Add pictures</button>
  </div>
  <div class="stage" use:enter={1}>
    <div class="pic" id="pic" bind:this={box}>
      {#key pic.id}
        <img id="shot" alt={pic.file.name} src={pic.url} onload={loaded} onerror={() => broken = pic.id}>
      {/key}
      {#if frame}
        <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
        <div id="frame" class="frame {FORMATS[app.format].mark ?? ''}" class:glide={app.glide} tabindex="0" role="group"
             aria-label="Crop frame. Arrow keys move, plus and minus resize" onpointerdown={grab} onkeydown={keys}
             style:left="{frame.x * 100}%" style:top="{frame.y * 100}%" style:width="{frame.w * 100}%" style:height="{frame.h * 100}%">
          <i class="grip"></i>
        </div>
      {/if}
    </div>
  </div>
  <div class="row thumbs" id="thumbs" use:enter={2}>
    {#each app.pictures as p, i (p.id)}
      <span class="thumb" out:shrinkAway>
        <button class="pick" data-thumb={i} aria-pressed={i === app.current} title={p.file.name} onclick={() => app.current = i}><img alt={p.file.name} src={p.url}></button>
        <button class="btn-remove" data-remove={i} aria-label="Remove {p.file.name}" onclick={() => removePicture(p.id)}><svg class="icon" viewBox="0 0 16 16" aria-hidden="true"><path d="M5 5l6 6M11 5l-6 6"/></svg></button>
      </span>
    {/each}
  </div>
  <div class="row" use:enter={3}>
    <label for="quality">Quality</label>
    <input type="range" id="quality" min="40" max="95" value={app.quality} oninput={e => app.quality = +e.target.value}>
    <span class="num" id="percent">{app.quality}%</span>
    <span class="size" id="size">{#if saved}<s>{fmt(pic.file.size)}</s>{fmt(parseInt(job.detail))}{:else}{fmt(pic.file.size)}{/if}</span>
    <span class="note" id="px">{FORMATS[app.format].px}</span>
    <button class="btn btn-primary save" class:is-busy={spinning} class:is-done={saved} id="save" data-save style:margin-left="auto" aria-busy={spinning} aria-disabled={locked}
            disabled={!pic.ratio || app.missing || app.unusable} onclick={() => { if (!locked) save(pic); }}>
      <span class="btn-label btn-idle">{idle}</span>
      <span class="btn-label btn-busy"><i class="spin"></i>Saving…</span>
      <span class="btn-label btn-done">{#if saved}<svg class="icon" viewBox="0 0 16 16" aria-hidden="true"><path pathLength="1" d="M3 8.5l3.5 3.5L13 4.5"/></svg>{/if}Saved</span>
    </button>
  </div>
  <div class="note" class:ok={saved} class:bad={job?.state === 'failed'} id="status" aria-live="polite">{status}</div>
  <div id="skipped" role="status">{#each skipped as f, i (i)}<div class="note">{f.name}: {note(f)}</div>{/each}</div>
{/if}
