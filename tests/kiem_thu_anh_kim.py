"""Run 43 functional HTTP checks against a freshly seeded, isolated QA instance.

Usage:
    python tests/kiem_thu_anh_kim.py
    ANHKIM_BASE_URL=http://127.0.0.1:58083 python tests/kiem_thu_anh_kim.py
"""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from html import unescape
from http.cookiejar import CookieJar
from io import BytesIO
from threading import Barrier
from urllib.error import HTTPError
from urllib.parse import urlencode, urlsplit, parse_qs
from urllib.request import HTTPCookieProcessor, build_opener
from xml.etree import ElementTree
from zipfile import ZipFile
import os
import re

BASE = os.environ.get("ANHKIM_BASE_URL", "http://127.0.0.1:58083").rstrip("/")
TODAY = datetime.now(timezone(timedelta(hours=7))).date()
RESULTS: list[bool] = []
DEMO = os.environ.get("ANHKIM_DEMO_PASSWORD", "Demo@12345")


def record(title, fn, *args):
    try:
        fn(*args)
        RESULTS.append(True)
        print("PASS " + title, flush=True)
    except Exception as error:
        RESULTS.append(False)
        print(f"FAIL {title} | {type(error).__name__}: {error}", flush=True)


def client():
    return build_opener(HTTPCookieProcessor(CookieJar()))


def request(agent, path, form=None):
    data = None if form is None else urlencode(form, doseq=True).encode()
    try:
        response = agent.open(BASE + path, data=data, timeout=16)
    except HTTPError as error:
        response = error
    with response:
        raw = response.read()
        content_type = response.headers.get("Content-Type", "")
        if "spreadsheetml" in content_type:
            return response.code, response.url, raw
        return response.code, response.url, unescape(raw.decode(errors="replace"))


def check(result, status=200, *markers):
    code, url, body = result
    snippet = " ".join(re.sub(r"<[^>]*>", " ", str(body)).split())[-280:]
    assert code == status, (urlsplit(url).path, status, code, snippet)
    for marker in markers:
        assert marker in body, (marker, snippet)
    return body


def hidden(body, name):
    return re.search(r"name='" + re.escape(name) + r"' value='([^']*)'", body)[1]


def token(body):
    return hidden(body, "__RequestVerificationToken")


def page(agent, path):
    return check(request(agent, path))


def post(agent, route, fields, body=None):
    form = page(agent, route) if body is None else body
    return request(agent, route.split("?")[0], {"__RequestVerificationToken": token(form), **fields})


def login(agent, user, password=DEMO):
    return post(agent, "/login", {"username": user, "password": password})


def sign_in(agent, user, password=DEMO):
    result = login(agent, user, password)
    check(result, 200, "Xin chào")
    assert urlsplit(result[1]).path == "/"


def cells(body, label):
    for row in re.findall(r"<tr\b[^>]*>(.*?)</tr>", body, re.S):
        result = [
            re.sub(r"<[^>]+>", "", cell).strip()
            for cell in re.findall(r"<td\b[^>]*>(.*?)</td>", row, re.S)
        ]
        if label in result:
            return result
    raise AssertionError(f"Không có dòng {label}")


def integer(text):
    return int(re.sub(r"\D", "", text))


def voucher(agent, screen, fields, body=None):
    path = f"/ui/{screen}"
    body = body or page(agent, path)
    fields = {"request_id": hidden(body, "request_id"), **fields}
    if screen == "service":
        fields.setdefault("rate", hidden(body, "rate"))
    return post(agent, path, fields, body)


def receipt(result, marker):
    check(result, 200, marker, "data-print")
    return parse_qs(urlsplit(result[1]).query)["receipt"][0]


def lookup_stock(agent, expected):
    row = cells(page(agent, "/ui/products?code=1&name=demo"), "Nhẫn demo")
    assert row[0] == "1" and "Cái" in row and str(expected) in row, row


