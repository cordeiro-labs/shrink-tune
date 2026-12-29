<script>
  import { enter } from './motion.js';
  let { tab, pick } = $props();
  const TEXT = {
    video: ['Drop videos here', 'One or many. Each gets smaller, is checked, and lands in your output folder. Your originals stay where they are.', 'Choose videos'],
    mp3: ['Drop to make MP3', 'Videos or songs become MP3 files for the radio, in a Radio folder. Your originals stay where they are.', 'Choose files'],
    image: ['Drop pictures here', 'Make them lighter, or cut a LinkedIn banner, a YouTube banner or an avatar. Your originals stay where they are.', 'Choose pictures']
  };
</script>

<div class="empty">
  <h2 use:enter={0}>{TEXT[tab][0]}</h2>
  <div class="squeeze" use:enter={1}></div>
  <p use:enter={2}>{TEXT[tab][1]}</p>
  <button class="btn btn-primary" data-pick use:enter={3} onclick={pick}>{TEXT[tab][2]}</button>
</div>
