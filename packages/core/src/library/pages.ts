// HTML transforms for the GitHub Pages test-build site: hidden from search engines, collects nothing,
// and every game is labelled as a test build.
const NOINDEX = '<meta name="robots" content="noindex">';
const NO_INGEST = "<script>window.STUDIO_CONFIG={endpoint:''}</script>";
const BADGE =
  '<div id="studio-test-badge" style="position:fixed;right:8px;bottom:8px;z-index:2147483647;padding:4px 10px;' +
  'border-radius:999px;background:#000c;color:#fff;font:600 12px sans-serif;pointer-events:none">test build</div>';

/** Adds noindex, the no-ingest config (before any game script) and the corner badge. Idempotent. */
export function pagesGameHtml(html: string): string {
  let out = html;
  if (!out.includes('id="studio-test-badge"')) {
    out = /<\/body>/i.test(out) ? out.replace(/<\/body>/i, () => `${BADGE}</body>`) : out + BADGE;
  }
  // Each insert has its own guard, so a game that already has one of them still gets the others.
  const head = (out.includes(NOINDEX) ? '' : NOINDEX) + (out.includes(NO_INGEST) ? '' : NO_INGEST);
  if (head) {
    out = /<head[^>]*>/i.test(out) ? out.replace(/<head[^>]*>/i, (m) => m + head) : head + out;
  }
  return out;
}
