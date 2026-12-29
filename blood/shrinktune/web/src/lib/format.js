export const fmt = bytes => {
  const mb = bytes / 1048576;
  if (mb < 0.1) return Math.max(1, Math.round(bytes / 1024)) + ' KB';
  return mb >= 1024 ? (mb / 1024).toFixed(2) + ' GB' : (mb >= 10 ? Math.round(mb) : mb.toFixed(1)) + ' MB';
};
export const extension = name => name.split('.').pop().toLowerCase();
export const live = f => ['waiting', 'sampling', 'working', 'checking'].includes(f.state);

const VIDEO = ['mp4', 'mkv', 'avi', 'mov', 'wmv', 'webm', 'flv', 'm4v'];
export const KINDS = {
  video: VIDEO,
  mp3: VIDEO.concat(['mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg', 'opus', 'wma']),
  image: ['jpg', 'jpeg', 'png', 'webp', 'bmp']
};
export const FORMATS = {
  light: { label: 'Just lighter', px: 'same size' },
  linkedin: { label: 'LinkedIn banner', px: '1584 × 396', r: 4 },
  youtube: { label: 'YouTube banner', px: '2560 × 1440', r: 16 / 9, mark: 'safe' },
  avatar: { label: 'Avatar', px: '800 × 800', r: 1, mark: 'circle' }
};
const WRONG = { video: 'Not a video file. Skipped', mp3: 'No sound in this kind of file. Skipped', image: 'Not a picture. Skipped' };

// What the program reported doing with the original, never what the box says.
function fate(f) {
  const what = f.detail.split(';')[1];
  if (f.tab === 'mp3') return 'Saved in Radio';
  const cut = Math.round((1 - parseInt(f.detail) / f.bytes) * 100), saved = cut > 0 ? `Saved, ${cut}% smaller` : 'Saved';
  return saved + (!what ? '. Original untouched' : what === 'recycled' ? '. Original moved to Recycle Bin' : '. Original kept: ' + what);
}
export function note(f) {
  return {
    waiting: 'Waiting', sampling: 'Testing whether it would get smaller', working: 'Converting ' + Math.round(f.p * 100) + '%', checking: 'Checking the new file',
    done: f.state === 'done' ? fate(f) : '', kept: 'Would not get smaller. Original kept, nothing written',
    already: f.tab === 'mp3' ? 'Already in Radio. Nothing written' : 'Already converted. Nothing written', failed: 'Failed: ' + f.detail + '. Original untouched',
    cancelled: 'Cancelled. Original untouched', duplicate: 'Already in the list', unsupported: WRONG[f.tab]
  }[f.state];
}
