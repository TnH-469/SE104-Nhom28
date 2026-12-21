"""Extended boundary, concurrency, security & CL01-CL04 audit suite for SE104-Nhom28.

Covers the remaining edge cases documented in Section 3.4.5 (Bảng 3.56):
1. Request deduplication (Db.RunOnce) with altered payload / different user / different voucher kind.
2. Concurrent service-line delivery (sp_XacNhanGiaoDong): 2 sessions racing on the same line.
3. Password UTF-8 byte & length boundaries (9 vs 10 ASCII, 72 vs 73 UTF-8 bytes w/ Vietnamese, mismatch, >72B login).
4. Voucher line-count & quantity boundaries (0, 1, 50, 51 lines; 0.001 vs 0.0001; duplicate item; multi-line rollback HT11; 2 same-service lines HT12).
5. Phone validation boundaries (save: 6 digits, 7 digits, +14 digits=15 chars, +15 digits=16 chars; UI07 search: short substring).
6. BM5 year-boundary & invalid period checks (2026-12, 2027-01, 1899-12, 2026-00, 2026-13).
7. CL01-CL04 regression checks for filtering, unchanged rules and stale rule forms.
8. Concurrent rule updates: 2 sessions racing to update the same service price.
9. Optional login rate limit check (>10 attempts/min -> HTTP 429) via --include-rate-limit.

Usage:
    python tests/kiem_thu_bien_va_dong_thoi.py
    python tests/kiem_thu_bien_va_dong_thoi.py --include-rate-limit
"""
from __future__ import annotations

from decimal import Decimal, ROUND_CEILING
import argparse
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from threading import Barrier
from urllib.parse import urlencode, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kiem_thu_anh_kim as qa  # noqa: E402

RESULTS: list[bool] = []


def record(title: str, fn, *args) -> None:
    try:
        fn(*args)
        RESULTS.append(True)
        print("PASS " + title, flush=True)
    except Exception as exc:
        RESULTS.append(False)
        print(f"FAIL {title} | {type(exc).__name__}: {exc}", flush=True)


def extract_first_option(body: str, select_name: str) -> str:
    m = re.search(
        r"<select[^>]*name='" + re.escape(select_name) + r"'[^>]*>.*?<option value='([^']+)'",
        body,
        re.S,
    )
    assert m, f"Không tìm thấy option cho select {select_name}"
    return m.group(1)


