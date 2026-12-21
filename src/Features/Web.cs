using Microsoft.AspNetCore.Authentication;
using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.Data.SqlClient;
using static Html;

static partial class Web
{
    static readonly Dictionary<string, (string Title, int Permission)> Screens = new()
    {
        ["buy"] = ("Lập phiếu mua hàng",2), ["sell"] = ("Lập phiếu bán hàng",3),
        ["service"] = ("Lập phiếu dịch vụ",4), ["products"] = ("Tra cứu sản phẩm",5),
        ["services"] = ("Tra cứu phiếu dịch vụ",5), ["delivery"] = ("Chi tiết phiếu dịch vụ",5),
        ["stock"] = ("Báo cáo tồn kho tháng",7), ["catalog"] = ("Quản lý danh mục",8),
        ["accounts"] = ("Quản lý tài khoản",1), ["roles"] = ("Nhóm người dùng và quyền",1),
        ["rules"] = ("Thay đổi quy định",11), ["quick-customer"] = ("Thêm nhanh khách hàng",9),
        ["quick-supplier"] = ("Thêm nhanh nhà cung cấp",10)
    };

    static int Actor(HttpContext c) => int.Parse(c.User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    static DateTime Today => DateTime.UtcNow.AddHours(7).Date;
    static string Url(string screen) => "/ui/" + screen;
    static string Link(string screen, string label, string? cssClass = null) =>
        string.IsNullOrEmpty(cssClass)
            ? $"<a href='{Url(screen)}'>{E(label)}</a>"
            : $"<a class='{E(cssClass)}' href='{Url(screen)}'>{E(label)}</a>";

    static (List<KeyValuePair<string, (string Title, int Permission)>> Available, string Nav) BuildNav(HashSet<int> rights, string screen)
    {
        var available = Screens.Where(x => rights.Contains(x.Value.Permission) && x.Key != "delivery" && !x.Key.StartsWith("quick-")).ToList();
        var nav = $"<a class='muc {(screen == "home" ? "dang-mo" : "")}' href='/'>{PrototypeIcons.Get("home")} Trang chính</a><div class='nhan-nhom'>CHỨC NĂNG</div>" +
            string.Concat(available.Where(x => x.Key is not ("accounts" or "roles")).Select(x =>
                $"<a class='muc {(x.Key == screen ? "dang-mo" : "")}' href='{Url(x.Key)}'>{PrototypeIcons.Get(x.Key)} {E(x.Value.Title)}</a>")) +
            (available.Any(x => x.Key is "accounts" or "roles") ? "<div class='nhan-nhom'>QUẢN TRỊ</div>" : "") +
            string.Concat(available.Where(x => x.Key is "accounts" or "roles").Select(x =>
                $"<a class='muc {(x.Key == screen ? "dang-mo" : "")}' href='{Url(x.Key)}'>{PrototypeIcons.Get(x.Key)} {E(x.Value.Title)}</a>"));
        return (available, nav);
    }

    static async Task<HashSet<int>?> Permissions(Db db, int actor)
    {
        var rows = await db.Read("""
            SELECT pq.ma_quyen FROM dbo.NGUOI_DUNG u LEFT JOIN dbo.PHAN_QUYEN pq ON pq.ma_nhom=u.ma_nhom
            WHERE u.ma_nguoi_dung=@id AND u.trang_thai=1
            """, ("@id", actor));
        return rows.Count == 0 ? null : rows.Where(r => r["ma_quyen"] is int).Select(r => (int)r["ma_quyen"]!).ToHashSet();
    }

    public static async Task<IResult> Show(HttpContext c, Db db, IAntiforgery a, string screen)
    {
        var rights = await Permissions(db, Actor(c));
        if (rights is null) { await c.SignOutAsync(); return Results.Redirect("/login"); }
        var (available, nav) = BuildNav(rights, screen);
        if (screen == "home")
        {
            var statsHtml = await DashboardStats(db, rights);
            return Raw(Page(c, a, "Trang chính", $"<section class='chao'><span class='anh-dai-dien'>AK</span><div><h2>Xin chào, {E(c.User.Identity?.Name)}</h2><div class='phu'>Hôm nay {Today:dd/MM/yyyy}</div></div><div class='trang-tri'><img src='/assets/img/sp/chain.png' alt=''><img src='/assets/img/sp/ring_kc.png' alt=''></div></section>" +
                statsHtml +
                "<div class='tieu-de-the'><h3>Truy cập nhanh</h3><span class='gian'></span><span class='phu'>Các chức năng theo quyền của bạn.</span></div><div class='luoi-o'>" +
                string.Concat(available.Select(x => $"<a class='o-chuc-nang' href='{Url(x.Key)}'><span class='bieu'>{PrototypeIcons.Get(x.Key)}</span><span class='ten'>{E(x.Value.Title)}</span><span class='mo-ta'>Mở chức năng {E(x.Value.Title.ToLowerInvariant())}.</span><span class='mo'>Mở chức năng →</span></a>")) + "</div>", nav));
        }
        if (!Screens.TryGetValue(screen, out var info)) return Results.NotFound();
        if (!rights.Contains(info.Permission)) return Raw(Page(c, a, "Thiếu quyền", "<p>Tài khoản chưa được cấp quyền này.</p>", nav), 403);
        try
        {
            if (screen == "stock" && c.Request.Query["export"] == "xlsx")
            {
                var (month, rows) = await StockRows(c, db);
                return Results.File(Spreadsheet.Create(rows),
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                    $"Bao_cao_ton_kho_{month:yyyy_MM}.xlsx");
            }
            var body = screen switch
            {
                "buy" or "sell" or "service" => await TransactionPage(c, db, a, screen, rights),
                "products" => await Products(c, db),
                "services" => await Services(c, db),
                "delivery" => await Delivery(c, db, a, rights),
                "stock" => await Stock(c, db),
                "catalog" or "quick-customer" or "quick-supplier" => await Catalog(c, db, a, screen),
                "accounts" => await Accounts(c, db, a),
                "roles" => await Roles(c, db, a),
                "rules" => await Rules(c, db, a),
                _ => ""
            };
            return Raw(Page(c, a, info.Title, body, nav));
        }
        catch (InvalidDataException e) { return Raw(Page(c, a, "Dữ liệu không hợp lệ", E(e.Message), nav), 400); }
    }

    public static async Task<IResult> Submit(HttpContext c, Db db, IAntiforgery a, string screen)
    {
        if (!await a.IsRequestValidAsync(c)) return Results.BadRequest("Phiên biểu mẫu đã hết hạn.");
        if (!Screens.TryGetValue(screen, out var info)) return Results.NotFound();
        var rights = await Permissions(db, Actor(c));
        var permission = screen == "delivery" ? 6 : info.Permission;
        if (rights is null || !rights.Contains(permission)) return Results.StatusCode(403);
        var (_, nav) = BuildNav(rights, screen);
        var f = await c.Request.ReadFormAsync();
        var backUrl = Url(screen);
        if (screen == "delivery" && int.TryParse(f["id"], out var receiptId) && receiptId > 0)
            backUrl += "?id=" + receiptId;
        else if (screen == "catalog" && Categories.ContainsKey(f["kind"].ToString()))
            backUrl += "?kind=" + Uri.EscapeDataString(f["kind"].ToString());
        var backLink = $"<a class='nut' href='{E(backUrl)}'>Quay lại</a>";
        async Task<IResult> ErrorResult(string message)
        {
            if (screen is "buy" or "sell" or "service")
                return Raw(Page(c, a, info.Title, await TransactionPage(c, db, a, screen, rights, f, message), nav), 400);
            if (screen is "catalog" or "quick-customer" or "quick-supplier")
                return Raw(Page(c, a, info.Title, await Catalog(c, db, a, screen, f, message), nav), 400);
            if (screen == "accounts")
                return Raw(Page(c, a, info.Title, await Accounts(c, db, a, f, message), nav), 400);
            if (screen == "roles")
                return Raw(Page(c, a, info.Title, await Roles(c, db, a, f, message), nav), 400);
            if (screen == "rules")
                return Raw(Page(c, a, info.Title, await Rules(c, db, a, message), nav), 400);
            if (screen == "delivery" && int.TryParse(f["id"], out var deliveryId) && deliveryId > 0)
            {
                try { return Raw(Page(c, a, info.Title, await Delivery(c, db, a, rights, deliveryId, message), nav), 400); }
                catch (InvalidDataException) { }
            }
            return Raw(Page(c, a, "Không thể lưu", $"<p class='bao loi' role='alert'>{E(message)}</p>{backLink}", nav), 400);
        }
        try
        {
            var target = screen switch
            {
                "buy" or "sell" or "service" => await PostVoucher(db, Actor(c), screen, f),
                "delivery" => await Deliver(db, Actor(c), f),
                "catalog" or "quick-customer" or "quick-supplier" => await SaveCatalog(db, Actor(c), screen, f),
                "accounts" => await SaveAccount(db, Actor(c), f),
                "roles" => await SaveRole(db, Actor(c), f),
                "rules" => await SaveRule(db, Actor(c), f),
                _ => throw new InvalidDataException("Thao tác không được hỗ trợ.")
            };
            return Results.Redirect(target + (target.Contains('?') ? "&" : "?") + "message=" + Uri.EscapeDataString("Đã lưu thành công."));
        }
        catch (SqlException e) when (e.Number >= 50000 || e.Number is 2601 or 2627 or 547 or 8115 or 1205)
        {
            var message = e.Number switch
            {
                2601 or 2627 => "Dữ liệu bị trùng.",
                547 => "Dữ liệu vi phạm ràng buộc hoặc đang được tham chiếu.",
                8115 => "Số vượt giới hạn lưu trữ.",
                1205 => "Giao dịch bị hủy do xung đột. Hãy kiểm tra rồi thử lại.",
                _ => e.Message
            };
            return await ErrorResult(message);
        }
        catch (InvalidDataException e) { return await ErrorResult(e.Message); }
    }

    static async Task<string> DashboardStats(Db db, HashSet<int> rights)
    {
        var cards = new List<string>();
        static string StatCard(string title, object value, string note, string href, string linkText) =>
            $"<section class='the the-thong-ke'><h3>{E(title)}</h3><div class='so-lon'>{E(DecimalDisplay(value))}</div>" +
            $"<p class='phu'>{E(note)}</p><a class='lien-ket' href='{E(href)}'>{E(linkText)} →</a></section>";

        if (rights.Contains(5))
        {
            var stat = (await db.Read("""
                SELECT
                    (SELECT COUNT(*) FROM dbo.SAN_PHAM WHERE trang_thai=1) AS SpHoatDong,
                    (SELECT COUNT(*) FROM dbo.SAN_PHAM WHERE trang_thai=1 AND so_luong_ton=0) AS SpHetTon,
                    (SELECT COUNT(*) FROM dbo.PHIEU_DICH_VU WHERE tinh_trang=N'Chưa hoàn thành') AS DvChuaXong,
                    (SELECT COUNT(*) FROM dbo.CT_PHIEU_DICH_VU WHERE tinh_trang=N'Chưa giao') AS DongChuaGiao
                """)).First();
            var hetTon = Convert.ToInt32(stat["SpHetTon"]);
            var dongChuaGiao = Convert.ToInt32(stat["DongChuaGiao"]);
            cards.Add(StatCard("Sản phẩm đang bán", stat["SpHoatDong"]!,
                hetTon > 0 ? $"Có {hetTon} sản phẩm đang hết tồn kho." : "Tất cả sản phẩm đang bán đều còn tồn.",
                "/ui/products", "Tra cứu sản phẩm"));
            cards.Add(StatCard("Phiếu dịch vụ chưa xong", stat["DvChuaXong"]!,
                dongChuaGiao > 0 ? $"Còn {dongChuaGiao} dòng dịch vụ chưa giao khách." : "Không có dòng dịch vụ chờ giao.",
                "/ui/services?status=Ch%C6%B0a+ho%C3%A0n+th%C3%A0nh", "Xem phiếu dịch vụ"));
        }
        if (rights.Contains(2) || rights.Contains(3) || rights.Contains(4))
        {
            var today = (await db.Read("""
                SELECT
                    (SELECT COUNT(*) FROM dbo.PHIEU_BAN_HANG WHERE ngay_lap=@today) AS Ban,
                    (SELECT COUNT(*) FROM dbo.PHIEU_MUA_HANG WHERE ngay_lap=@today) AS Mua,
                    (SELECT COUNT(*) FROM dbo.PHIEU_DICH_VU WHERE ngay_lap=@today) AS DichVu
                """, ("@today", Today))).First();
            var ban = rights.Contains(3) ? Convert.ToInt32(today["Ban"]) : 0;
            var mua = rights.Contains(2) ? Convert.ToInt32(today["Mua"]) : 0;
            var dv = rights.Contains(4) ? Convert.ToInt32(today["DichVu"]) : 0;
            var parts = new List<string>();
            if (rights.Contains(3)) parts.Add($"{ban} bán");
            if (rights.Contains(2)) parts.Add($"{mua} mua");
            if (rights.Contains(4)) parts.Add($"{dv} dịch vụ");
            var href = rights.Contains(3) ? "/ui/sell" : rights.Contains(2) ? "/ui/buy" : "/ui/service";
            cards.Add(StatCard("Phiếu lập hôm nay", ban + mua + dv,
                string.Join(" · ", parts), href, "Lập phiếu mới"));
        }
        if (rights.Contains(1))
        {
            var adminStat = (await db.Read("""
                SELECT
                    (SELECT COUNT(*) FROM dbo.NGUOI_DUNG WHERE trang_thai=1) AS TkHoatDong,
                    (SELECT COUNT(*) FROM dbo.NGUOI_DUNG) AS TongTk,
                    (SELECT COUNT(*) FROM dbo.NHOM_NGUOI_DUNG) AS TongNhom
                """)).First();
            var tongTk = Convert.ToInt32(adminStat["TongTk"]);
            cards.Add(StatCard("Tài khoản hoạt động", adminStat["TkHoatDong"]!,
                $"Trên tổng số {tongTk} tài khoản nội bộ.", "/ui/accounts", "Quản lý tài khoản"));
            cards.Add(StatCard("Nhóm quyền", adminStat["TongNhom"]!,
                "Phân quyền theo vai trò cửa hàng.", "/ui/roles", "Quản lý nhóm quyền"));
        }
        return cards.Count == 0 ? ""
            : "<div class='tieu-de-the'><h3>Tổng quan nhanh</h3><span class='gian'></span><span class='phu'>Số liệu trực tiếp từ cơ sở dữ liệu.</span></div>" +
              $"<div class='ba-cot'>{string.Concat(cards)}</div>";
    }

    static string Text(IFormCollection f, string name, int max, bool required = true)
    {
        var value = f[name].ToString().Trim();
        if ((required && value.Length == 0) || value.Length > max)
            throw new InvalidDataException($"Kiểm tra trường {name}.");
        return value;
    }
    static int Int(string? value, int min = 1, int max = int.MaxValue) =>
        int.TryParse(value, out var n) && n >= min && n <= max ? n : throw new InvalidDataException("Mã hoặc số nguyên không hợp lệ.");
    static decimal Num(string? value, int scale = 0, decimal min = 0, decimal max = 999999999999999999m) =>
        decimal.TryParse(value, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var n) &&
        n >= min && n <= max && decimal.Round(n, scale) == n ? n : throw new InvalidDataException("Số tiền hoặc số lượng không hợp lệ.");
    static DateTime Date(string? value) => DateTime.TryParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture,
        DateTimeStyles.None, out var date) ? date : throw new InvalidDataException("Ngày không hợp lệ.");

