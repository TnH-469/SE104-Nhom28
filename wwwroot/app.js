function parseScaled(value, scale) {
  const match = String(value ?? '').match(/^(\d+)(?:\.(\d+))?$/);
  if (!match || (match[2] || '').length > scale) return null;
  const factor = 10n ** BigInt(scale);
  const fraction = (match[2] || '').padEnd(scale, '0');
  return BigInt(match[1]) * factor + BigInt(fraction || '0');
}

function money(value) {
  return value.toLocaleString('vi-VN') + ' đ';
}

const draftFields = ['item', 'qty', 'cost', 'extra', 'deposit', 'due'];
function updatePartnerDetails() {
  const voucher = document.querySelector('[data-voucher]');
  const form = voucher?.closest('form');
  if (!form) return;
  const selected = form.querySelector('[name="partner"]')?.selectedOptions[0];
  const phone = form.querySelector('[data-partner-phone]');
  const address = form.querySelector('[data-partner-address]');
  if (phone) phone.value = selected?.dataset.phone || '';
  if (address) address.value = selected?.dataset.address || '';
}
function showDraftMessage(message) {
  const node = document.querySelector('[data-draft-error]');
  if (node) { node.textContent = message; node.hidden = false; }
}

function saveVoucherDraft() {
  const voucher = document.querySelector('[data-voucher]');
  const form = voucher?.closest('form');
  if (!form) return true;
  const partner = form.querySelector('[name="partner"]');
  const lines = [...voucher.querySelectorAll('#lines fieldset')].map(line => {
    const values = {};
    for (const name of draftFields) {
      const field = line.querySelector('[name="' + name + '"]');
      if (field) values[name] = field.value;
    }
    return values;
  });
  try {
    sessionStorage.setItem('anhkim-voucher-draft-v1:' + voucher.dataset.voucher,
      JSON.stringify({ partner: partner?.value || '', lines }));
    return true;
  } catch {
    showDraftMessage('Không thể lưu tạm phiếu trong trình duyệt. Hãy kiểm tra dữ liệu trước khi rời trang.');
    return false;
  }
}

function restoreVoucherDraft() {
  const voucher = document.querySelector('[data-voucher]');
  const form = voucher?.closest('form');
  if (!form || voucher.dataset.preserveServer === '1') return;
  const key = 'anhkim-voucher-draft-v1:' + voucher.dataset.voucher;
  try {
    const stored = sessionStorage.getItem(key);
    if (!stored) return;
    const draft = JSON.parse(stored);
    if (!Array.isArray(draft.lines) || draft.lines.length < 1 || draft.lines.length > 50) {
      sessionStorage.removeItem(key);
      return;
    }
    const partner = form.querySelector('[name="partner"]');
    let changed = false;
    if (partner && !partner.value && typeof draft.partner === 'string') {
      partner.value = draft.partner;
      changed = draft.partner !== '' && partner.value !== draft.partner;
    }
    const container = document.querySelector('#lines');
    const template = document.querySelector('#line-template');
    if (!container || !template) return;
    while (container.children.length < draft.lines.length) container.append(template.content.cloneNode(true));
    while (container.children.length > draft.lines.length) container.lastElementChild.remove();
    [...container.children].forEach((line, index) => {
      const values = draft.lines[index];
      if (!values || typeof values !== 'object') return;
      for (const name of draftFields) {
        const field = line.querySelector('[name="' + name + '"]');
        const value = values[name];
        if (!field || typeof value !== 'string') continue;
        field.value = value;
        if (name === 'item' && value !== '' && field.value !== value) changed = true;
      }
    });
    sessionStorage.removeItem(key);
    if (changed) showDraftMessage('Một lựa chọn không còn hợp lệ hoặc giá đã đổi. Hãy chọn lại và kiểm tra trước khi lưu.');
    updateVoucherPreview();
  } catch {
    showDraftMessage('Không thể khôi phục phiếu tạm. Hãy kiểm tra lại các thông tin trước khi lưu.');
  }
}

