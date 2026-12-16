using Microsoft.AspNetCore.Antiforgery;
using System.Security.Cryptography;
using System.Text.Json;
using static Html;

static partial class Web
{
    static string FormField(IFormCollection? form, string name, int index, string fallback) =>
        form is not null && index < form[name].Count ? form[name][index] ?? fallback : fallback;

    static async Task<string> TransactionPage(HttpContext c, Db db, IAntiforgery a, string screen, HashSet<int> rights,
        IFormCollection? submitted = null, string? error = null)
    {
        if (submitted is null && c.Request.Query.TryGetValue("receipt", out var receipt))
            return screen == "service" ? await Delivery(c, db, a, rights, Int(receipt)) : await Receipt(db, screen, Int(receipt));
        var service = screen == "service";
        var buy = screen == "buy";
        var partners = await db.Read(buy
            ? "SELECT ma_ncc AS Id,CONCAT(ten_ncc,N' · ',so_dien_thoai) AS Ten,so_dien_thoai AS DienThoai,dia_chi AS DiaChi FROM dbo.NHA_CUNG_CAP WHERE trang_thai=1 ORDER BY ten_ncc"
            : "SELECT ma_kh AS Id,CONCAT(ho_ten,N' · ',so_dien_thoai) AS Ten,so_dien_thoai AS DienThoai,dia_chi AS DiaChi FROM dbo.KHACH_HANG WHERE trang_thai=1 ORDER BY ho_ten");
        var items = await db.Read(service
            ? "SELECT ma_loai_dv AS Id,don_gia_dv AS GiaDV,ten_loai_dv AS Ten FROM dbo.LOAI_DICH_VU WHERE trang_thai=1 ORDER BY ten_loai_dv"
            : """
               SELECT s.ma_sp AS Id, CONVERT(decimal(18,0),ROUND(CONVERT(decimal(28,5),s.don_gia_mua)*(1+l.ty_le_loi_nhuan/100.0),0)) AS GiaBan,
               s.ten_sp AS Ten, s.so_luong_ton AS Ton, d.ten_dvt AS DonVi
               FROM dbo.SAN_PHAM s JOIN dbo.LOAI_SAN_PHAM l ON l.ma_loai=s.ma_loai JOIN dbo.DON_VI_TINH d ON d.ma_dvt=l.ma_dvt
               WHERE s.trang_thai=1 AND l.trang_thai=1 AND d.trang_thai=1 AND s.ngay_ap_dung_ton_dau<=@today ORDER BY s.ten_sp
               """, ("@today", Today));
        var threshold = service ? await db.Run("SELECT gia_tri_so FROM dbo.THAM_SO WHERE ma_tham_so='TyLeTraTruocToiThieu'") : null;
        var itemChanged = false;
        string RenderLine(string selectedItem, string qty, string cost, string extra, string deposit, string due)
        {
            var matched = false;
            var options = string.Concat(items.Select(item =>
            {
                var price = service ? item["GiaDV"] : item["GiaBan"];
                var value = !buy ? $"{item["Id"]}|{price}" : Convert.ToString(item["Id"]) ?? "";
                var isSelected = selectedItem.Length > 0 && value == selectedItem;
                if (isSelected) matched = true;
                var label = service ? $"{item["Ten"]} · {DecimalDisplay(price)} đ"
                    : $"{item["Ten"]} · tồn {DecimalDisplay(item["Ton"])} {item["DonVi"]} · giá bán {DecimalDisplay(price)} đ";
                return $"<option value='{E(value)}' data-price='{E(price)}'{(isSelected ? " selected" : "")}>{E(label)}</option>";
            }));
            if (selectedItem.Length > 0 && !matched) itemChanged = true;
            var itemSelect = "<label>" + (service ? "Loại dịch vụ" : "Sản phẩm") +
                "<select name='item' required><option value=''>Chọn…</option>" + options + "</select></label>";
            return "<fieldset class='the voucher-line'><legend>Chi tiết</legend><div class='hang'>" + itemSelect +
                Input("qty", "Số lượng", qty, "number", step: service ? "1" : "0.001") +
                (buy ? Input("cost", "Đơn giá mua (đ)", cost, "number") : "") +
                (service ? Input("extra", "Chi phí riêng (đ)", extra, "number") + Input("deposit", "Trả trước (đ)", deposit, "number") +
                Input("due", "Ngày hẹn giao", due, "date") : "") +
                "</div><p class='preview' data-line-preview aria-live='polite'></p>" +
                "<button type='button' class='nut canh-bao' data-remove>Xóa dòng</button></fieldset>";
        }

        var todayText = Today.ToString("yyyy-MM-dd");
        var templateLine = RenderLine("", "1", "", "0", "", todayText);
        string linesHtml;
        if (submitted is null)
        {
            linesHtml = templateLine;
        }
        else
        {
            var count = Math.Clamp(Math.Max(submitted["item"].Count, submitted["qty"].Count), 1, 50);
            linesHtml = string.Concat(Enumerable.Range(0, count).Select(i => RenderLine(
                FormField(submitted, "item", i, ""),
                FormField(submitted, "qty", i, "1"),
                FormField(submitted, "cost", i, ""),
                FormField(submitted, "extra", i, "0"),
                FormField(submitted, "deposit", i, ""),
                FormField(submitted, "due", i, todayText))));
        }

        var selectedPartner = submitted is not null
            ? submitted["partner"].ToString()
            : (c.Request.Query.ContainsKey("partner") ? Int(c.Request.Query["partner"]).ToString() : "");
        var partnerSelect = "<label>" + (buy ? "Nhà cung cấp" : "Khách hàng") +
            "<select name='partner' required><option value=''>Chọn…</option>" +
            string.Concat(partners.Select(p => $"<option value='{E(p["Id"])}' data-phone='{E(p["DienThoai"])}' data-address='{E(p["DiaChi"])}' " +
                (Convert.ToString(p["Id"]) == selectedPartner ? "selected" : "") + $">{E(p["Ten"])}</option>")) +
            "</select></label><label>Điện thoại<input type='text' data-partner-phone readonly></label>" +
            (buy ? "<label>Địa chỉ<input type='text' data-partner-address readonly></label>" : "");
        var errorHtml = string.IsNullOrEmpty(error) ? "" : $"<p class='bao loi' role='alert'>{E(error)}</p>";
        var staleHtml = itemChanged ? "<p class='bao nhac' role='status'>Một lựa chọn không còn hợp lệ hoặc giá đã thay đổi. Vui lòng chọn lại và kiểm tra trước khi lưu.</p>" : "";
        var preserveAttr = submitted is not null ? " data-preserve-server='1'" : "";
        return errorHtml + staleHtml +
            "<p class='bao loi' data-draft-error role='alert' hidden></p>" +
            (rights.Contains(buy ? 10 : 9)
                ? buy ? $"<a data-save-draft href='{Url("quick-supplier")}'>Thêm nhanh nhà cung cấp</a>"
                      : $"<a data-save-draft href='{Url("quick-customer")}?return={E(screen)}'>Thêm nhanh khách hàng</a>" : "") +
            $"<p>Ngày lập {Today:dd/MM/yyyy}. {(service ? $"Trả trước tối thiểu {E(threshold)}% thành tiền từng dòng." : "")}</p>" +
            Form(c, a, Url(screen), Hidden("request_id",Guid.NewGuid()) + "<section class='the'><h3>Thông tin phiếu</h3><div class='hang'>" + partnerSelect + "</div></section>" +
            (service ? Hidden("rate", threshold) : "") +
            $"<div data-voucher='{E(screen)}' data-rate='{E(threshold)}'{preserveAttr}><div id='lines'>{linesHtml}</div>" +
            $"<template id='line-template'>{templateLine}</template><p class='preview' data-total-preview aria-live='polite'></p></div>" +
            "<div class='thanh-nut'><button type='button' class='nut' data-add>Thêm dòng</button> " + Button("Lưu phiếu") + "</div>");
    }

