// Browser safeguards. Database RLS and Storage policies remain authoritative.
function publicLink(value) {
  if (typeof value !== 'string' || !/^https?:\/\//i.test(value.trim())) return '';
  try {
    const url = new URL(value.trim());
    return url.username || url.password ? '' : url.href;
  } catch {
    return '';
  }
}

function cleanRichText(value) {
  if (!window.DOMPurify?.isSupported) throw new Error('Sanitizer unavailable');
  return window.DOMPurify.sanitize(String(value ?? ''), {
    USE_PROFILES: { html: true },
    FORBID_TAGS: ['form', 'input', 'button', 'textarea', 'select', 'style', 'iframe', 'object', 'embed'],
    FORBID_ATTR: ['autofocus', 'name', 'id']
  });
}

async function hasHostAccess(client) {
  try {
    const { data, error } = await client.rpc('is_host');
    return !error && data === true;
  } catch {
    return false;
  }
}

async function imageExtension(file) {
  if (!file || file.size < 12 || file.size > 5 * 1024 * 1024) return '';
  const bytes = new Uint8Array(await file.slice(0, 12).arrayBuffer());
  const matches = (signature, offset = 0) => signature.every((v, i) => bytes[offset + i] === v);
  if (file.type === 'image/jpeg' && matches([255, 216, 255])) return 'jpg';
  if (file.type === 'image/png' && matches([137, 80, 78, 71, 13, 10, 26, 10])) return 'png';
  if (file.type === 'image/webp' && matches([82, 73, 70, 70]) && matches([87, 69, 66, 80], 8)) return 'webp';
  return '';
}
