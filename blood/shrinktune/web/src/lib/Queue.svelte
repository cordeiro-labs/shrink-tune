<script>
  import { flip } from 'svelte/animate';
  import { app, clearFinished, retry, cancel } from './state.svelte.js';
  import { fmt, live, note } from './format.js';
  import { enter, slideAway } from './motion.js';
  import Empty from './Empty.svelte';
  let { tab, pick } = $props();

  const rows = $derived(app.files.map((f, id) => ({ f, id })).filter(({ f }) => f.tab === tab && f.state !== 'duplicate' && f.state !== 'gone'));
</script>

<ul id="list" data-queue={tab}>
  {#each rows as { f, id }, order (id)}
    <li data-row={id} class={f.state === 'checking' ? 'working' : f.state} class:fresh={f.fresh}
        use:enter={order} out:slideAway animate:flip={{ duration: 200 }}>
      <span class="name" title={f.name}>{f.name}</span>
      <span class="size">
        {#if f.state !== 'done'}{fmt(f.bytes)}{:else if f.tab === 'mp3'}{fmt(parseInt(f.detail))}{:else}<s>{fmt(f.bytes)}</s>{fmt(parseInt(f.detail))}{/if}
      </span>
      <div class="track">
        <div class="ghost" style:width="100%"></div>
        <!-- A new bar when converting starts, so it grows from empty instead of shrinking from full. -->
        {#key f.state === 'working'}<div class="bar" style:width="{f.state === 'working' ? 100 * f.p : 100}%"></div>{/key}
        {#if f.state === 'working'}<div class="head" style:left="{100 * f.p}%"></div>{/if}
      </div>
      <span class="note">{note(f)}</span>
      {#if live(f)}<button class="x" data-cancel={id} onclick={() => cancel(id)}>Cancel</button>
      {:else if f.state === 'failed'}<button class="x" data-retry={id} onclick={() => retry(id)}>Try again</button>
      {:else}<span></span>{/if}
    </li>
  {/each}
</ul>
{#if rows.length}
  <div class="row" use:enter={2}>
    <button class="btn" data-pick onclick={pick}>Add more</button>
    <button class="btn" data-clear onclick={clearFinished}>Clear finished</button>
  </div>
{:else}
  <Empty {tab} {pick} />
{/if}
