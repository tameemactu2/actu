# Actuarial Science Club · King Saud University

Respond to Tameem in concise Saudi Arabic. Implement casual Arabic requests on isolated branches. Report changed paths, checks run, skipped checks and preview links. Never merge, enable automatic merge, publish to production or change production settings without explicit approval of the reviewed revision.

## Project map
Static HTML, CSS and classic browser scripts. No package install, compiler or build output. Serve the repository root. Vercel clean URLs omit trailing slashes. Preserve vercel.json routing, CSP and security headers.
- index.html and js/main.js list events and articles. about.html uses site content. js/menu.js controls navigation.
- event.html and article.html render detail content with DOMPurify 3.2.4 and js/gallery.js. Keep rich HTML sanitized and plain text escaped.
- js/site-content.js reads site_content. js/register.js opens the configured external registration URL when enabled. Preserve register_url, register_label and register_enabled. Do not submit real registrations.
- /host maps to host.html. js/admin.js handles Supabase Auth sessions, Quill 2.0.3 editors, previews, uploads and content management. Keep host out of public navigation. Authorization belongs in database policies.
- js/config.js initializes the Supabase JS v2 browser client. Current SUPABASE_URL and SUPABASE_ANON_KEY are client constants, not environment lookups. Never log credentials or add privileged keys to the client. Check variable names and scopes only. CDN dependencies and Google Fonts need network access for live rendering.

## Identity
Reuse assets and css/style.css tokens. Petrol #00292E, teal #0D4A4F, green #4CAF50, mint #B8F0C0, fresh #7CE285, offwhite #F4F4F1, slate #5E7377 and white. Radii 14px and 8px. Keep Arabic Tajawal and English Montserrat. Default lang=ar dir=rtl. Preserve English copy and mark English passages lang=en dir=ltr. Check mixed text, keyboard focus, reduced motion, galleries, mobile menu and forms at 320, 380, 390, 640, 820 and desktop widths. Compare with baseline.

## Data safety
Treat existing configuration as production even in previews. Use mocks or isolated test services for interactive checks. Never modify production accounts, registrations, storage or records. Do not run SQL during setup. Review supabase_setup.sql, supabase_security_lockdown.sql, supabase_add_images.sql, supabase_site_content.sql and supabase_register_button.sql together. Preserve RLS, is_host(), events, articles, site_content and event-images storage controls. Verify live policy state separately. Never assume README reflects deployed state.

## Development and validation
Cloud setup needs only Python 3 and Node for syntax checks. No install or build step. For static layout use python3 -m http.server 8000 --bind 127.0.0.1 and direct .html paths. Local server does not emulate Vercel. Block production API traffic in interactive tests.
Run from root in a clean checkout with Python assertions enabled:

```sh
set -e
git diff --check
git diff --cached --check
for f in js/*.js; do node --check "$f"; done
python3 - <<'PY'
from pathlib import Path
from html.parser import HTMLParser
import json
class Page(HTMLParser):
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == 'html':
            assert (a.get('lang'),a.get('dir')) == ('ar','rtl')
        for key in ('src','href'):
            url = (a.get(key) or '').split('#')[0].split('?')[0]
            if url and ':' not in url and not url.startswith('//'):
                assert Path(url.lstrip('/')).is_file(), url
for name in ('index','about','event','article','host'):
    Page().feed(Path(name+'.html').read_text(encoding='utf8'))
v = json.loads(Path('vercel.json').read_text())
assert v['cleanUrls'] and not v['trailingSlash']
assert 'Content-Security-Policy' in {h['key'] for h in v['headers'][0]['headers']}
print('5 pages and routing OK')
PY
```

Also test empty/error states, detail navigation, enabled and disabled registration, anonymous host login view, and isolated authorized edits. Never use real student data or send notifications.

## Delivery
Branch from current main, review diff and open a draft PR. Check automatic deployment triggers before pushing. Match preview commit to PR head, verify clean URLs, mobile layout and access boundaries. Record last healthy production revision and confirm production unchanged. Test from a fresh cloud task without local dependencies before declaring mobile readiness.
Before merge close abandoned PRs. After release obtain approval to restore a known healthy deployment and reconcile main via revert PR. Recheck affected pages. Code rollback does not reverse data changes. Stop and escalate any schema mismatch.