    static async Task<(DateTime Month, List<Row> Rows)> StockRows(HttpContext c, Db db)
    {
        var period = c.Request.Query["period"].ToString();
        var month = period.Length == 0 ? new DateTime(Today.Year, Today.Month, 1) : Date(period + "-01");
        if (month.Year < 1900 || month.Year > 9998) throw new InvalidDataException("Kỳ báo cáo ngoài phạm vi.");
        var rows = await db.Read("EXEC dbo.sp_BaoCaoTon @actor,@month", ("@actor", Actor(c)), ("@month", month));
        return (month, rows);
    }

    static async Task<string> Stock(HttpContext c, Db db)
    {
        var (month, rows) = await StockRows(c, db);
        return $"<section class='the'><h3>Kỳ báo cáo</h3><form class='no-print'>{Input("period", "Tháng báo cáo", month.ToString("yyyy-MM"), "month")}{Button("Lập báo cáo")}</form>" +
            $"<h2>BM5 · {month:MM/yyyy}</h2><p class='phu'>Tồn cuối = Tồn đầu + Mua vào − Bán ra</p></section>" + Grid(rows) + Print +
            $" <a class='nut no-print' href='/ui/stock?period={month:yyyy-MM}&amp;export=xlsx'>Xuất Excel</a>";
    }

