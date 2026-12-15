const { test, expect } = require('@playwright/test');

test('basic page load and search', async ({ page }) => {
  await page.goto('http://localhost:8080/www/index.html');
  await expect(page.locator('body')).toBeVisible();
  const search = page.locator('#search-input, input[placeholder*="beach" i], input[type="search"]').first();
  if (await search.count()) {
    await search.fill('revere');
    await page.waitForTimeout(500);
  }
});

test('language switch does not crash', async ({ page }) => {
  await page.goto('http://localhost:8080/www/index.html');
  await page.evaluate(() => { if (typeof applyTranslations === 'function') applyTranslations('ar'); });
  await page.waitForTimeout(300);
  await page.evaluate(() => { if (typeof applyTranslations === 'function') applyTranslations('en'); });
});
