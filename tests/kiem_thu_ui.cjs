/**
 * Browser E2E checks using Playwright + Microsoft Edge headless.
 * Covers:
 * 1. UI03: realtime preview ([data-line-preview] & [data-total-preview]), stock overflow HTTP 400 + alert + keeps draft (+ UI03.png)
 * 2. HT05: UI03 quick-customer navigation saves & restores voucher draft via sessionStorage
 * 3. UI05: realtime deposit preview ([data-line-preview] & [data-total-preview])
 * 4. UI11: confirm dialog for Lock -> Cancel emits 0 POST requests & keeps active -> Accept locks & unlocks (+ finally recovery + UI11.png)
 * 5. UI10: confirm unit deactivation, cancel without POST, and restore the unit in finally
 * 6. UI13: synchronize the expected rule value when selecting another target
 *
 * Usage:
 *   ANHKIM_BASE_URL=http://127.0.0.1:58082 node tests/kiem_thu_ui.cjs
 */
const { chromium } = require('playwright');
const assert = require('node:assert/strict');

const BASE_URL = (process.env.ANHKIM_BASE_URL || 'http://127.0.0.1:58082').replace(/\/$/, '');
const DEMO_PASS = process.env.ANHKIM_DEMO_PASSWORD || 'Demo@12345';

