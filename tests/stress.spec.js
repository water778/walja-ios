const { test, expect } = require('@playwright/test');

test.describe('Report queue integrity', () => {
  test('simulate 100 reports local queue', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      const reports = [];
      for (let i = 0; i < 100; i++) {
        reports.push({
          client_id: 'test-' + i + '-' + Date.now(),
          beach: 'Test Beach',
          answers: { chairs: 'yes' },
          user_id: null
        });
      }
      // Use IndexedDB if available
      if (typeof idbSet === 'function') {
        await idbSet('walja_report_queue', reports);
        const stored = await idbGet('walja_report_queue', []);
        return { input: reports.length, stored: stored.length, unique: new Set(stored.map(r => r.client_id)).size };
      }
      return { input: 100, stored: 0, unique: 0 };
    });
    expect(result.input).toBe(100);
    expect(result.stored).toBe(100);
    expect(result.unique).toBe(100);
  });

  test('rejection decisions persist', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      if (typeof idbSet !== 'function') return { ok: false };
      await idbSet('walja_rejected_ids_testuser', ['id1', 'id2']);
      const stored = await idbGet('walja_rejected_ids_testuser', []);
      return { ok: true, count: stored.length };
    });
    expect(result.ok).toBe(true);
    expect(result.count).toBe(2);
  });
});