    static string LookupTabs(bool products) => "<nav class='the-tab' aria-label='Chức năng tra cứu'>" +
        $"<a class='{(products ? "dang-mo" : "")}' href='/ui/products'>Tra cứu sản phẩm</a>" +
        $"<a class='{(!products ? "dang-mo" : "")}' href='/ui/services'>Tra cứu phiếu dịch vụ</a></nav>";

    static async Task<string> Products(HttpContext c, Db db)
    {
        var q = c.Request.Query["q"].ToString();
        var code = c.Request.Query["code"].ToString();
        var name = c.Request.Query["name"].ToString();
        var inStock = c.Request.Query["stock"] == "1";
        var type = c.Request.Query["type"].ToString();
        var status = c.Request.Query["status"].ToString();
        if (status is not ("inactive" or "all")) status = "active";
        var from = c.Request.Query["min"].ToString();
        var to = c.Request.Query["max"].ToString();
        var lower = from.Length == 0 ? (decimal?)null : Num(from);
        var upper = to.Length == 0 ? (decimal?)null : Num(to);
        if (lower > upper) throw new InvalidDataException("Giá tối thiểu phải nhỏ hơn hoặc bằng giá tối đa.");
        var types = await Choices(db, Categories["type"], false);
        var rows = await db.Read("""
            SELECT TOP(500) p.ma_sp AS [Mã],p.ten_sp AS [Sản phẩm],l.ten_loai AS [Loại],d.ten_dvt AS [ĐVT],
            price.value AS [Giá bán],p.so_luong_ton AS [Tồn],p.trang_thai AS [Hoạt động]
            FROM dbo.SAN_PHAM p JOIN dbo.LOAI_SAN_PHAM l ON l.ma_loai=p.ma_loai JOIN dbo.DON_VI_TINH d ON d.ma_dvt=l.ma_dvt
            CROSS APPLY (SELECT CONVERT(decimal(18,0),ROUND(CONVERT(decimal(28,5),p.don_gia_mua)*(1+l.ty_le_loi_nhuan/100.0),0)) AS value) price
            WHERE (@type IS NULL OR p.ma_loai=@type) AND (@lower IS NULL OR price.value>=@lower)
            AND (@upper IS NULL OR price.value<=@upper)
            AND (CHARINDEX(@q,p.ten_sp)>0 OR @q=N'' OR CONVERT(varchar(20),p.ma_sp)=@q)
            AND (@code IS NULL OR p.ma_sp=@code) AND (@name=N'' OR CHARINDEX(@name,p.ten_sp)>0)
            AND (@status IS NULL OR p.trang_thai=@status)
            AND (@stock=0 OR p.so_luong_ton>0) ORDER BY p.ma_sp
            """, ("@q", q), ("@stock", inStock), ("@type",type.Length == 0 ? null : Int(type)),
            ("@lower",lower),("@upper",upper),("@code",code.Length == 0 ? null : Int(code)),("@name",name),
            ("@status", status == "all" ? null : status == "active"));
        var statusFilter = $"""
            <label>Trạng thái<select name='status'>
              <option value='active'{(status == "active" ? " selected" : "")}>Đang hoạt động</option>
              <option value='inactive'{(status == "inactive" ? " selected" : "")}>Ngừng sử dụng</option>
              <option value='all'{(status == "all" ? " selected" : "")}>Tất cả</option>
            </select></label>
            """;
        return LookupTabs(true) + $"<form class='the'><h3>Tiêu chí tra cứu</h3>{Input("q", "Tìm chung", q, required: false)}{Input("code", "Mã sản phẩm", code, "number", false)}{Input("name", "Tên sản phẩm", name, required: false, max:100)}{Select("type","Loại sản phẩm",types,type,false)}{Input("min","Giá từ",from,"number",false)}{Input("max","Giá đến",to,"number",false)}{statusFilter}<label>Còn tồn<input type='checkbox' name='stock' value='1' {(inStock ? "checked" : "")}></label>{Button("Tìm")} <a class='nut' href='/ui/products'>Xóa bộ lọc</a></form>" +
            $"<div class='tieu-de-the'><h3>Kết quả</h3><span class='gian'></span><span class='phu'>{rows.Count} sản phẩm (tối đa 500)</span></div>" + Grid(rows);
    }

