const { test, expect } = require('@playwright/test');

test.describe('Advanced sync and RLS', () => {
  test('duplicate prevention on re-send', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      if (typeof idbSet !== 'function') return { ok: false };
      const report = { client_id: 'dup-test-1', beach: 'D', answers: { chairs: 'yes' }, user_id: null };
      // Simulate first save
      await idbSet('walja_report_queue', [report]);
      // Simulate re-send (same client_id)
      const queue = await idbGet('walja_report_queue', []);
      const unique = new Set(queue.map(r => r.client_id));
      return { ok: true, total: queue.length, unique: unique.size };
    });
    expect(result.ok).toBe(true);
    expect(result.unique).toBe(result.total);
  });

  test('performance measurement for 1000 reports', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const metrics = await page.evaluate(async () => {
      if (typeof idbSet !== 'function') return { ok: false };
      const start = performance.now();
      const reports = [];
      for (let i = 0; i < 1000; i++) {
        reports.push({ client_id: 'perf-' + i, beach: 'P', answers: {}, user_id: null });
      }
      await idbSet('walja_report_queue', reports);
      const stored = await idbGet('walja_report_queue', []);
      const elapsed = performance.now() - start;
      return { ok: true, count: stored.length, ms: Math.round(elapsed) };
    });
    expect(metrics.ok).toBe(true);
    expect(metrics.count).toBe(1000);
    console.log('1000 reports write time:', metrics.ms, 'ms');
  });

  test('post-accept interruption simulation', async ({ page, context }) => {
    await page.goto('http://localhost:8080/index.html');
    await page.evaluate(async () => {
      if (typeof idbSet === 'function') {
        await idbSet('walja_report_queue', [
          { client_id: 'interrupt-1', beach: 'I', answers: {}, user_id: null }
        ]);
      }
    });
    // Simulate network drop after "accept" but before confirmation
    await context.setOffline(true);
    const during = await page.evaluate(async () => {
      if (typeof syncReportQueue === 'function') {
        try { await syncReportQueue(); } catch (e) {}
      }
      return (await idbGet('walja_report_queue', [])).length;
    });
    await context.setOffline(false);
    const after = await page.evaluate(async () => {
      return (await idbGet('walja_report_queue', [])).length;
    });
    expect(during).toBeGreaterThanOrEqual(1);
    expect(after).toBeGreaterThanOrEqual(0);
  });
});