    static async Task<string> PostVoucher(Db db, int actor, string screen, IFormCollection f)
    {
        if (f["request_id"].Count != 1 || !Guid.TryParse(f["request_id"], out var requestId) || requestId == Guid.Empty)
            throw new InvalidDataException("Thiếu mã yêu cầu. Vui lòng tải lại phiếu.");
        var fields = screen switch
        {
            "buy" => new[] { "partner", "item", "qty", "cost" },
            "sell" => new[] { "partner", "item", "qty" },
            "service" => new[] { "partner", "item", "qty", "extra", "deposit", "due", "rate" },
            _ => throw new InvalidDataException("Loại phiếu không hợp lệ.")
        };
        var payload = fields.Select(name => f[name].ToArray()).ToArray();
        var fingerprint = SHA256.HashData(JsonSerializer.SerializeToUtf8Bytes(payload));
        var partner = Int(f["partner"]);
        var items = f["item"];
        if (items.Count is < 1 or > 50 || f["qty"].Count != items.Count)
            throw new InvalidDataException("Phiếu phải có từ 1 đến 50 dòng hợp lệ.");
        if (screen == "service")
        {
            if (f["extra"].Count != items.Count || f["deposit"].Count != items.Count || f["due"].Count != items.Count)
                throw new InvalidDataException("Thiếu trường ở dòng dịch vụ.");
            var table = Table.Create("dbo.DongDichVuType", ("stt",typeof(int)), ("ma_loai_dv",typeof(int)),
                ("so_luong",typeof(int)), ("chi_phi_rieng",typeof(decimal)), ("tra_truoc",typeof(decimal)), ("ngay_giao",typeof(DateTime)));
            var servicePrices = Table.Create("dbo.DongDichVuGiaXemTruoc", ("stt",typeof(int)), ("gia_xem_truoc",typeof(decimal)));
            for (var i = 0; i < items.Count; i++)
            {
                var selected = (items[i] ?? "").Split('|');
                if (selected.Length != 2) throw new InvalidDataException("Thông tin giá không hợp lệ. Vui lòng tải lại phiếu.");
                table.Data.Rows.Add(i+1,Int(selected[0]),Int(f["qty"][i]),Num(f["extra"][i]),Num(f["deposit"][i]),Date(f["due"][i]));
                servicePrices.Data.Rows.Add(i+1,Num(selected[1]));
            }
            var id = await db.RunOnce(requestId,actor,screen,fingerprint,"""
                DECLARE @id int;
                EXEC dbo.sp_LapPhieuDichVuXacNhanGia @actor,@kh,@today,@rows,@prices,@rate,@id OUTPUT;
                SELECT @id;
                """, ("@actor",actor),("@kh",partner),("@today",Today),("@rows",table),
                ("@prices",servicePrices),("@rate",Num(f["rate"],2,0,100)));
            return Url("service") + "?receipt=" + Convert.ToInt32(id);
        }
        var buy = screen == "buy";
        if (buy && f["cost"].Count != items.Count) throw new InvalidDataException("Thiếu đơn giá mua.");
        var columns = new List<(string, Type)> { ("ma_sp",typeof(int)), ("so_luong",typeof(decimal)) };
        if (buy) columns.Add(("don_gia_mua",typeof(decimal)));
        var productRows = Table.Create(buy ? "dbo.DongMua" : "dbo.DongBan", columns.ToArray());
        var seen = new HashSet<int>();
        var prices = Table.Create("dbo.DongBanGiaXemTruoc", ("ma_sp",typeof(int)), ("gia_xem_truoc",typeof(decimal)));
        for (var i = 0; i < items.Count; i++)
        {
            var selected = (items[i] ?? "").Split('|');
            if ((!buy && selected.Length != 2) || (buy && selected.Length != 1))
                throw new InvalidDataException("Thông tin giá không hợp lệ. Vui lòng tải lại phiếu.");
            var item = Int(selected[0]);
            if (!buy) prices.Data.Rows.Add(item,Num(selected[1]));
            if (!seen.Add(item)) throw new InvalidDataException("Mỗi sản phẩm chỉ xuất hiện một lần trong phiếu.");
            var quantity = Num(f["qty"][i],3,0.001m,9999999.999m);
            if (buy) productRows.Data.Rows.Add(item,quantity,Num(f["cost"][i],min:1));
            else productRows.Data.Rows.Add(item,quantity);
        }
        var number = buy
            ? await db.RunOnce(requestId,actor,screen,fingerprint,"EXEC dbo.usp_LuuPhieuMua @actor,@partner,@today,@rows",
                ("@actor",actor),("@partner",partner),("@today",Today),("@rows",productRows))
            : await db.RunOnce(requestId,actor,screen,fingerprint,"EXEC dbo.usp_LuuPhieuBanXacNhanGia @actor,@partner,@today,@rows,@prices",
                ("@actor",actor),("@partner",partner),("@today",Today),("@rows",productRows),("@prices",prices));
        return Url(screen) + "?receipt=" + Convert.ToInt32(number);
    }