    static async Task<string> Services(HttpContext c, Db db)
    {
        var q = c.Request.Query["q"].ToString();
        var number = c.Request.Query["number"].ToString();
        var customer = c.Request.Query["customer"].ToString();
        var phone = c.Request.Query["phone"].ToString();
        var status = c.Request.Query["status"].ToString();
        var from = c.Request.Query["from"].ToString();
        var to = c.Request.Query["to"].ToString();
        var lower = from.Length == 0 ? (DateTime?)null : Date(from);
        var upper = to.Length == 0 ? (DateTime?)null : Date(to);
        if (lower > upper) throw new InvalidDataException("Khoảng ngày lập không hợp lệ.");
        var statusOptions = new[] { "Chưa hoàn thành", "Hoàn thành" }
            .Select(x => new Row { ["Id"] = x, ["Ten"] = x });
        var rows = await db.Read("""
            SELECT TOP(500) p.so_phieu AS [Phiếu],p.ngay_lap AS [Ngày lập],k.ho_ten AS [Khách hàng],
            p.tong_tien AS [Tổng tiền],p.tong_tra_truoc AS [Đã trả],p.tong_con_lai AS [Còn lại],
            (SELECT COUNT(*) FROM dbo.CT_PHIEU_DICH_VU ct WHERE ct.so_phieu=p.so_phieu AND ct.tinh_trang=N'Chưa giao') AS [Dòng chưa giao],
            p.tinh_trang AS [Tình trạng]
            FROM dbo.PHIEU_DICH_VU p JOIN dbo.KHACH_HANG k ON k.ma_kh=p.ma_kh
            WHERE (@q=N'' OR CHARINDEX(@q,k.ho_ten)>0 OR CHARINDEX(@q,k.so_dien_thoai)>0 OR CONVERT(varchar(20),p.so_phieu)=@q)
            AND (@number IS NULL OR p.so_phieu=@number) AND (@customer=N'' OR CHARINDEX(@customer,k.ho_ten)>0)
            AND (@phone=N'' OR CHARINDEX(@phone,k.so_dien_thoai)>0)
            AND (@status=N'' OR p.tinh_trang=@status) AND (@lower IS NULL OR p.ngay_lap>=@lower)
            AND (@upper IS NULL OR p.ngay_lap<=@upper)
            ORDER BY p.ngay_lap DESC,p.so_phieu DESC
            """, ("@q", q), ("@status",status), ("@lower",lower), ("@upper",upper),
            ("@number",number.Length == 0 ? null : Int(number)), ("@customer",customer), ("@phone",phone));
        return LookupTabs(false) + $"<form class='the'><h3>Tiêu chí tra cứu</h3>{Input("q", "Tìm chung",q,required:false)}{Input("number", "Số phiếu",number,"number",false)}{Input("customer", "Tên khách hàng",customer,required:false,max:100)}{Input("phone", "Số điện thoại",phone,"tel",false,max:15)}{Select("status","Tình trạng",statusOptions,status,false)}{Input("from","Lập từ ngày",from,"date",false)}{Input("to","Đến ngày",to,"date",false)}{Button("Tìm")} <a class='nut' href='/ui/services'>Xóa bộ lọc</a></form>" +
            $"<div class='tieu-de-the'><h3>Kết quả</h3><span class='gian'></span><span class='phu'>{rows.Count} phiếu (tối đa 500)</span></div>" +
            Grid(rows, r => $"<a href='/ui/delivery?id={E(r["Phiếu"])}'>Xem chi tiết</a>");
    }
}