def main() -> int:
    parser = argparse.ArgumentParser(description="Extended boundary & concurrency checks for AnhKim SE104.")
    parser.add_argument("--rate-limit-only", action="store_true", help="Run ONLY the clean login rate-limit check (10 attempts < 429, 11th == 429).")
    parser.add_argument("--include-rate-limit", action="store_true", help="Also trigger 11 login attempts/min at the end to verify HTTP 429.")
    parser.add_argument("--strict-cl", action="store_true", help="Compatibility flag. CL01-CL04 are always checked.")
    args = parser.parse_args()

    def test_rate_limit(fresh_window: bool = True):
        statuses = []
        for idx in range(11):
            c = qa.client()
            st, _, _ = qa.login(c, "quanly", f"WrongPass!{idx:02d}")
            statuses.append(st)
        if fresh_window:
            assert all(s != 429 for s in statuses[:10]), f"Kỳ vọng 10 lần đầu chưa bị 429 trên cửa sổ sạch, nhận {statuses}"
            assert statuses[10] == 429, f"Kỳ vọng lần thứ 11 trả HTTP 429, nhận {statuses}"
        else:
            assert 429 in statuses, f"Kỳ vọng gặp HTTP 429 trong cửa sổ hiện hành, nhận {statuses}"

    if args.rate_limit_only:
        record("EDGE08 Rate limit đăng nhập cửa sổ sạch: 10 lần đầu chưa 429, lần 11 trả HTTP 429", test_rate_limit, True)
        print(f"TOTAL EXTENDED: {sum(RESULTS)}/{len(RESULTS)} PASS")
        return 0 if all(RESULTS) else 1

    run_tag = str(int(time.time()))[-5:]
    manager, sales, warehouse, admin = (qa.client() for _ in range(4))
    for agent, user in ((manager, "quanly"), (sales, "nvban"), (warehouse, "nvkho"), (admin, "admin")):
        qa.sign_in(agent, user)

    # ------------------------------------------------------------------
    # 1. Dedup RunOnce: altered payload / different user / different kind
    # ------------------------------------------------------------------
    def test_dedup_mismatches():
        # Get current active sell price & service price dynamically
        sell_form = qa.page(sales, "/ui/sell")
        sell_item = extract_first_option(sell_form, "item")
        req_id = qa.hidden(sell_form, "request_id")
        ok = qa.post(sales, "/ui/sell", {"request_id": req_id, "partner": 1, "item": sell_item, "qty": "0.001"}, sell_form)
        first_id = qa.receipt(ok, "BM1")

        # Exact replay -> same receipt
        replay = qa.post(sales, "/ui/sell", {"request_id": req_id, "partner": 1, "item": sell_item, "qty": "0.001"}, sell_form)
        assert qa.receipt(replay, "BM1") == first_id

        # Same request_id, different qty -> 400
        qa.check(
            qa.post(sales, "/ui/sell", {"request_id": req_id, "partner": 1, "item": sell_item, "qty": "0.002"}, sell_form),
            400,
            "nội dung khác",
        )

        # Same request_id, different user (manager) -> 400
        mgr_sell = qa.page(manager, "/ui/sell")
        qa.check(
            qa.post(manager, "/ui/sell", {"request_id": req_id, "partner": 1, "item": sell_item, "qty": "0.001"}, mgr_sell),
            400,
            "nội dung khác",
        )

        # Same request_id, different voucher kind (buy) with SAME user (manager has both sell & buy) -> 400
        mgr_sell2 = qa.page(manager, "/ui/sell")
        req_id_mgr = qa.hidden(mgr_sell2, "request_id")
        mgr_sell_item = extract_first_option(mgr_sell2, "item")
        qa.receipt(qa.post(manager, "/ui/sell", {"request_id": req_id_mgr, "partner": 1, "item": mgr_sell_item, "qty": "0.001"}, mgr_sell2), "BM1")
        buy_form = qa.page(manager, "/ui/buy")
        qa.check(
            qa.post(manager, "/ui/buy", {"request_id": req_id_mgr, "partner": 1, "item": 1, "qty": "1", "cost": "100000"}, buy_form),
            400,
            "nội dung khác",
        )

    record("EDGE01 Db.RunOnce chặn dùng lại request_id khác payload / khác user / khác loại phiếu", test_dedup_mismatches)

    # ------------------------------------------------------------------
    # 2. Concurrent service-line delivery (sp_XacNhanGiaoDong)
    # ------------------------------------------------------------------
    def test_concurrent_delivery():
        svc_form = qa.page(sales, "/ui/service")
        svc_item = extract_first_option(svc_form, "item")
        price = int(svc_item.split("|")[1])
        rate = float(qa.hidden(svc_form, "rate"))
        min_dep = int((price * rate + 99.9999) // 100)
        rem = price - min_dep
        assert rem > 0, f"Cần số còn lại > 0 để test giao đồng thời, nhận rem={rem}"
        rid = qa.receipt(
            qa.voucher(
                sales,
                "service",
                {"partner": 1, "item": svc_item, "qty": 1, "extra": 0, "deposit": min_dep, "due": str(qa.TODAY)},
                svc_form,
            ),
            "BM3",
        )

        barrier = Barrier(2)

        def deliver_race(agent):
            body = qa.page(agent, f"/ui/delivery?id={rid}")
            barrier.wait(timeout=10)
            return qa.post(agent, f"/ui/delivery?id={rid}", {"id": rid, "stt": 1, "amount": rem}, body)

        with ThreadPoolExecutor(max_workers=2) as pool:
            res = list(pool.map(deliver_race, (sales, manager)))

        assert sorted(r[0] for r in res) == [200, 400], [r[0] for r in res]
        for r in res:
            qa.check(r, 200, "Hoàn thành", "Đã giao") if r[0] == 200 else qa.check(r, 400, "đã được giao")
        # Re-read voucher detail after race to verify single settlement & zero remaining
        after_race = qa.page(manager, f"/ui/delivery?id={rid}")
        assert "Đã giao" in after_race and "Hoàn thành" in after_race
        assert "Xác nhận đã giao" not in after_race, "Không được còn nút giao sau khi đã hoàn thành"
        summary_row = qa.cells(after_race, "Khách hàng minh họa")
        assert summary_row[-1] == "Hoàn thành", summary_row
        assert summary_row[-2].replace(".", "").replace(",", "").strip().startswith("0"), f"Số còn lại sau giao phải bằng 0, nhận {summary_row}"

    record("EDGE02 Hai phiên cùng xác nhận giao 1 dòng dịch vụ: đúng 1 thành công, 1 bị chặn", test_concurrent_delivery)

    # ------------------------------------------------------------------
    # 3. Password length & UTF-8 byte boundaries (UI11 & Login)
    # ------------------------------------------------------------------
    def test_password_boundaries():
        accounts_url = "/ui/accounts"
        groups = qa.cells(qa.page(admin, "/ui/roles"), "Nhân viên Kho")[0]
        base_u = {"id": 0, "name": "QA Biên Mật Khẩu", "group": groups}

        # 9 ASCII chars -> 400
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "username": f"qa_pw09_{run_tag}", "password": "a" * 9, "confirmation": "a" * 9}),
            400,
            "10 ký tự",
        )
        # Confirmation mismatch -> 400
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "username": f"qa_pwms_{run_tag}", "password": "A" * 10, "confirmation": "B" * 10}),
            400,
            "khớp",
        )
        # 73 UTF-8 bytes with Vietnamese chars (36*'á' + 'a' = 37 chars, 73 bytes) -> 400
        pw_72b = "á" * 36
        pw_73b = pw_72b + "a"
        assert len(pw_72b.encode("utf-8")) == 72 and len(pw_73b) == 37 and len(pw_73b.encode("utf-8")) == 73
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "username": f"qa_pw73_{run_tag}", "password": pw_73b, "confirmation": pw_73b}),
            400,
            "72 byte",
        )
        # Exactly 72 UTF-8 bytes with Vietnamese chars -> 200 & can login
        u72 = f"qa_pw72_{run_tag}"
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "username": u72, "password": pw_72b, "confirmation": pw_72b}),
            200,
            u72,
        )
        c72 = qa.client()
        qa.sign_in(c72, u72, pw_72b)

        # Login with exact 72-byte password + 1 extra char (73 bytes) must reject cleanly (not truncate/500)
        res_over = qa.login(qa.client(), u72, pw_73b)
        qa.check(res_over, 200, "Thông tin đăng nhập không hợp lệ")
        assert urlsplit(res_over[1]).path == "/login"

        # Exactly 10 ASCII chars -> 200 + test password reset boundaries (9 chars / 73B -> 400, 72B -> 200)
        u10 = f"qa_pw10_{run_tag}"
        pw_10 = "Abcdef1234"
        acc_after_u10 = qa.check(
            qa.post(admin, accounts_url, {**base_u, "username": u10, "password": pw_10, "confirmation": pw_10}),
            200,
            u10,
        )
        u10_id = qa.cells(acc_after_u10, u10)[0]
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "id": u10_id, "password": "a" * 9, "confirmation": "a" * 9}),
            400,
            "10 ký tự",
        )
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "id": u10_id, "password": pw_73b, "confirmation": pw_73b}),
            400,
            "72 byte",
        )
        qa.check(
            qa.post(admin, accounts_url, {**base_u, "id": u10_id, "password": pw_72b, "confirmation": pw_72b}),
            200,
            u10,
        )
        qa.sign_in(qa.client(), u10, pw_72b)

    record("EDGE03 Biên mật khẩu UI11 & Login (9/10 ASCII, 72/73 byte UTF-8 tiếng Việt, lệch xác nhận)", test_password_boundaries)

    # ------------------------------------------------------------------
    # 4. Voucher line counts, quantity scale, duplicate item, HT11 & HT12
    # ------------------------------------------------------------------
    def test_voucher_boundaries():
        svc_form = qa.page(sales, "/ui/service")
        svc_item = extract_first_option(svc_form, "item")
        price = int(svc_item.split("|")[1])

        # 0 lines -> 400
        qa.check(qa.voucher(sales, "service", {"partner": 1, "item": [], "qty": [], "extra": [], "deposit": [], "due": []}, svc_form), 400)

        # 51 lines -> 400
        qa.check(
            qa.voucher(
                sales,
                "service",
                {
                    "partner": 1,
                    "item": [svc_item] * 51,
                    "qty": [1] * 51,
                    "extra": [0] * 51,
                    "deposit": [price] * 51,
                    "due": [str(qa.TODAY)] * 51,
                },
                svc_form,
            ),
            400,
            "1 đến 50",
        )

        # Exactly 50 lines -> 200
        rid50 = qa.receipt(
            qa.voucher(
                sales,
                "service",
                {
                    "partner": 1,
                    "item": [svc_item] * 50,
                    "qty": [1] * 50,
                    "extra": [0] * 50,
                    "deposit": [price] * 50,
                    "due": [str(qa.TODAY)] * 50,
                },
            ),
            "BM3",
        )
        assert int(rid50) > 0
        detail50 = qa.page(sales, f"/ui/delivery?id={rid50}")
        tbodies = re.findall(r"<tbody>(.*?)</tbody>", detail50, re.S)
        assert len(tbodies) >= 2, f"Kỳ vọng có bảng chi tiết dòng ở /ui/delivery?id={rid50}"
        stts = [int(x) for x in re.findall(r"<tr>\s*<td[^>]*>(\d+)</td>", tbodies[1])]
        assert stts == list(range(1, 51)), f"Bảng chi tiết phải có đúng 50 dòng STT 1..50, nhận {len(stts)} dòng"

        # Quantity scale boundaries on SAME flow (buy): 0.001 OK, 0.0001 -> 400, 10000000 -> 400, duplicate item on buy & sell -> 400
        qa.receipt(qa.voucher(warehouse, "buy", {"partner": 1, "item": 1, "qty": "0.001", "cost": 100000}), "BM2")
        qa.check(qa.voucher(warehouse, "buy", {"partner": 1, "item": 1, "qty": "0.0001", "cost": 100000}), 400)
        qa.check(qa.voucher(warehouse, "buy", {"partner": 1, "item": 1, "qty": "10000000", "cost": 100000}), 400)
        qa.check(
            qa.voucher(warehouse, "buy", {"partner": 1, "item": [1, 1], "qty": ["1", "1"], "cost": [100000, 100000]}),
            400,
            "một lần",
        )

        # HT11: 2-line sell failing on line 2 + duplicate product on sell -> both reject and keep stock unchanged
        sell_form = qa.page(manager, "/ui/sell")
        before_stock = qa.cells(qa.page(manager, "/ui/products?code=1"), "Nhẫn demo")[5]
        item1 = re.search(r"value='(1\|\d+)'", sell_form).group(1)
        item2 = re.search(r"value='(2\|\d+)'", sell_form).group(1)
        qa.check(
            qa.voucher(manager, "sell", {"partner": 1, "item": [item1, item1], "qty": ["1", "1"]}, sell_form),
            400,
            "một lần",
        )
        qa.check(
            qa.voucher(manager, "sell", {"partner": 1, "item": [item1, item2], "qty": ["1", "1000"]}, sell_form),
            400,
            "Không đủ tồn",
        )
        after_stock = qa.cells(qa.page(manager, "/ui/products?code=1"), "Nhẫn demo")[5]
        assert before_stock == after_stock, (before_stock, after_stock)

        # HT12: 2 lines of the same service on one voucher, delivered one by one (require rem > 0)
        rate_dec = Decimal(qa.hidden(svc_form, "rate"))
        dep = int((Decimal(price) * rate_dec / Decimal(100)).to_integral_value(rounding=ROUND_CEILING))
        rem = price - dep
        assert rem > 0, f"HT12 yêu cầu số dư > 0 sau khi cọc tối thiểu, nhận rem={rem} (rate={rate_dec}%)"
        rid_ht12 = qa.receipt(
            qa.voucher(
                manager,
                "service",
                {
                    "partner": 1,
                    "item": [svc_item, svc_item],
                    "qty": [1, 1],
                    "extra": [0, 0],
                    "deposit": [dep, dep],
                    "due": [str(qa.TODAY), str(qa.TODAY)],
                },
            ),
            "BM3",
        )
        b1 = qa.check(qa.post(manager, f"/ui/delivery?id={rid_ht12}", {"id": rid_ht12, "stt": 1, "amount": rem}), 200)
        assert qa.cells(b1, "Khách hàng minh họa")[-1] == "Chưa hoàn thành"
        b2 = qa.check(qa.post(manager, f"/ui/delivery?id={rid_ht12}", {"id": rid_ht12, "stt": 2, "amount": rem}), 200)
        assert qa.cells(b2, "Khách hàng minh họa")[-1] == "Hoàn thành"

    record("EDGE04 Biên dòng (0/50/51), số lượng (0.0001/10M), trùng SP, rollback HT11 và 2 dòng cùng DV HT12", test_voucher_boundaries)

    # ------------------------------------------------------------------
    # 5. Phone boundaries (save vs UI07 substring search)
    # ------------------------------------------------------------------
    def test_phone_boundaries():
        qa.check(qa.post(sales, "/ui/quick-customer", {"name": "QA SĐT 6", "phone": "090123", "return": "sell"}), 400)
        qa.check(qa.post(sales, "/ui/quick-customer", {"name": "QA SĐT 16", "phone": "+849012345678901", "return": "sell"}), 400)
        qa.check(qa.post(sales, "/ui/quick-customer", {"name": "QA SĐT 7", "phone": "0901234", "return": "sell"}), 200, "QA SĐT 7")
        qa.check(qa.post(sales, "/ui/quick-customer", {"name": "QA SĐT +14", "phone": "+84901234567890", "return": "sell"}), 200, "QA SĐT +14")
        # UI07 substring search accepts short phone fragments (<=15 chars) and filters non-matching phones out
        matched = qa.page(sales, "/ui/services?phone=090")
        unmatched = qa.page(sales, "/ui/services?phone=9999999")
        assert "Khách hàng minh họa" in matched or "/ui/delivery?id=" in matched
        assert "/ui/delivery?id=" not in unmatched, "Tìm SĐT không khớp không được trả phiếu"

    record("EDGE05 Biên SĐT khi lưu (6/7/+14/+15) và tìm kiếm chuỗi con ngắn trên UI07", test_phone_boundaries)

    # ------------------------------------------------------------------
    # 6. BM5 year-boundary & invalid period checks
    # ------------------------------------------------------------------
    def test_bm5_boundaries():
        qa.check(qa.request(warehouse, "/ui/stock?period=2026-12"), 200, "BM5 · 12/2026")
        qa.check(qa.request(warehouse, "/ui/stock?period=2027-01"), 200, "BM5 · 01/2027")
        qa.check(qa.request(warehouse, "/ui/stock?period=1899-12"), 400)
        qa.check(qa.request(warehouse, "/ui/stock?period=2026-00"), 400)
        qa.check(qa.request(warehouse, "/ui/stock?period=2026-13"), 400)

    record("EDGE06 Báo cáo BM5 ranh giới 12/2026–01/2027 và chặn kỳ không hợp lệ", test_bm5_boundaries)

    # ------------------------------------------------------------------
    # 7. CL01-CL04 regression checks
    # ------------------------------------------------------------------
    rules = "/ui/rules"

    def rule_form(agent, kind):
        body = qa.page(agent, rules)
        return next(form for form in re.findall(r"<form\b[^>]*>.*?</form>", body, re.S)
                    if f"name='kind' value='{kind}'" in form)

    def current_rule_value(form, rule_id):
        option = re.search(rf"<option value='{re.escape(rule_id)}'[^>]*data-current='([^']+)'", form)
        assert option, f"Không có giá trị hiện hành của đối tượng {rule_id}"
        return Decimal(option[1])

    def restore_rule(agent, fields, original):
        latest = rule_form(agent, fields["kind"])
        latest_value = current_rule_value(latest, fields["id"])
        if latest_value != original:
            restore = {**fields, "value": original, "expected": latest_value}
            qa.check(qa.post(agent, rules, restore, latest), 200, "Đã lưu thành công.")
        assert current_rule_value(rule_form(agent, fields["kind"]), fields["id"]) == original, "CL04: khôi phục giá trị gốc"

    def test_cl_audit():
        products = "/ui/products"
        active = qa.page(manager, products)
        both = qa.page(manager, products + "?status=all")
        inactive = qa.page(manager, products + "?status=inactive")
        assert "Nhẫn demo" in active and "SP đã ngừng" not in active, "CL01: mặc định chỉ hiện SP đang hoạt động"
        assert "Nhẫn demo" in both and "SP đã ngừng" in both, "CL01: Tất cả phải hiện cả hai trạng thái"
        assert "SP đã ngừng" in inactive and "Nhẫn demo" not in inactive, "CL01: lọc riêng SP ngừng"

        for kind in ("product", "type", "unit", "customer", "supplier", "service"):
            tab = qa.page(manager, f"/ui/catalog?kind={kind}")
            filters = re.search(r"<form method='get'[^>]*>(.*?)</form>", tab, re.S)
            assert filters and "name='q'" in filters[1] and "name='status'" in filters[1], f"CL02: thiếu bộ lọc tab {kind}"
            assert qa.hidden(filters[1], "kind") == kind, f"CL02: bộ lọc phải giữ tab {kind}"

        units = "/ui/catalog?kind=unit"
        name_query = urlencode({"q": "Cá"})
        by_name = qa.page(manager, f"{units}&{name_query}")
        assert qa.cells(by_name, "Cái")[0] == "1" and ">Chỉ</td>" not in by_name, "CL02: lọc theo tên"
        assert qa.cells(qa.page(manager, units + "&q=1&status=1"), "Cái")[2] == "Có", "CL02: lọc theo mã và trạng thái"
        qa.check(qa.request(manager, units + "&q=1&status=0"), 200, "Không có dữ liệu")
        inactive_units = qa.page(manager, units + "&status=0")
        assert qa.cells(inactive_units, "Lượng")[2] == "Không" and ">Cái</td>" not in inactive_units, "CL02: lọc ngừng sử dụng"

        kind = "LOI_NHUAN"
        fa = rule_form(manager, kind)
        fb = rule_form(manager, kind)
        rule_id = extract_first_option(fa, "id")
        orig_rate = current_rule_value(fa, rule_id)
        expected_b = current_rule_value(fb, rule_id)
        assert rule_id == extract_first_option(fb, "id")
        assert orig_rate == expected_b
        fields = {"kind": kind, "id": rule_id}
        unchanged = {**fields, "value": orig_rate}
        qa.check(qa.post(manager, rules, unchanged, fa), 400, "không có thay đổi")
        qa.check(qa.post(manager, rules, {**unchanged, "expected": orig_rate}, fa), 400, "không có thay đổi")

        step = 1 if orig_rate <= Decimal("997.99") else -1
        rate_v1, rate_v2 = orig_rate + step, orig_rate + 2 * step
        try:
            qa.check(qa.post(manager, rules, {**fields, "value": rate_v1, "expected": orig_rate}, fa), 200, "Đã lưu thành công.")
            qa.check(qa.post(manager, rules, {**fields, "value": rate_v2, "expected": expected_b}, fb), 400, "đã bị thay đổi")
            assert current_rule_value(rule_form(manager, kind), rule_id) == rate_v1, "CL04: giữ nguyên giá trị đã lưu từ form đầu"
        finally:
            restore_rule(manager, fields, orig_rate)

    record("AUDIT07 CL01–CL04: bộ lọc UI06/UI10, lưu trùng và biểu mẫu cũ UI13", test_cl_audit)

    # ------------------------------------------------------------------
    # 8. Concurrent edits to the same service price in UI13
    # ------------------------------------------------------------------
    def test_concurrent_rules():
        other_manager = qa.client()
        qa.sign_in(other_manager, "quanly")
        kind = "GIA_DV"
        fa = rule_form(manager, kind)
        fb = rule_form(other_manager, kind)
        rule_id = extract_first_option(fa, "id")
        original = current_rule_value(fa, rule_id)
        assert current_rule_value(fb, rule_id) == original
        fields = {"kind": kind, "id": rule_id}
        step = 1 if original <= 999999999999999997 else -1
        prices = (original + step, original + 2 * step)
        barrier = Barrier(2)

        def save_price(agent, form, price):
            barrier.wait(timeout=10)
            return qa.post(agent, rules, {**fields, "value": price, "expected": original}, form)

        try:
            with ThreadPoolExecutor(max_workers=2) as pool:
                results = list(pool.map(save_price, (manager, other_manager), (fa, fb), prices))

            statuses = [result[0] for result in results]
            assert sorted(statuses) == [200, 400], statuses
            qa.check(results[statuses.index(200)], 200, "Đã lưu thành công.")
            qa.check(results[statuses.index(400)], 400, "đã bị thay đổi")
            assert current_rule_value(rule_form(manager, kind), rule_id) == prices[statuses.index(200)]
        finally:
            restore_rule(manager, fields, original)

    record("EDGE09 Hai phiên cùng đổi giá dịch vụ UI13: đúng 1 thành công, 1 bị chặn và khôi phục giá gốc", test_concurrent_rules)

    # ------------------------------------------------------------------
    # 9. Optional login rate-limit check (prefer --rate-limit-only on clean window)
    # ------------------------------------------------------------------
    if args.include_rate_limit:
        record("EDGE08 Rate limit đăng nhập trả HTTP 429 (cửa sổ đang chạy)", test_rate_limit, False)

    print(f"TOTAL EXTENDED: {sum(RESULTS)}/{len(RESULTS)} PASS")
    return 0 if all(RESULTS) else 1


if __name__ == "__main__":
    raise SystemExit(main())
