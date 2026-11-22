import { expect, test } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import { readFileSync } from 'node:fs';

// Never count test runs in the real analytics.
test.beforeEach(async ({ page }) => {
  await page.route(/cloudflareinsights\.com/, (route) => route.abort());
});

// Every page in the sitemap, so new guides are covered automatically.
const sitemap = readFileSync('dist/sitemap-0.xml', 'utf8');
const pages = [...sitemap.matchAll(/<loc>https:\/\/www\.app2it\.com([^<]*)<\/loc>/g)].map((match) => match[1]);

for (const path of pages) {
  test.describe(path, () => {
    test('has no automatic accessibility violations', async ({ page }) => {
      await page.goto(path);
      // Starlight's search button shows a keyboard hint beside its label, which this rule flags.
      const { violations } = await new AxeBuilder({ page })
        .exclude('button[data-open-modal]')
        .analyze();
      expect(violations.map((v) => `${v.id}: ${v.nodes[0].target}`)).toEqual([]);
    });

    for (const width of [320, 768, 1440]) {
      test(`doesn't scroll sideways at ${width}px`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await page.goto(path);
        const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
        expect(overflow).toBeLessThanOrEqual(0);
        // The fixed contents panel must keep every link on screen.
        const clipped = await page.evaluate(() =>
          [...document.querySelectorAll('.right-sidebar-panel a')].filter((link) => link.getBoundingClientRect().right > window.innerWidth + 1).length);
        expect(clipped).toBe(0);
      });
    }

    test('loads only Cloudflare analytics from other sites, and can be indexed', async ({ page }) => {
      const external = [];
      page.on('request', (request) => {
        const { hostname } = new URL(request.url());
        if (hostname !== 'localhost' && hostname !== 'static.cloudflareinsights.com') external.push(request.url());
      });
      await page.goto(path, { waitUntil: 'load' });
      expect(external).toEqual([]);
      await expect(page.locator('script[src="https://static.cloudflareinsights.com/beacon.min.js"][data-cf-beacon]')).toHaveCount(1);
      await expect(page.locator('meta[name="robots"][content*="noindex"]')).toHaveCount(0);
    });
  });
}

test('covers every guide', () => {
  expect(pages.filter((path) => path.startsWith('/docs/')).length).toBeGreaterThanOrEqual(41);
});

test('user and administrator guides say the code is not public yet', async ({ page }) => {
  for (const path of pages.filter((p) => /^\/docs\/(users|administrators)\//.test(p))) {
    await page.goto(path);
    await expect(page.locator('.sl-banner')).toContainText("The code isn't public yet");
  }
});

test('says the code is not public yet, and offers no install command', async ({ page }) => {
  for (const path of ['/', '/for-it/', '/security/', '/cost/']) {
    await page.goto(path);
    await expect(page.locator('.notice')).toContainText("The code isn't public yet");
    await expect(page.locator('body')).not.toContainText(/npm install|brew install|curl -/);
  }
});

test('the cost table adds up to the stated total', async ({ page }) => {
  await page.goto('/cost/');
  const cells = await page.locator('tbody td.num').allTextContents();
  const sum = cells.reduce((total, cell) => total + Number(cell.replace('$', '')), 0);
  const total = Number((await page.locator('tfoot td.num').textContent()).replace('$', ''));
  expect(sum.toFixed(2)).toBe(total.toFixed(2));
  await page.goto('/');
  await expect(page.locator('#cost')).toContainText('As little as about $7 a day');
  await expect(page.locator('#cost a[href="/cost/"]').first()).toBeVisible();
});