def run_suite():
    manager, warehouse, sales, admin = (client() for _ in range(4))
    for agent, username in zip((manager, warehouse, sales, admin), ("quanly", "nvkho", "nvban", "admin")):
        record("UC09 đăng nhập " + username, sign_in, agent, username)

    def login_rejected(agent, name, password):
        result = login(agent, name, password)
        check(result, 200, "Thông tin đăng nhập không hợp lệ")
        assert urlsplit(result[1]).path == "/login"

    record("UC09 sai mật khẩu", login_rejected, client(), "quanly", "incorrect")
    record("UC09 kho không có quyền bán", check, request(warehouse, "/ui/sell"), 403)
    record("UC09 nhân viên bán không được mua", check, request(sales, "/ui/buy"), 403)
    record("UC09 quản lý không có quyền quản trị", check, request(manager, "/ui/accounts"), 403)
    record("UC09 admin không có quyền tra cứu kho", check, request(admin, "/ui/stock"), 403)
    record("UC09 từ chối lưu khi thiếu token biểu mẫu", check, request(manager, "/ui/buy", {"partner": "1"}), 400)
    record("UC04 lọc sản phẩm theo mã, tên và tồn", lookup_stock, warehouse, 12)
    record("UC04 tìm không có kết quả", check, request(sales, "/ui/products?code=999999"), 200, "Không có dữ liệu")
    record("UC04 từ chối khoảng giá đảo", check, request(sales, "/ui/products?min=20&max=10"), 400)

    def bm5():
        route = "/ui/stock?period=2026-10"
        report = check(request(warehouse, route), 200, "BM5", "Xuất Excel", "data-print")
        row = cells(report, "Nhẫn demo")
        assert [integer(x) for x in row[2:6]] == [10, 5, 3, 12], row
        assert "SP tạo sau kỳ" not in report
        assert "SP đã ngừng" in report
        xlsx = check(request(warehouse, route + "&export=xlsx"))
        with ZipFile(BytesIO(xlsx)) as book:
            root = ElementTree.fromstring(book.read("xl/worksheets/sheet1.xml"))
        ns = {"x": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
        first = next(row for row in root.findall(".//x:row", ns) if "Nhẫn demo" in "".join(row.itertext()))
        assert [float(x.text) for x in first.findall(".//x:v", ns)] == [1, 10, 5, 3, 12]

    record("UC05 báo cáo BM5 và Excel khớp 10 + 5 − 3 = 12", bm5)
    record("UC05 từ chối tháng không hợp lệ", check, request(warehouse, "/ui/stock?period=2026-13"), 400)

    def quick(screen, agent, name, phone, extra, expected):
        result = post(agent, "/ui/" + screen, {"name": name, "phone": phone, "address": "QA", **extra})
        body = check(result, 200, name)
        assert urlsplit(result[1]).path == expected
        selected = parse_qs(urlsplit(result[1]).query)["partner"][0]
        assert re.search(r"<option value='" + selected + r"'[^>]*\bselected\b", body)
        return selected

    def quick_flows():
        quick("quick-customer", sales, "QA Khách bán", "0900000091", {"return": "sell"}, "/ui/sell")
        quick("quick-customer", sales, "QA Khách dịch vụ", "0900000092", {"return": "service"}, "/ui/service")
        quick("quick-supplier", warehouse, "QA Nhà cung cấp", "0900000093", {}, "/ui/buy")

    record("UC01–03 thêm nhanh đối tác, quay về phiếu và chọn đúng", quick_flows)
    record("UC01–03 từ chối điện thoại sai", check, post(sales, "/ui/quick-customer", {"name": "QA", "phone": "abc"}), 400)

    old_sale = page(sales, "/ui/sell")
    purchase = {"partner": 1, "item": 1, "qty": 5, "cost": 1200000}
    sale = {"partner": 1, "item": "1|1320000", "qty": 2}

    def buy():
        form = page(warehouse, "/ui/buy")
        check(voucher(warehouse, "buy", {**purchase, "cost": 0}), 400)
        assert receipt(voucher(warehouse, "buy", purchase, form), "BM2") == receipt(
            voucher(warehouse, "buy", purchase, form), "BM2"
        )
        lookup_stock(warehouse, 17)
        check(voucher(warehouse, "buy", {**purchase, "qty": 6}, form), 400)

    record("UC02 mua 5, tồn 17, chống lưu lặp và từ chối giá 0", buy)
    record("UC01 giá bán cũ bị từ chối", check, voucher(sales, "sell", {**sale, "item": "1|1100000"}, old_sale), 400, "đã thay đổi")
    record("UC01 bán vượt tồn bị từ chối", check, voucher(sales, "sell", {**sale, "qty": 18}), 400, "Không đủ tồn")

    def sell():
        form = page(sales, "/ui/sell")
        result = voucher(sales, "sell", sale, form)
        rid = receipt(result, "BM1")
        assert integer(cells(result[2], "Nhẫn demo")[-1]) == 2640000
        assert rid == receipt(voucher(sales, "sell", sale, form), "BM1")
        lookup_stock(sales, 15)

    record("UC01 bán 2 đúng giá, tồn 15, gửi lại vẫn cùng số phiếu", sell)

    def concurrent_sales():
        barrier = Barrier(2)

        def send(agent):
            form = page(agent, "/ui/sell")
            barrier.wait(timeout=10)
            return voucher(agent, "sell", {**sale, "qty": 8}, form)

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(send, (sales, manager)))
        assert sorted(r[0] for r in results) == [200, 400], [r[0] for r in results]
        for res in results:
            check(res, 200, "BM1") if res[0] == 200 else check(res, 400, "Không đủ tồn")
        lookup_stock(sales, 7)

    record("UC01 hai phiên bán 8 khi tồn 15, đúng một phiếu lưu", concurrent_sales)

    service = {"partner": 1, "item": "1|600000", "qty": 1, "extra": 0, "deposit": 300000, "due": str(TODAY)}
    record("UC03 cọc dưới 50% bị từ chối", check, voucher(sales, "service", {**service, "deposit": 299999}), 400)
    record("UC03 cọc vượt thành tiền bị từ chối", check, voucher(sales, "service", {**service, "deposit": 600001}), 400)
    record("UC03 ngày hẹn quá khứ bị từ chối", check, voucher(sales, "service", {**service, "due": str(TODAY - timedelta(days=1))}), 400, "Ngày giao")

    def new_service():
        form = page(sales, "/ui/service")
        result = voucher(sales, "service", service, form)
        first = receipt(result, "BM3")
        assert first == receipt(voucher(sales, "service", service, form), "BM3")
        check(request(sales, "/ui/services?number=" + first), 200, f"/ui/delivery?id={first}")

    record("UC03–04 cọc đúng 50%, lưu và tìm BM3, chống lưu lặp", new_service)
    record(
        "UC04 kho xem dịch vụ mà không có nút bàn giao",
        lambda: check(request(warehouse, "/ui/delivery?id=1"), 200, "BM3")
        and ("Tiền thực thu" not in page(warehouse, "/ui/delivery?id=1") or (_ for _ in ()).throw(AssertionError("Kho thấy nút giao"))),
    )
    delivery = {"id": 1, "stt": 2, "amount": 700000}
    record("UC04 kho bị từ chối bàn giao", check, post(warehouse, "/ui/delivery?id=1", delivery), 403)
    record("UC04 thu thiếu 1 đồng bị từ chối", check, post(sales, "/ui/delivery?id=1", {**delivery, "amount": 699999}), 400, "tiền còn lại")

    def handover():
        result = post(sales, "/ui/delivery?id=1", delivery)
        check(result, 200, "Hoàn thành", "Đã giao")
        assert integer(cells(result[2], "Khách hàng minh họa")[-2]) == 0
        check(post(sales, "/ui/delivery?id=1", delivery), 400, "đã được giao")

    record("UC04 bàn giao thu đủ, số dư 0, từ chối giao lại", handover)

    def catalog(kind, label, fields):
        route = "/ui/catalog?kind=" + kind
        base = {"id": 0, "kind": kind, "name": label, "active": 1, **fields}
        row = cells(check(post(manager, route, base)), label)
        key = row[0]
        edited = label + " Sửa"
        data = {**base, "id": key, "name": edited}
        body = check(post(manager, route, data))
        assert cells(body, edited)[2] == "Có"
        data.pop("active")
        body = check(post(manager, route, data))
        assert cells(body, edited)[2] == "Không"
        body = check(post(manager, route, {**data, "active": 1}))
        assert cells(body, edited)[2] == "Có"

    for kind, fields in {
        "unit": {},
        "type": {"ref": 1, "price": 5},
        "product": {"ref": 1, "price": 10000, "amount": 0, "date": str(TODAY)},
        "customer": {"phone": "0900000088"},
        "supplier": {"phone": "0900000089", "address": "QA"},
        "service": {"price": 35000},
    }.items():
        record("UC06 thêm, sửa, ngừng và mở lại " + kind, catalog, kind, "QA Catalog " + kind, fields)

    def retire_product():
        route = "/ui/catalog?kind=product&id=1"
        product = {"id": 1, "kind": "product", "name": "Nhẫn demo", "ref": 1}
        check(post(manager, route, product), 200)
        try:
            for who, screen in ((sales, "sell"), (warehouse, "buy")):
                assert "Nhẫn demo" not in page(who, "/ui/" + screen)
            assert "Nhẫn demo" in page(sales, "/ui/sell?receipt=1")
            assert "Nhẫn demo" in page(warehouse, "/ui/stock?period=2026-10")
        finally:
            check(post(manager, route, {**product, "active": 1}), 200)

    record("UC06 sản phẩm ngừng bị ẩn khi lập phiếu nhưng giữ lịch sử", retire_product)

    def rule(kind, value, key=None):
        fields = {"kind": kind, "value": value}
        if key is not None:
            fields["id"] = key
        return post(manager, "/ui/rules", fields)

    def profit():
        check(rule("LOI_NHUAN", 20, 1))
        assert "1|1440000" in page(sales, "/ui/sell")
        original = cells(page(sales, "/ui/sell?receipt=1"), "Nhẫn demo")
        assert integer(original[-2]) == 1100000, original

    record("UC10 đổi tỷ lệ lợi nhuận, giữ giá chứng từ cũ", profit)
    record("UC10 chặn đổi đơn vị của loại đã có lịch sử", check, rule("DON_VI", 2, 1), 400, "không thể đổi đơn vị")
    record("UC10 đổi đơn vị của loại chưa có lịch sử", check, rule("DON_VI", 2, 3), 200)

    def service_rules():
        form = page(sales, "/ui/service")
        check(rule("GIA_DV", 650000, 1))
        check(voucher(sales, "service", service, form), 400, "Giá dịch vụ đã thay đổi")
        stale_rate = page(sales, "/ui/service")
        check(rule("TRA_TRUOC", 60))
        new_data = {**service, "item": "1|650000", "deposit": 390000}
        check(voucher(sales, "service", new_data, stale_rate), 400, "Tỷ lệ trả trước đã thay đổi")
        receipt(voucher(sales, "service", new_data), "BM3")
        assert integer(cells(page(sales, "/ui/delivery?id=1"), "Khách hàng minh họa")[4]) == 2800000
        check(rule("TRA_TRUOC", 101), 400)

    record("UC10 đổi giá dịch vụ và tỷ lệ cọc, từ chối phiếu mở từ trước", service_rules)

    def account_and_role():
        roles = "/ui/roles"
        accounts = "/ui/accounts"
        new_role = {"id": 0, "name": "QA Nhóm", "permission": [5, 7]}
        check(post(admin, roles, {"id": 0, "name": "QA Nhóm rỗng"}), 400)
        group_id = cells(check(post(admin, roles, new_role)), "QA Nhóm")[0]
        check(post(admin, roles, {**new_role, "id": group_id, "name": "QA Nhóm sửa", "permission": [5]}))
        new_user = {
            "id": 0,
            "username": "qa_nhom28",
            "name": "QA Tài khoản",
            "group": group_id,
            "password": "QaTempPass123!",
            "confirmation": "QaTempPass123!",
        }
        result = check(post(admin, accounts, new_user))
        account_id = cells(result, "qa_nhom28")[0]
        assert "qa_nhom28" in page(admin, accounts + "?q=qa_nhom28")
        assert "nvkho" not in page(admin, accounts + "?q=qa_nhom28").split("<tbody>", 1)[1].split("</tbody>", 1)[0]
        check(post(admin, roles, {"id": group_id, "operation": "delete"}), 400)
        qa = client()
        sign_in(qa, "qa_nhom28", new_user["password"])
        page(qa, "/ui/products")
        check(request(qa, "/ui/stock"), 403)
        record("UC07–08 thêm/sửa nhóm, tạo/tìm tài khoản, cấp quyền và chặn xóa nhóm đang dùng", lambda: None)
        lock = {"id": account_id, "operation": "lock", "lock": 1}
        check(post(admin, accounts, lock))
        assert urlsplit(request(qa, "/ui/products")[1]).path == "/login"
        login_rejected(client(), "qa_nhom28", new_user["password"])
        check(post(admin, accounts, {**lock, "lock": 0}))
        sign_in(qa, "qa_nhom28", new_user["password"])
        updated = {
            **new_user,
            "id": account_id,
            "name": "QA Tài khoản sửa",
            "password": "QaNewPass123!",
            "confirmation": "QaNewPass123!",
        }
        managed_group = cells(page(admin, roles), "Nhân viên Kho")[0]
        check(post(admin, accounts, {**updated, "group": managed_group}), 200, "QA Tài khoản sửa")
        login_rejected(client(), "qa_nhom28", new_user["password"])
        sign_in(qa, "qa_nhom28", updated["password"])
        page(qa, "/ui/stock")
        check(post(admin, roles, {"id": group_id, "operation": "delete"}))
        assert "QA Nhóm sửa" not in page(admin, roles)
        admin_row = cells(page(admin, accounts), "admin")
        check(post(admin, accounts, {**lock, "id": admin_row[0]}), 400)
        check(post(admin, roles, {"id": admin_row[3], "name": "Quản trị hệ thống", "permission": [5]}), 400)
        check(post(qa, "/logout", {}, page(qa, "/")), 200, "Đăng nhập")
        assert urlsplit(request(qa, "/ui/stock")[1]).path == "/login"

    record("UC07–09 khóa/mở, hết quyền phiên cũ, đổi nhóm/mật khẩu, bảo vệ admin và đăng xuất", account_and_role)

    print(f"TOTAL: {sum(RESULTS)}/{len(RESULTS)} PASS")
    return all(RESULTS)


if __name__ == "__main__":
    raise SystemExit(0 if run_suite() else 1)
