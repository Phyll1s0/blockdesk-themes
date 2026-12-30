// No host requests or page-provided paths. Only a fixed file in this unpacked extension.
const fields = ['base', 'surface', 'ink', 'accent', 'signal'];
function palette(data) {
  const result = {};
  for (const phase of ['light', 'dark']) {
    const colors = data?.[phase];
    if (!colors || !fields.every(k => typeof colors[k] === 'string' && /^#[\da-f]{6}$/i.test(colors[k]))) return null;
    result[phase] = Object.fromEntries(fields.map(k => [k, colors[k]]));
  }
  return result;
}
chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (message !== 'colors' || sender.id !== chrome.runtime.id || sender.frameId !== 0 ||
      sender.origin !== 'https://www.google.com') return false;
  fetch(chrome.runtime.getURL('active.json'), {cache: 'no-store'})
    .then(r => r.ok ? r.json() : null).then(palette).then(reply, () => reply(null));
  return true;
});