function updateVoucherPreview() {
  const voucher = document.querySelector('[data-voucher]');
  if (!voucher) return;
  const kind = voucher.dataset.voucher;
  const rate = kind === 'service' ? parseScaled(voucher.dataset.rate, 2) : null;
  let total = 0n;
  let depositTotal = 0n;
  let complete = true;

  for (const line of voucher.querySelectorAll('#lines fieldset')) {
    const selected = line.querySelector('[name="item"]').selectedOptions[0];
    const quantity = parseScaled(line.querySelector('[name="qty"]').value, kind === 'service' ? 0 : 3);
    const price = parseScaled(kind === 'buy'
      ? line.querySelector('[name="cost"]').value : selected?.dataset.price, 0);
    const extra = kind === 'service' ? parseScaled(line.querySelector('[name="extra"]').value, 0) : 0n;
    const paid = kind === 'service' ? parseScaled(line.querySelector('[name="deposit"]').value, 0) : 0n;
    const output = line.querySelector('[data-line-preview]');
    if (!selected?.value || quantity === null || quantity === 0n || price === null || extra === null) {
      output.textContent = 'Chọn thông tin dòng để xem thành tiền.';
      complete = false;
      continue;
    }

    const unitPrice = price + extra;
    const amount = kind === 'service' ? unitPrice * quantity : (unitPrice * quantity + 500n) / 1000n;
    total += amount;
    output.textContent = 'Đơn giá ' + money(unitPrice) + ' · Thành tiền ' + money(amount);
    if (kind === 'service') {
      if (paid === null || rate === null) {
        complete = false;
        output.textContent += ' · Nhập tiền trả trước để xem số còn lại.';
      } else {
        const minimum = (amount * rate + 9999n) / 10000n;
        depositTotal += paid;
        output.textContent += ' · Trả trước tối thiểu ' + money(minimum);
        if (paid > amount) {
          complete = false;
          output.textContent += ' · Tiền trả trước vượt thành tiền.';
        } else {
          output.textContent += ' · Còn lại ' + money(amount - paid);
          if (paid < minimum) {
            complete = false;
            output.textContent += ' · Tiền trả trước chưa đạt mức tối thiểu.';
          }
        }
      }
    }
  }

  const summary = voucher.querySelector('[data-total-preview]');
  if (!complete) {
    summary.textContent = 'Hoàn tất thông tin các dòng để xem tổng.';
  } else if (kind === 'service') {
    summary.textContent = 'Tổng tiền ' + money(total) + ' · Đã trả ' + money(depositTotal) +
      ' · Còn lại ' + money(total - depositTotal);
  } else {
    summary.textContent = 'Tổng tiền dự kiến ' + money(total);
  }
}

let pendingConfirmForm = null;

function openConfirmDialog(form, title, message) {
  message ||= 'Bạn có chắc muốn thực hiện thao tác này?';
  const dialog = document.querySelector('#confirm-dialog');
  if (!dialog || typeof dialog.showModal !== 'function') {
    return typeof window.confirm === 'function' ? window.confirm(message) : false;
  }
  const heading = dialog.querySelector('[data-confirm-heading]');
  const body = dialog.querySelector('[data-confirm-body]');
  const accept = dialog.querySelector('[data-confirm-accept]');
  if (heading) heading.textContent = title || 'Xác nhận';
  if (body) body.textContent = message;
  if (accept) accept.textContent = form.dataset.confirmOk || 'Xác nhận';
  pendingConfirmForm = form;
  dialog.showModal();
  return false;
}

document.addEventListener('submit', (event) => {
  const form = event.target?.closest?.('form[data-confirm-message], form[data-confirm-deactivate-message]');
  if (!form) return;
  const deactivate = form.hasAttribute('data-confirm-deactivate-message');
  if (deactivate && !form.querySelector('input[name=active]:not(:checked)')) return;
  const title = deactivate ? form.dataset.confirmDeactivateTitle : form.dataset.confirmTitle;
  const message = deactivate ? form.dataset.confirmDeactivateMessage : form.dataset.confirmMessage;
  if (!openConfirmDialog(form, title, message)) event.preventDefault();
});

document.addEventListener('click', (event) => {
  const link = event.target.closest('a[data-save-draft]');
  if (link && !saveVoucherDraft()) { event.preventDefault(); return; }
  const button = event.target.closest('button');
  if (!button) return;
  if (button.matches('[data-confirm-cancel]')) {
    const dialog = button.closest('dialog');
    pendingConfirmForm = null;
    dialog?.close?.();
    return;
  }
  if (button.matches('[data-confirm-accept]')) {
    const form = pendingConfirmForm;
    const dialog = button.closest('dialog');
    pendingConfirmForm = null;
    dialog?.close?.();
    if (typeof form?.submit === 'function') form.submit();
    return;
  }
  if (button.matches('[data-toggle-password]')) {
    const field = button.parentElement.querySelector('input');
    const show = field.type === 'password';
    field.type = show ? 'text' : 'password';
    button.textContent = show ? 'Ẩn' : 'Hiện';
    button.setAttribute('aria-pressed', String(show));
    button.setAttribute('aria-label', show ? 'Ẩn mật khẩu' : 'Hiện mật khẩu');
  }
  if (button.matches('[data-add]')) {
    const container = document.querySelector('#lines');
    if (container.children.length < 50) {
      container.append(document.querySelector('#line-template').content.cloneNode(true));
      updateVoucherPreview();
    }
  }
  if (button.matches('[data-remove]') && document.querySelector('#lines').children.length > 1) {
    button.closest('fieldset').remove();
    updateVoucherPreview();
  }
  if (button.matches('[data-print]')) window.print();
});

document.addEventListener('input', updateVoucherPreview);
document.addEventListener('change', () => { updatePartnerDetails(); updateVoucherPreview(); });
document.addEventListener('DOMContentLoaded', () => {
  restoreVoucherDraft();
  updatePartnerDetails();
  updateVoucherPreview();
  document.querySelector('#confirm-dialog')?.addEventListener?.('cancel', () => { pendingConfirmForm = null; });
  document.querySelectorAll('form[action="/ui/rules"] select[name=id]').forEach(select => {
    const expected = select.form.querySelector('input[name=expected]');
    const syncExpected = () => { expected.value = select.selectedOptions[0]?.dataset.current ?? ''; };
    syncExpected();
    select.addEventListener('change', syncExpected);
  });
});
window.addEventListener('pageshow', () => { restoreVoucherDraft(); updatePartnerDetails(); });
