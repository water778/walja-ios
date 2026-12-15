const { test, expect } = require('@playwright/test');

test.describe('Report queue integrity', () => {
  test('simulate 1000 reports local queue', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      const reports = [];
      const ids = new Set();
      for (let i = 0; i < 1000; i++) {
        const id = 'stress-' + i + '-' + Date.now() + '-' + Math.random().toString(36).slice(2, 6);
        ids.add(id);
        reports.push({
          client_id: id,
          beach: 'Stress Beach ' + (i % 50),
          answers: { chairs: i % 2 === 0 ? 'yes' : 'no', umbrellas: 'not_sure' },
          user_id: null
        });
      }
      if (typeof idbSet === 'function') {
        await idbSet('walja_report_queue', reports);
        const stored = await idbGet('walja_report_queue', []);
        const storedIds = new Set(stored.map(r => r.client_id));
        const missing = [...ids].filter(id => !storedIds.has(id));
        const duplicates = stored.length - storedIds.size;
        return {
          input: reports.length,
          stored: stored.length,
          unique: storedIds.size,
          missing: missing.length,
          duplicates
        };
      }
      return { input: 1000, stored: 0, unique: 0, missing: 1000, duplicates: 0 };
    });
    expect(result.input).toBe(1000);
    expect(result.stored).toBe(1000);
    expect(result.unique).toBe(1000);
    expect(result.missing).toBe(0);
    expect(result.duplicates).toBe(0);
  });

  test('rejection decisions persist across reload', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    await page.evaluate(async () => {
      if (typeof idbSet === 'function') {
        await idbSet('walja_rejected_ids_testuser', ['reject-1', 'reject-2', 'reject-3']);
      }
    });
    await page.reload();
    const result = await page.evaluate(async () => {
      if (typeof idbGet !== 'function') return { ok: false, count: 0 };
      const stored = await idbGet('walja_rejected_ids_testuser', []);
      return { ok: true, count: stored.length };
    });
    expect(result.ok).toBe(true);
    expect(result.count).toBe(3);
  });

  test('queue survives simulated restart', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const before = await page.evaluate(async () => {
      const reports = [
        { client_id: 'persist-1', beach: 'A', answers: {}, user_id: null },
        { client_id: 'persist-2', beach: 'B', answers: {}, user_id: null }
      ];
      if (typeof idbSet === 'function') await idbSet('walja_report_queue', reports);
      return reports.length;
    });
    await page.context().close();
    // New page simulates restart
    const newPage = await page.context().browser().newPage();
    await newPage.goto('http://localhost:8080/index.html');
    const after = await newPage.evaluate(async () => {
      if (typeof idbGet !== 'function') return 0;
      const stored = await idbGet('walja_report_queue', []);
      return stored.length;
    });
    expect(before).toBe(2);
    expect(after).toBe(2);
    await newPage.close();
  });
});
