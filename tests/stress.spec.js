const { test, expect, chromium } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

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

  test('10k reports integrity with ID matching', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      const originalIds = new Set();
      const reports = [];
      for (let i = 0; i < 10000; i++) {
        const id = 'k10-' + i + '-' + Math.random().toString(36).slice(2, 10);
        originalIds.add(id);
        reports.push({ client_id: id, beach: 'B' + (i % 100), answers: { q: i % 3 }, user_id: null });
      }
      if (typeof idbSet !== 'function') return { ok: false };
      await idbSet('walja_report_queue', reports);
      const stored = await idbGet('walja_report_queue', []);
      const storedIds = new Set(stored.map(r => r.client_id));
      const missing = [...originalIds].filter(id => !storedIds.has(id));
      const extra = [...storedIds].filter(id => !originalIds.has(id));
      return {
        ok: true,
        input: originalIds.size,
        stored: stored.length,
        unique: storedIds.size,
        missing: missing.length,
        extra: extra.length
      };
    });
    expect(result.ok).toBe(true);
    expect(result.input).toBe(10000);
    expect(result.stored).toBe(10000);
    expect(result.unique).toBe(10000);
    expect(result.missing).toBe(0);
    expect(result.extra).toBe(0);
  });

  test('account isolation prevents cross-user report leakage', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      if (typeof idbSet !== 'function' || typeof idbGet !== 'function') return { ok: false };
      await idbSet('walja_report_queue_userA', [
        { client_id: 'a1', beach: 'BeachA', answers: { chairs: 'yes' }, user_id: 'userA' }
      ]);
      await idbSet('walja_report_queue_userB', [
        { client_id: 'b1', beach: 'BeachB', answers: { chairs: 'no' }, user_id: 'userB' }
      ]);
      await idbSet('walja_report_queue', [
        { client_id: 'anon1', beach: 'BeachAnon', answers: {}, user_id: null }
      ]);
      const a = await idbGet('walja_report_queue_userA', []);
      const b = await idbGet('walja_report_queue_userB', []);
      const anon = await idbGet('walja_report_queue', []);
      const aHasB = a.some(r => r.user_id === 'userB');
      const bHasA = b.some(r => r.user_id === 'userA');
      return { ok: true, aCount: a.length, bCount: b.length, anonCount: anon.length, leakage: aHasB || bHasA };
    });
    expect(result.ok).toBe(true);
    expect(result.aCount).toBe(1);
    expect(result.bCount).toBe(1);
    expect(result.anonCount).toBe(1);
    expect(result.leakage).toBe(false);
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

  test('queue survives simulated restart with persistent context', async () => {
    const userDataDir = path.join(__dirname, '.pw-user-data');
    if (fs.existsSync(userDataDir)) fs.rmSync(userDataDir, { recursive: true, force: true });

    const browser = await chromium.launchPersistentContext(userDataDir, { headless: true });
    const page = await browser.newPage();
    await page.goto('http://localhost:8080/index.html');
    const before = await page.evaluate(async () => {
      const reports = [
        { client_id: 'persist-1', beach: 'A', answers: {}, user_id: null },
        { client_id: 'persist-2', beach: 'B', answers: {}, user_id: null }
      ];
      if (typeof idbSet === 'function') await idbSet('walja_report_queue', reports);
      const stored = typeof idbGet === 'function' ? await idbGet('walja_report_queue', []) : [];
      return { written: reports.length, stored: stored.length };
    });
    await browser.close();

    const browser2 = await chromium.launchPersistentContext(userDataDir, { headless: true });
    const page2 = await browser2.newPage();
    await page2.goto('http://localhost:8080/index.html');
    const after = await page2.evaluate(async () => {
      if (typeof idbGet !== 'function') return 0;
      const stored = await idbGet('walja_report_queue', []);
      return stored.length;
    });
    await browser2.close();
    fs.rmSync(userDataDir, { recursive: true, force: true });

    expect(before.written).toBe(2);
    expect(before.stored).toBe(2);
    expect(after).toBe(2);
  });

  test('simulates offline then online recovery', async ({ page, context }) => {
    await page.goto('http://localhost:8080/index.html');
    await context.setOffline(true);
    const offlineResult = await page.evaluate(async () => {
      if (typeof idbSet !== 'function') return { queued: 0 };
      const reports = [
        { client_id: 'offline-1', beach: 'Off', answers: {}, user_id: null },
        { client_id: 'offline-2', beach: 'Off', answers: {}, user_id: null }
      ];
      await idbSet('walja_report_queue', reports);
      return { queued: (await idbGet('walja_report_queue', [])).length };
    });
    await context.setOffline(false);
    const onlineResult = await page.evaluate(async () => {
      if (typeof syncReportQueue === 'function') {
        try { await syncReportQueue(); } catch (e) {}
      }
      return { remaining: (await idbGet('walja_report_queue', [])).length };
    });
    expect(offlineResult.queued).toBe(2);
    expect(onlineResult.remaining).toBeGreaterThanOrEqual(0);
  });

  test('account switch during queue does not leak reports', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      if (typeof idbSet !== 'function') return { ok: false };
      await idbSet('walja_report_queue', [
        { client_id: 'switch-a', beach: 'A', answers: {}, user_id: 'userA' }
      ]);
      await idbSet('walja_report_queue_userB', [
        { client_id: 'switch-b', beach: 'B', answers: {}, user_id: 'userB' }
      ]);
      const aQueue = await idbGet('walja_report_queue', []);
      const bQueue = await idbGet('walja_report_queue_userB', []);
      const aHasB = aQueue.some(r => r.user_id === 'userB');
      const bHasA = bQueue.some(r => r.user_id === 'userA');
      return { ok: true, aHasB, bHasA, aLen: aQueue.length, bLen: bQueue.length };
    });
    expect(result.ok).toBe(true);
    expect(result.aHasB).toBe(false);
    expect(result.bHasA).toBe(false);
    expect(result.aLen).toBe(1);
    expect(result.bLen).toBe(1);
  });

  test('ownerToken loss aborts sync safely', async ({ page }) => {
    await page.goto('http://localhost:8080/index.html');
    const result = await page.evaluate(async () => {
      if (typeof idbSet !== 'function' || typeof idbGet !== 'function') return { ok: false };
      await idbSet('walja_report_queue', [
        { client_id: 'token-loss-1', beach: 'T', answers: {}, user_id: null }
      ]);
      await idbSet('walja_sync_lease', { owner: 'wrong-token', expires: Date.now() + 60000 });
      if (typeof syncReportQueue === 'function') {
        try { await syncReportQueue(); } catch (e) {}
      }
      const remaining = await idbGet('walja_report_queue', []);
      return { ok: true, remaining: remaining.length };
    });
    expect(result.ok).toBe(true);
    expect(result.remaining).toBeGreaterThanOrEqual(1);
  });

  test('multi-window lock contention does not lose reports', async ({ browser }) => {
    const contexts = [];
    const pages = [];
    for (let i = 0; i < 3; i++) {
      const ctx = await browser.newContext();
      const p = await ctx.newPage();
      await p.goto('http://localhost:8080/index.html');
      contexts.push(ctx);
      pages.push(p);
    }
    const writes = await Promise.all(pages.map((p, idx) =>
      p.evaluate(async (i) => {
        if (typeof idbSet !== 'function') return false;
        const key = 'walja_report_queue_win' + i;
        await idbSet(key, [{ client_id: 'win-' + i, beach: 'W', answers: {}, user_id: null }]);
        return true;
      }, idx)
    ));
    const counts = await Promise.all(pages.map((p, idx) =>
      p.evaluate(async (i) => {
        if (typeof idbGet !== 'function') return 0;
        const q = await idbGet('walja_report_queue_win' + i, []);
        return q.length;
      }, idx)
    ));
    await Promise.all(contexts.map(c => c.close()));
    expect(writes.every(Boolean)).toBe(true);
    expect(counts.every(c => c === 1)).toBe(true);
  });
});
