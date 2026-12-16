# Tiệm vàng Ánh Kim — Hệ thống quản lý cửa hàng vàng bạc đá quý (SE104.R13 – Nhóm 28)

## Thành viên nhóm

Đồ án môn học **Nhập môn Công nghệ Phần mềm** — Lớp **SE104.R13** — **Nhóm 28** (Trường Đại học Công nghệ Thông tin, ĐHQG-HCM):

| STT | Họ và tên | MSSV |
| :-: | --- | --- |
| 1 | Trần Nhật Hoàng | 24520571 |
| 2 | Nguyễn Khoa Nguyên | 24521190 |
| 3 | Nguyễn Hoàng Thiên Phúc | 24521389 |
| 4 | Đoàn Đình Minh Tú | 24521906 |
| 5 | Lê Thanh Truyền | 24521902 |

## Chạy nhanh bằng Docker

1. Đảm bảo đã bật Docker Engine / Docker Desktop, có Docker Compose v2, Bash và Python 3.
2. Mở Terminal tại thư mục chứa `compose.yaml`.
3. Chạy lệnh:
   ```bash
   bash chay_thu_giao_dien.sh
   ```
4. Chờ thông báo ứng dụng sẵn sàng, sau đó mở `http://127.0.0.1:58082` (hoặc địa chỉ script in ra).
5. Tài khoản demo: `admin`, `quanly`, `nvban`, `nvkho` — mật khẩu mặc định: `Demo@12345`.
6. Dừng ứng dụng bằng `docker compose stop` (giữ nguyên dữ liệu trong volume; chỉ dùng `docker compose down -v` khi muốn khởi tạo lại CSDL sạch).

## Kiến trúc & cấu trúc thư mục

Ứng dụng web sử dụng **ASP.NET Core Minimal API (.NET 10)** kết hợp **SQL Server 2022**. Toàn bộ quy tắc nghiệp vụ cốt lõi (tính giá, kiểm tra tồn kho, khóa đồng thời, bảo toàn giá lịch sử, xóa mềm và phân quyền) được đảm bảo tập trung tại tầng Stored Procedure / Trigger / Constraint của SQL Server, đi kèm cơ chế chống lập trùng phiếu (`YEU_CAU_LAP_PHIEU`).

```text
AnhKim_SE104/
├── AnhKim.csproj               # Cấu hình dự án .NET 10
├── Dockerfile                  # Đóng gói container chạy với quyền non-root (USER app)
├── compose.yaml                # Khởi chạy SQL Server 2022 + Web app
├── chay_thu_giao_dien.sh       # Script khởi tạo môi trường, CSDL và kiểm tra sẵn sàng
├── scripts/
│   └── wait_http.py            # Kiểm tra endpoint /login sau khi khởi động
├── src/
│   ├── Program.cs              # Khởi tạo ứng dụng, xác thực cookie, rate limit, security headers
│   ├── Data/
│   │   └── Db.cs               # Kết nối SQL Server, transaction & chống gửi trùng (RunOnce)
│   ├── Features/
│   │   ├── Web.cs              # Điều tuyến, phân quyền, trang chủ, tra cứu (UI06/UI07), báo cáo BM5 (UI09)
│   │   ├── Transactions.cs     # Lập phiếu mua/bán/dịch vụ (UI03–UI05) và xác nhận giao (UI08)
│   │   └── Administration.cs   # Quản lý danh mục (UI10), tài khoản (UI11), nhóm quyền (UI12), quy định (UI13)
│   └── Rendering/
│       ├── Html.cs             # Dựng giao diện HTML an toàn (escape dữ liệu, CSRF token)
│       ├── PrototypeIcons.cs   # Biểu tượng SVG nội tuyến
│       └── Spreadsheet.cs      # Xuất báo cáo tồn kho BM5 ra định dạng Excel (.xlsx)
├── database/
│   ├── schema.sql              # Lược đồ 17 bảng nghiệp vụ, ràng buộc CHECK và chỉ mục
│   ├── posting.sql             # Thủ tục mua/bán/quy định và trigger xóa mềm, bảo vệ mốc tồn
│   ├── sale-price-check.sql    # Thủ tục xác nhận giá bán trước khi lưu
│   ├── service-price-check.sql # Thủ tục xác nhận giá dịch vụ và tỷ lệ trả trước
│   ├── request-dedup.sql       # Bảng kỹ thuật YEU_CAU_LAP_PHIEU chống lập trùng phiếu
│   ├── web.sql                 # Thủ tục báo cáo tồn kho BM5 và lưu nhóm quyền
│   ├── seed.sql                # Dữ liệu khởi tạo (tham số, 11 quyền, 4 nhóm, 4 tài khoản demo)
│   └── modules/
│       └── services-security.sql # Thủ tục dịch vụ, bàn giao, đăng nhập và quản trị phân quyền
├── wwwroot/                    # CSS, JavaScript (app.js, app.css) và tài nguyên tĩnh
├── source_ui/                  # Mẫu giao diện HTML tĩnh dùng để đối chiếu thiết kế
└── docs/data/                  # Tài liệu đối chiếu yêu cầu, ERD logic và từ điển dữ liệu
```

> **Lưu ý:** Lần chạy đầu tiên cần kết nối mạng để tải Docker image và gói NuGet. Script sẽ tự tạo tệp `.env` chứa mật khẩu SQL cục bộ — không chia sẻ tệp `.env` này. Đây là bản triển khai demo phục vụ học phần SE104.
