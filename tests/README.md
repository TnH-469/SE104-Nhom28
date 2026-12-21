# Bộ kiểm thử tự động — Tiệm vàng Ánh Kim (SE104 · Nhóm 28)

Thư mục này tập trung toàn bộ kịch bản kiểm thử tự động (HTTP tích hợp, ca biên/đồng thời/bảo mật, trigger & toàn vẹn SQL, E2E trình duyệt Playwright và đo hiệu năng cục bộ).

> **Quan trọng:** Luôn chạy trên bản triển khai QA có volume SQL riêng khởi tạo sạch từ `schema.sql` + `seed.sql` (chạy `bash chay_thu_giao_dien.sh` mở cổng mặc định `58082`, hoặc `docker compose up` trực tiếp dùng cổng `5080` nếu không đặt `ANHKIM_PORT`), không chạy trực tiếp lên dữ liệu đang dùng.
>
> **Lưu ý giới hạn đăng nhập (`Program.cs`):** Máy chủ giới hạn **10 yêu cầu `POST /login` / phút / IP** (quá ngưỡng trả HTTP 429). `kiem_thu_anh_kim.py` dùng đúng 10 lượt `POST /login`; hãy chờ qua cửa sổ 1 phút (hoặc khởi động lại phiên QA sạch) trước khi chạy suite tiếp theo và luôn chạy `--rate-limit-only` ở bước cuối cùng.
>
> **Ghi chú HT15:** Kịch bản sao lưu `BACKUP WITH CHECKSUM` và phục hồi sang CSDL riêng (`HT15`) có bằng chứng riêng trong gói ZIP (`check.txt`, `restore.txt`); bộ script trong `tests/` chưa tự động hóa `HT15`.

## Danh sách kịch bản

| Tệp | Phạm vi kiểm thử | Ánh xạ báo cáo |
|---|---|---|
| `kiem_thu_anh_kim.py` | 43 nhóm kiểm tra HTTP nền tảng (đăng nhập 4 vai trò, phân quyền 403, CSRF 400, BM1–BM5, Excel `.xlsx`, bán đồng thời 2 luồng, dịch vụ/giao dòng, 6 danh mục, 4 quy định, tài khoản/nhóm quyền). **Không chạy Python với cờ `-O`.** | Mục `3.4.5` · `Bảng 3.54` (`HT01–HT16`) |
| `kiem_thu_bien_va_dong_thoi.py` | Các ca biên & đồng thời mở rộng: `Db.RunOnce` khác payload/user/loại phiếu (cùng `quanly`), 2 phiên cùng xác nhận giao 1 dòng dịch vụ + đối soát sau giao, biên mật khẩu (`9/10` ASCII, `72/73` byte UTF-8 tiếng Việt), biên dòng (`0/1/50/51`) & số lượng (`0.001`/`0.0001`/`9999999.999`/`10000000`), trùng SP (mua & bán), rollback `HT11`, 2 dòng cùng DV `HT12`, biên SĐT + đối chiếu UI07, ranh giới kỳ BM5 (`12/2026–01/2027`), kiểm toán `CL01–CL04` (đủ 6 tab + khôi phục giá gốc) và chế độ tách riêng `--rate-limit-only` (HTTP 429). | Mục `3.4.5` · `Bảng 3.55–3.56` |
| `kiem_thu_sql_triggers.sql` | Đối soát toàn vẹn dữ liệu (`0` sai lệch tồn kho/tổng tiền/trạng thái; ném lỗi `59999` nếu lệch) + kiểm thử trực tiếp các mã lỗi SQL `51012` (cấm DELETE 6 danh mục), `51010` (cấm sửa tồn đầu & ngày áp dụng tồn đầu), `51011` (đổi loại SP), `51009` (đổi ĐVT), `51005` (ngày trước mốc tồn), `50009` (cọc dưới tối thiểu), `50013` (xác nhận giao lần hai) và `50017` (bảo vệ Admin cuối cùng) trong `TRANSACTION` + `ROLLBACK` an toàn. | Mục `3.2.7` · `Bảng 3.24` & `3.56` |
| `kiem_thu_ui.cjs` | Playwright (Microsoft Edge headless): preview realtime `[data-line-preview]` + `[data-total-preview]` trên UI03 & UI05, giữ nháp UI03 khi vượt tồn (kiểm HTTP 400 + alert), E2E thêm nhanh khách hàng khôi phục nháp `sessionStorage` (`HT05`), hộp thoại xác nhận Khóa/Hủy (không phát POST)/Mở khóa UI11 với `finally` đảm bảo khôi phục trạng thái. | Mục `3.4.5` · `Hình 3.26–3.27` |
| `kiem_thu_hieu_nang.py` | Đo hiệu năng phản hồi HTTP cục bộ cho 6 thao tác chính (1 lần làm nóng + 10 lần tuần tự, tách khâu lấy biểu mẫu CSRF khỏi đồng hồ đo POST; lưu ý tạo thêm 33 phiếu trong CSDL QA). | Mục `1.2.3` (`Bảng 1.8`) & `3.4.5.4` |

## Thứ tự chạy chuẩn (trên máy có Docker + Python 3 + Node/Playwright)

```bash
# 1. Khởi chạy môi trường QA sạch bằng script chuẩn (cổng mặc định 58082; Compose trực tiếp là 5080)
bash chay_thu_giao_dien.sh
export ANHKIM_BASE_URL=http://127.0.0.1:58082

# 2. Chạy 43 nhóm kiểm tra HTTP nền tảng (dùng 10 POST /login)
python3 tests/kiem_thu_anh_kim.py

# 3. Chờ qua cửa sổ 60 giây (rate limit 10 login/phút/IP), rồi chạy bộ biên & đồng thời
sleep 65
python3 tests/kiem_thu_bien_va_dong_thoi.py

# 4. Chạy kiểm thử trình duyệt (cần cài playwright: npm i playwright)
node tests/kiem_thu_ui.cjs

# 5. Chạy đối soát & kiểm thử trigger SQL trong container db (dùng đúng service db & $MSSQL_SA_PASSWORD trong compose.yaml)
docker compose exec -T db sh -c \
  '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -f 65001 -d AnhKimDemo' \
  < tests/kiem_thu_sql_triggers.sql

# 6. Đo hiệu năng HTTP cục bộ (nên chạy trên bản QA riêng vì tạo thêm 33 phiếu)
python3 tests/kiem_thu_hieu_nang.py

# 7. Chạy riêng bài kiểm tra rate limit đăng nhập (chạy sau cùng trên cửa sổ 60 giây sạch)
sleep 65
python3 tests/kiem_thu_bien_va_dong_thoi.py --rate-limit-only
```
