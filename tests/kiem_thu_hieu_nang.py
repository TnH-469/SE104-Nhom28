"""Local HTTP performance smoke benchmark (1 warmup + 10 sequential runs per endpoint).

Matches bang-chung/perf.py methodology:
- Separates form/CSRF preparation from POST timing so only POST round-trip is measured.
- Verifies HTTP status, final URL/marker after stopping the timer.
- Note: creates 33 vouchers (11 buy + 11 sell + 11 service) and updates buy price on product 1; run on an isolated QA DB.

Usage:
    ANHKIM_BASE_URL=http://127.0.0.1:58082 python3 tests/kiem_thu_hieu_nang.py
"""
from __future__ import annotations

import re
import statistics
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kiem_thu_anh_kim as qa  # noqa: E402


def measure(label: str, prepare, action, verify) -> None:
    ctx = prepare()
    verify(action(ctx))  # warmup
    samples = []
    for _ in range(10):
        ctx = prepare()
        t0 = time.perf_counter()
        res = action(ctx)
        elapsed_ms = round((time.perf_counter() - t0) * 1000, 2)
        verify(res)
        samples.append(elapsed_ms)
    print(f"{label}: median={statistics.median(samples):.2f}ms max={max(samples):.2f}ms samples={samples}")


def main() -> int:
    m = qa.client()
    qa.sign_in(m, "quanly")

    measure(
        "products?name=demo",
        lambda: None,
        lambda _: qa.request(m, "/ui/products?name=demo"),
        lambda r: qa.check(r, 200, "Nhẫn demo"),
    )
    measure(
        "services?number=1",
        lambda: None,
        lambda _: qa.request(m, "/ui/services?number=1"),
        lambda r: qa.check(r, 200, "Tra cứu phiếu dịch vụ"),
    )
    measure(
        "stock?period=2026-10",
        lambda: None,
        lambda _: qa.request(m, "/ui/stock?period=2026-10"),
        lambda r: qa.check(r, 200, "BM5 · 10/2026"),
    )

    def prep_buy():
        form = qa.page(m, "/ui/buy")
        return form, qa.hidden(form, "request_id")

    measure(
        "buy",
        prep_buy,
        lambda ctx: qa.post(
            m,
            "/ui/buy",
            {"request_id": ctx[1], "partner": 1, "item": 1, "qty": 1, "cost": 1200000},
            ctx[0],
        ),
        lambda r: qa.receipt(r, "BM2"),
    )

    def prep_sell():
        form = qa.page(m, "/ui/sell")
        item = re.search(r"value='(1\|\d+)'", form).group(1)
        return form, qa.hidden(form, "request_id"), item

    measure(
        "sell",
        prep_sell,
        lambda ctx: qa.post(
            m,
            "/ui/sell",
            {"request_id": ctx[1], "partner": 1, "item": ctx[2], "qty": 1},
            ctx[0],
        ),
        lambda r: qa.receipt(r, "BM1"),
    )

    def prep_service():
        form = qa.page(m, "/ui/service")
        item = re.search(r"value='(1\|\d+)'", form).group(1)
        price = int(item.split("|")[1])
        rate = qa.hidden(form, "rate")
        return form, qa.hidden(form, "request_id"), item, price, rate

    measure(
        "service",
        prep_service,
        lambda ctx: qa.post(
            m,
            "/ui/service",
            {
                "request_id": ctx[1],
                "rate": ctx[4],
                "partner": 1,
                "item": ctx[2],
                "qty": 1,
                "extra": 0,
                "deposit": ctx[3],
                "due": str(qa.TODAY),
            },
            ctx[0],
        ),
        lambda r: qa.receipt(r, "BM3"),
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