    static async Task<string> Receipt(Db db, string screen, int id)
    {
        if (screen == "service") throw new InvalidDataException("Mở chi tiết phiếu từ màn hình tra cứu.");
        var buy = screen == "buy";
        var headers = await db.Read(buy
            ? """
               SELECT p.so_phieu AS [Số phiếu],p.ngay_lap AS [Ngày],n.ten_ncc AS [Nhà cung cấp],n.so_dien_thoai AS [Điện thoại],
               p.tong_tien AS [Tổng tiền] FROM dbo.PHIEU_MUA_HANG p JOIN dbo.NHA_CUNG_CAP n ON n.ma_ncc=p.ma_ncc WHERE p.so_phieu=@id
               """
            : """
               SELECT p.so_phieu AS [Số phiếu],p.ngay_lap AS [Ngày],k.ho_ten AS [Khách hàng],k.so_dien_thoai AS [Điện thoại],
               p.tong_tien AS [Tổng tiền] FROM dbo.PHIEU_BAN_HANG p JOIN dbo.KHACH_HANG k ON k.ma_kh=p.ma_kh WHERE p.so_phieu=@id
               """, ("@id",id));
        if (headers.Count == 0) throw new InvalidDataException("Phiếu không tồn tại.");
        var table = buy ? "CT_PHIEU_MUA" : "CT_PHIEU_BAN";
        var price = buy ? "don_gia_mua" : "don_gia_ban";
        var rows = await db.Read($"""
            SELECT s.ten_sp AS [Sản phẩm],l.ten_loai AS [Loại],d.ten_dvt AS [ĐVT],c.so_luong AS [Số lượng],
            c.{price} AS [Đơn giá],c.thanh_tien AS [Thành tiền] FROM dbo.{table} c
            JOIN dbo.SAN_PHAM s ON s.ma_sp=c.ma_sp JOIN dbo.LOAI_SAN_PHAM l ON l.ma_loai=s.ma_loai
            JOIN dbo.DON_VI_TINH d ON d.ma_dvt=l.ma_dvt WHERE c.so_phieu=@id ORDER BY c.ma_sp
            """, ("@id",id));
        return $"<h2>{(buy ? "BM2" : "BM1")} · Phiếu {id}</h2>" + Grid(headers) + Grid(rows) + Print + " " + Link(screen, "Lập phiếu mới", "nut no-print");
    }