(async () => {
  const browser = await chromium.launch({ channel: 'msedge', headless: true });
  let adminPage = null;
  let lockedTarget = false;
  try {
    console.log('Edge', browser.version());

    async function login(username) {
      const page = await browser.newPage({ baseURL: BASE_URL });
      page.setDefaultTimeout(6000);
      await page.goto('/login');
      await page.fill('[name=username]', username);
      await page.fill('[name=password]', DEMO_PASS);
      await page.click('button:has-text("Đăng nhập")');
      await page.waitForURL('**/');
      return page;
    }

    // 1. UI03: stock overflow (select product ID=1 explicitly) + realtime preview + HTTP 400 + alert
    const p = await login('quanly');
    await p.goto('/ui/sell');
    const item1Val = await p.locator('[name=item] option[value^="1|"]').first().getAttribute('value');
    assert.ok(item1Val, 'UI03 phải có sản phẩm mã 1 đang hoạt động');
    await p.selectOption('[name=partner]', '1');
    await p.selectOption('[name=item]', item1Val);
    await p.fill('[name=qty]', '9999');

    const linePreview = (await p.locator('[data-line-preview]').first().textContent()) || '';
    const totalPreview = (await p.locator('[data-total-preview]').first().textContent()) || '';
    assert.match(linePreview, /Thành tiền [0-9.,]+ đ/, 'UI03 preview dòng phải có giá trị tiền');
    assert.match(totalPreview, /[1-9][0-9.,]* đ/, 'UI03 preview tổng phải khác 0');
    console.log('PASS UI03 realtime preview:', linePreview.trim(), '|', totalPreview.trim());

    const [sellResp] = await Promise.all([
      p.waitForResponse((r) => r.url().includes('/ui/sell') && r.request().method() === 'POST'),
      p.click('button:has-text("Lưu phiếu")'),
    ]);
    assert.equal(sellResp.status(), 400, `Kỳ vọng HTTP 400 khi vượt tồn, nhận ${sellResp.status()}`);
    const alertText = (await p.locator('[role=alert]').first().textContent()) || '';
    assert.match(alertText, /Không đủ tồn/, 'Alert phải nêu rõ Không đủ tồn');
    for (const [name, expected] of Object.entries({ partner: '1', item: item1Val, qty: '9999' })) {
      assert.equal(await p.inputValue('[name=' + name + ']'), expected);
    }
    console.log('PASS UI03 vượt tồn (HTTP 400 + alert): giữ khách, sản phẩm, số lượng sau lỗi');
    await p.screenshot({ path: 'UI03.png', fullPage: true });

    // 2. HT05 E2E: quick-customer saves draft in sessionStorage & restores lines on return
    await p.goto('/ui/sell');
    await p.selectOption('[name=item]', item1Val);
    await p.fill('[name=qty]', '2');
    await p.click('a[data-save-draft]');
    await p.waitForURL('**/ui/quick-customer**');
    const custName = 'QA E2E Draft ' + Date.now().toString().slice(-4);
    await p.fill('[name=name]', custName);
    await p.fill('[name=phone]', '0901234567');
    await p.click('button:has-text("Thêm mới")');
    await p.waitForURL('**/ui/sell**');
    const selectedText = await p.locator('[name=partner] option:checked').textContent();
    assert.ok((selectedText || '').includes(custName), 'Phải tự chọn khách hàng vừa thêm nhanh');
    assert.equal(await p.inputValue('[name=item]'), item1Val, 'Phải khôi phục sản phẩm từ sessionStorage');
    assert.equal(await p.inputValue('[name=qty]'), '2', 'Phải khôi phục số lượng từ sessionStorage');
    console.log('PASS HT05 E2E: thêm nhanh khách hàng và khôi phục trọn nháp sessionStorage');

    // 3. UI05 realtime deposit preview check: under-minimum warning hides total, valid deposit reveals total & remaining
    await p.goto('/ui/service');
    const svcVal = await p.locator('[name=item] option[value^="1|"]').first().getAttribute('value');
    assert.ok(svcVal, 'UI05 phải có loại dịch vụ mã 1');
    const unitSvcPrice = Number(svcVal.split('|')[1]);
    assert.ok(Number.isFinite(unitSvcPrice) && unitSvcPrice > 0, `Giá dịch vụ không hợp lệ: ${svcVal}`);
    await p.selectOption('[name=item]', svcVal);
    await p.fill('[name=qty]', '2');
    await p.fill('[name=extra]', '50000');
    await p.fill('[name=deposit]', '1000');
    const svcWarnPreview = (await p.locator('[data-line-preview]').first().textContent()) || '';
    const svcHiddenTotal = (await p.locator('[data-total-preview]').first().textContent()) || '';
    assert.match(svcWarnPreview, /Trả trước tối thiểu [0-9.,]+ đ/, 'UI05 preview phải tính đúng mức cọc tối thiểu');
    assert.match(svcWarnPreview, /chưa đạt mức tối thiểu/, 'UI05 phải cảnh báo khi cọc dưới mức tối thiểu');
    assert.match(svcHiddenTotal, /Hoàn tất thông tin các dòng/, 'UI05 phải ẩn tổng khi cọc chưa đạt mức tối thiểu');

    const fullLineTotal = (unitSvcPrice + 50000) * 2;
    await p.fill('[name=deposit]', String(fullLineTotal));
    const svcOkTotal = (await p.locator('[data-total-preview]').first().textContent()) || '';
    assert.match(svcOkTotal, /Tổng tiền [1-9][0-9.,]* đ · Đã trả [1-9][0-9.,]* đ · Còn lại 0 đ/, 'UI05 phải hiện đủ Tổng tiền, Đã trả và Còn lại khi cọc hợp lệ');
    console.log('PASS UI05 realtime preview (thiếu cọc -> đủ cọc):', svcOkTotal.trim());

    // 4. UI11: confirm dialog for Lock / Cancel (0 POST requests!) / Unlock with guaranteed cleanup
    adminPage = await login('admin');
    await adminPage.goto('/ui/accounts?q=nvkho');
    const row = adminPage.locator('tr').filter({ hasText: 'nvkho' });
    const btn = (label) => row.getByRole('button', { name: label, exact: true });

    let postsDuringCancel = 0;
    const onReq = (req) => {
      if (req.method() === 'POST' && req.url().includes('/ui/accounts')) postsDuringCancel += 1;
    };
    adminPage.on('request', onReq);
    await btn('Khóa').click();
    await adminPage.locator('dialog[open]').waitFor();
    await adminPage.screenshot({ path: 'UI11.png', fullPage: true });
    await adminPage.click('[data-confirm-cancel]');
    await adminPage.waitForTimeout(250);
    adminPage.off('request', onReq);
    assert.equal(postsDuringCancel, 0, 'Bấm Hủy trong hộp thoại xác nhận không được gửi POST');
    await adminPage.reload();
    await btn('Khóa').waitFor();
    console.log('PASS UI11 Hủy không phát POST và giữ hoạt động');

    await btn('Khóa').click();
    lockedTarget = true;
    await adminPage.click('[data-confirm-accept]');
    await btn('Mở khóa').waitFor();
    console.log('PASS UI11 xác nhận Khóa');

    await btn('Mở khóa').click();
    await adminPage.click('[data-confirm-accept]');
    await btn('Khóa').waitFor();
    lockedTarget = false;
    console.log('PASS UI11 xác nhận Mở khóa');

    // 5. UI10: cancel emits no POST, then accept deactivates the unit
    const unitsUrl = '/ui/catalog?kind=unit';
    const unitRow = p.getByRole('row').filter({ has: p.getByRole('cell', { name: 'Cái', exact: true }) });
    const editUnit = unitRow.getByRole('link', { name: 'Sửa' });
    const unitForm = p.locator('form[method=post][action="/ui/catalog"]');
    const activeUnit = unitForm.getByRole('checkbox', { name: 'Đang sử dụng' });
    const saveUnit = unitForm.getByRole('button', { name: 'Lưu chỉnh sửa' });
    const unitDialog = p.locator('#confirm-dialog[open]');
    const isCatalogPost = (req) => req.method() === 'POST' && new URL(req.url()).pathname === '/ui/catalog';
    const waitForCatalogPost = () => p.waitForResponse((r) => isCatalogPost(r.request()));

    await p.goto(unitsUrl);
    await unitRow.getByRole('cell', { name: 'Có', exact: true }).waitFor();
    await editUnit.click();
    try {
      await activeUnit.uncheck();
      let cancelPosts = 0;
      const countPosts = (req) => { if (isCatalogPost(req)) cancelPosts += 1; };
      p.on('request', countPosts);
      try {
        await saveUnit.click();
        await unitDialog.getByRole('heading', { name: 'Xác nhận ngừng sử dụng' }).waitFor();
        await unitDialog.getByRole('button', { name: 'Hủy' }).click();
        await unitDialog.waitFor({ state: 'hidden' });
        await p.waitForTimeout(250);
        assert.equal(cancelPosts, 0, 'UI10: Hủy không được gửi POST');
      } finally {
        p.off('request', countPosts);
      }

      await saveUnit.click();
      const [deactivated] = await Promise.all([
        waitForCatalogPost(),
        unitDialog.getByRole('button', { name: 'Xác nhận', exact: true }).click(),
      ]);
      assert.equal(deactivated.status(), 302, 'UI10: xác nhận lưu chỉnh sửa thành công');
      await unitRow.getByRole('cell', { name: 'Không', exact: true }).waitFor();
    } finally {
      await p.goto(unitsUrl);
      if (await unitRow.getByRole('cell', { name: 'Không', exact: true }).count()) {
        await editUnit.click();
        await activeUnit.check();
        const [reactivated] = await Promise.all([waitForCatalogPost(), saveUnit.click()]);
        assert.equal(reactivated.status(), 302, 'UI10: mở lại đơn vị tính thành công');
      }
      await unitRow.getByRole('cell', { name: 'Có', exact: true }).waitFor();
    }
    console.log('PASS UI10 Hủy không phát POST, xác nhận ngừng và mở lại đơn vị tính');

    // 6. UI13: the hidden value tracks the current value of the selected target
    await p.goto('/ui/rules');
    const profitForm = p.locator('form[action="/ui/rules"]').filter({ has: p.locator('input[name=kind][value=LOI_NHUAN]') });
    const target = profitForm.locator('select[name=id]');
    const expected = profitForm.locator('input[name=expected]');
    assert.equal(await target.inputValue(), '');
    assert.equal(await target.locator('option:checked').textContent(), 'Chọn...');
    assert.equal(await expected.inputValue(), '');
    for (const id of ['1', '2']) {
      await target.selectOption(id);
      const current = await target.locator(`option[value="${id}"]`).getAttribute('data-current');
      assert.match(current || '', /^\d+(?:\.\d+)?$/, `UI13: loại ${id} phải có giá trị hiện hành dạng số`);
      assert.equal(await expected.inputValue(), current, `UI13: expected phải khớp loại ${id}`);
    }
    console.log('PASS UI13 đổi loại sản phẩm cập nhật expected theo data-current');
  } finally {
    // Recover nvkho if interrupted while locked
    if (lockedTarget && adminPage) {
      try {
        await adminPage.goto('/ui/accounts?q=nvkho');
        const row = adminPage.locator('tr').filter({ hasText: 'nvkho' });
        const unlockBtn = row.getByRole('button', { name: 'Mở khóa', exact: true });
        if (await unlockBtn.count()) {
          await unlockBtn.click();
          await adminPage.click('[data-confirm-accept]');
          await row.getByRole('button', { name: 'Khóa', exact: true }).waitFor();
        }
      } catch (cleanupErr) {
        console.error('WARN không thể tự mở khóa lại nvkho:', cleanupErr);
      }
    }
    await browser.close();
  }
})().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
