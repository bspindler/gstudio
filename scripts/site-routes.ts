// Routes of the dev server's shelf site that are worth testing without starting the whole server.
import { serveStatic } from '@hono/node-server/serve-static';
import type { Hono } from 'hono';

/** The home page's fonts (SIL OFL, see scripts/site/fonts/SOURCES.md) and game pictures. '_site' can't clash with a game slug. `scriptsRoot` is scripts/ relative to the cwd. */
export function mountSiteFiles(site: Hono, scriptsRoot: string): void {
  for (const folder of ['fonts', 'shots']) site.use(`/_site/${folder}/*`, serveStatic({ root: scriptsRoot, rewriteRequestPath: (p) => p.replace(/^\/_site/, '/site') }));
}