    static async Task<string> Delivery(HttpContext c, Db db, IAntiforgery a, HashSet<int> rights, int? receipt = null, string? error = null)
    {
        var id = receipt ?? Int(c.Request.Query["id"]);
        var header = await db.Read("""
            SELECT p.so_phieu AS [Phiếu],p.ngay_lap AS [Ngày lập],k.ho_ten AS [Khách hàng],k.so_dien_thoai AS [Điện thoại],
            p.tong_tien AS [Tổng tiền],p.tong_tra_truoc AS [Đã trả],p.tong_con_lai AS [Còn lại],p.tinh_trang AS [Tình trạng]
            FROM dbo.PHIEU_DICH_VU p JOIN dbo.KHACH_HANG k ON k.ma_kh=p.ma_kh WHERE p.so_phieu=@id
            """, ("@id",id));
        if (header.Count == 0) throw new InvalidDataException("Phiếu không tồn tại.");
        var rows = await db.Read("""
            SELECT c.stt AS [STT],d.ten_loai_dv AS [Dịch vụ],c.so_luong AS [SL],c.don_gia_tinh AS [Đơn giá],
            c.thanh_tien AS [Thành tiền],c.tra_truoc AS [Đã trả],c.con_lai AS [Còn lại],c.ngay_giao AS [Ngày hẹn],
            c.tinh_trang AS [Tình trạng] FROM dbo.CT_PHIEU_DICH_VU c
            JOIN dbo.LOAI_DICH_VU d ON d.ma_loai_dv=c.ma_loai_dv WHERE c.so_phieu=@id ORDER BY c.stt
            """, ("@id",id));
        var errorHtml = string.IsNullOrEmpty(error) ? "" : $"<p class='bao loi' role='alert'>{E(error)}</p>";
        var readOnlyNotice = rights.Contains(6) ? "" : "<p class='bao nhac' role='status'>Bạn chỉ có quyền xem phiếu dịch vụ.</p>";
        return $"<h2>BM3 · Phiếu {id}</h2>" + errorHtml + readOnlyNotice + Grid(header) + Grid(rows, r =>
            rights.Contains(6) && Equals(r["Tình trạng"], "Chưa giao")
            ? $"<details><summary>Xác nhận giao</summary>{Form(c,a,Url("delivery"),Hidden("id",id)+Hidden("stt",r["STT"])+Input("amount","Tiền thực thu (đ)",r["Còn lại"],"number")+Button("Xác nhận đã giao"))}</details>" : "") +
            Print + " " + Link("services","Về danh sách", "nut no-print");
    }

    static async Task<string> Deliver(Db db, int actor, IFormCollection f)
    {
        var id = Int(f["id"]);
        await db.Run("EXEC dbo.sp_XacNhanGiaoDong @actor,@id,@stt,@amount",
            ("@actor",actor),("@id",id),("@stt",Int(f["stt"])),("@amount",Num(f["amount"])));
        return Url("delivery") + "?id=" + id;
    }
}
