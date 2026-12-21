using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Antiforgery;
using static Html;

static partial class Web
{
    sealed record Category(string Title, string Table, string Key, string Name, int NameLength);
    static readonly Dictionary<string, Category> Categories = new()
    {
        ["product"] = new("Sản phẩm","SAN_PHAM","ma_sp","ten_sp",100),
        ["type"] = new("Loại sản phẩm","LOAI_SAN_PHAM","ma_loai","ten_loai",50),
        ["unit"] = new("Đơn vị tính","DON_VI_TINH","ma_dvt","ten_dvt",30),
        ["customer"] = new("Khách hàng","KHACH_HANG","ma_kh","ho_ten",100),
        ["supplier"] = new("Nhà cung cấp","NHA_CUNG_CAP","ma_ncc","ten_ncc",100),
        ["service"] = new("Loại dịch vụ","LOAI_DICH_VU","ma_loai_dv","ten_loai_dv",50)
    };

    static string CategoryKey(string screen, string? value) => screen switch
    {
        "quick-customer" => "customer", "quick-supplier" => "supplier",
        _ => value is not null && Categories.ContainsKey(value) ? value : "product"
    };
    static Task<List<Row>> Choices(Db db, Category d, bool activeOnly = true) =>
        db.Read($"SELECT {d.Key} AS Id,{d.Name} AS Ten FROM dbo.{d.Table} {(activeOnly ? "WHERE trang_thai=1" : "")} ORDER BY {d.Name}");
    static string CatalogLink(string key) => Url("catalog") + "?kind=" + key;

    static async Task<string> Catalog(HttpContext c, Db db, IAntiforgery a, string screen,
        IFormCollection? submitted = null, string? error = null)
    {
        var key = CategoryKey(screen, submitted is not null ? submitted["kind"].ToString() : c.Request.Query["kind"].ToString());
        var d = Categories[key];
        var id = submitted is not null
            ? (screen == "catalog" && int.TryParse(submitted["id"], out var parsedId) && parsedId > 0 ? parsedId : 0)
            : (c.Request.Query.ContainsKey("id") ? Int(c.Request.Query["id"]) : 0);
        var quick = screen != "catalog";
        var row = !quick && id != 0 ? (await db.Read($"SELECT * FROM dbo.{d.Table} WHERE {d.Key}=@id", ("@id",id))).FirstOrDefault() : null;
        if (!quick && id != 0 && row is null) throw new InvalidDataException("Danh mục không tồn tại.");
        object? Value(string field, string? formField = null) =>
            submitted is not null && formField is not null && submitted.ContainsKey(formField)
                ? submitted[formField].ToString()
                : row?.GetValueOrDefault(field);
        var fields = new StringBuilder(Hidden("kind",key) + Hidden("id",id) +
            Input("name",d.Title,Value(d.Name,"name"),max:d.NameLength));
        if (screen == "quick-customer")
        {
            var ret = submitted is not null ? submitted["return"].ToString() : c.Request.Query["return"].ToString();
            fields.Append(Hidden("return", ret == "service" ? "service" : "sell"));
        }
        if (key is "customer" or "supplier")
        {
            fields.Append(Input("phone","Điện thoại",Value("so_dien_thoai","phone"),"tel",max:15));
            fields.Append(Input("address","Địa chỉ",Value("dia_chi","address"),required:key == "supplier"));
        }
        if (key == "product")
        {
            fields.Append(Select("ref","Loại sản phẩm",await Choices(db,Categories["type"],id == 0),Value("ma_loai","ref")));
            if (id == 0) fields.Append(Input("amount","Tồn đầu",Value("so_luong_ton_ban_dau","amount") ?? 0,"number",step:"0.001") +
                Input("price","Giá mua ban đầu",Value("don_gia_mua","price") ?? 0,"number") +
                Input("date","Ngày áp dụng tồn đầu",Value("ngay_ap_dung_ton_dau","date") ?? Today,"date"));
        }
        if (key == "type" && id == 0)
            fields.Append(Select("ref","Đơn vị tính",await Choices(db,Categories["unit"]),Value("ma_dvt","ref")) +
                Input("price","Tỷ lệ lợi nhuận (%)",Value("ty_le_loi_nhuan","price") ?? 0,"number",step:"0.01"));
        if (key == "service" && id == 0) fields.Append(Input("price","Giá dịch vụ",Value("don_gia_dv","price") ?? 0,"number"));
        if (!quick)
        {
            var isActive = submitted is not null ? submitted["active"] == "1" : (id == 0 || Value("trang_thai") is true);
            fields.Append("<label>Đang sử dụng<input type='checkbox' name='active' value='1' " +
                (isActive ? "checked" : "") + "></label>");
        }
        var cancelEdit = !quick && id != 0 ? $" <a class='nut' href='{CatalogLink(key)}'>Hủy sửa</a>" : "";
        var confirmDeactivate = !quick && id > 0 && row?["trang_thai"] is true;
        var confirmAttrs = confirmDeactivate
            ? $"data-confirm-deactivate-title='Xác nhận ngừng sử dụng' data-confirm-deactivate-message='Bạn có chắc muốn ngừng sử dụng {E(row![d.Name])}?' data-confirm-ok='Xác nhận'"
            : "";
        var form = Form(c,a,Url(screen),fields.ToString() + Button(id == 0 ? "Thêm mới" : "Lưu chỉnh sửa") + cancelEdit, confirmAttrs);
        var errorHtml = string.IsNullOrEmpty(error) ? "" : $"<p class='bao loi' role='alert'>{E(error)}</p>";
        if (quick) return errorHtml + "<section class='the'><h3>Thông tin đối tác</h3>" + form + "</section>";
        var query = c.Request.Query["q"].ToString();
        var status = c.Request.Query["status"].ToString();
        if (status is not ("1" or "0")) status = "";
        var list = await db.Read($"""
            SELECT TOP(500) d.{d.Key} AS [Mã],d.{d.Name} AS [Tên],d.trang_thai AS [Đang sử dụng]
            FROM dbo.{d.Table} d
            WHERE (@q=N'' OR CHARINDEX(@q,d.{d.Name})>0 OR CONVERT(varchar(20),d.{d.Key})=@q)
            AND (@status IS NULL OR d.trang_thai=@status) ORDER BY d.{d.Key}
            """, ("@q",query), ("@status", status.Length == 0 ? null : status == "1"));
        var filters = $"""
            <form method='get' action='/ui/catalog' class='the'>
              {Hidden("kind",key)}{Input("q","Tìm theo tên hoặc mã",query,required:false)}
              <label>Trạng thái<select name='status'>
                <option value=''{(status == "" ? " selected" : "")}>Tất cả</option>
                <option value='1'{(status == "1" ? " selected" : "")}>Đang sử dụng</option>
                <option value='0'{(status == "0" ? " selected" : "")}>Ngừng sử dụng</option>
              </select></label>
              {Button("Tìm")}
            </form>
            """;
        var tabs = "<nav class='the-tab' aria-label='Loại danh mục'>" +
            string.Concat(Categories.Select(x => $"<a class='{(x.Key == key ? "dang-mo" : "")}' href='{CatalogLink(x.Key)}'>{E(x.Value.Title)}</a>")) + "</nav>";
        return tabs + errorHtml +
            $"<section class='the'><h3>{(id == 0 ? "Thêm mới" : $"Chỉnh sửa #{id}")} · {E(d.Title)}</h3>" + form + "</section>" +
            $"<div class='tieu-de-the'><h3>Danh sách {E(d.Title.ToLowerInvariant())}</h3><span class='gian'></span><span class='phu'>{list.Count} mục (tối đa 500)</span></div>" +
            filters + Grid(list,r=>$"<a class='lien-ket' href='{CatalogLink(key)}&amp;id={E(r["Mã"])}'>Sửa</a>") +
            (confirmDeactivate ? ConfirmDialog : "");
    }

    static async Task<string> SaveCatalog(Db db, int actor, string screen, IFormCollection f)
    {
        var key = CategoryKey(screen, f["kind"]);
        var d = Categories[key];
        var id = screen == "catalog" ? Int(f["id"],0) : 0;
        var permission = screen == "catalog" ? 8 : key == "customer" ? 9 : 10;
        var active = screen != "catalog" || f["active"] == "1";
        var args = new List<(string,object?)> { ("@actor",actor),("@permission",permission),
            ("@id",id),("@active",active),("@name",Text(f,"name",d.NameLength)) };
        var columns = new Dictionary<string,string> { [d.Name]="@name", ["trang_thai"]="@active" };
        if (key is "customer" or "supplier")
        {
            var phone=Text(f,"phone",15);
            if (!Regex.IsMatch(phone,@"^\+?[0-9]{7,15}$")) throw new InvalidDataException("Điện thoại cần từ 7 đến 15 chữ số.");
            var address=Text(f,"address",200,key == "supplier");
            args.Add(("@phone",phone));
            args.Add(("@address",address.Length == 0 ? null : address));
            columns.Add("so_dien_thoai","@phone"); columns.Add("dia_chi","@address");
        }
        var guard = "";
        if (key == "product" || (key == "type" && id == 0))
        {
            args.Add(("@ref",Int(f["ref"])));
            var reference = Categories[key == "product" ? "type" : "unit"];
            guard = $"IF NOT EXISTS(SELECT 1 FROM dbo.{reference.Table} WITH(UPDLOCK,HOLDLOCK) WHERE {reference.Key}=@ref AND trang_thai=1)" +
                (id == 0 ? "" : $" AND NOT EXISTS(SELECT 1 FROM dbo.{d.Table} WHERE {d.Key}=@id AND {reference.Key}=@ref)") +
                " THROW 51103,N'Danh mục liên kết không hoạt động.',1;";
            columns.Add(reference.Key,"@ref");
        }
        if (id == 0 && key is ("type" or "service" or "product"))
        {
            var price = key == "type" ? Num(f["price"],2,max:999.99m) : Num(f["price"]);
            args.Add(("@price",price));
            columns.Add(key == "type" ? "ty_le_loi_nhuan" : key == "service" ? "don_gia_dv" : "don_gia_mua","@price");
        }
        if (id == 0 && key == "product")
        {
            args.Add(("@amount",Num(f["amount"],3,max:9999999.999m)));
            args.Add(("@date",Date(f["date"])));
            columns.Add("so_luong_ton_ban_dau","@amount"); columns.Add("so_luong_ton","@amount");
            columns.Add("ngay_ap_dung_ton_dau","@date");
        }
        var command = id == 0
            ? $"INSERT dbo.{d.Table}({string.Join(",",columns.Keys)}) VALUES({string.Join(",",columns.Values)});"
            : $"UPDATE dbo.{d.Table} SET {string.Join(",",columns.Select(x=>$"{x.Key}={x.Value}"))} WHERE {d.Key}=@id;";
        var saved = await db.Run($"""
            SET XACT_ABORT ON; BEGIN TRANSACTION;
            IF dbo.fn_CoQuyen(@actor,@permission)=0 THROW 51001,N'Không có quyền.',1;
            {guard}
            {command}
            IF @@ROWCOUNT<>1 THROW 51104,N'Danh mục không tồn tại.',1;
            DECLARE @saved int=CASE WHEN @id=0 THEN CONVERT(int,SCOPE_IDENTITY()) ELSE @id END;
            COMMIT;
            SELECT @saved;
            """,args.ToArray());
        return screen == "catalog" ? CatalogLink(key)
            : Url(screen == "quick-customer" ? (f["return"] == "service" ? "service" : "sell") : "buy") +
              "?partner=" + Convert.ToInt32(saved);
    }

    static Task<List<Row>> Groups(Db db) => db.Read("SELECT ma_nhom AS Id,ten_nhom AS Ten FROM dbo.NHOM_NGUOI_DUNG ORDER BY ten_nhom");

    const string ConfirmDialog = """
        <dialog id='confirm-dialog' aria-labelledby='confirm-title' aria-describedby='confirm-message'>
          <h3 id='confirm-title' data-confirm-heading>Xác nhận</h3>
          <p id='confirm-message' data-confirm-body></p>
          <div class='thanh-nut'>
            <span class='gian'></span>
            <button type='button' class='nut' data-confirm-cancel>Hủy</button>
            <button type='button' class='nut chinh' data-confirm-accept>Xác nhận</button>
          </div>
        </dialog>
        """;

    static async Task<string> Accounts(HttpContext c, Db db, IAntiforgery a,
        IFormCollection? submitted = null, string? error = null)
    {
        var query = c.Request.Query["q"].ToString();
        var accounts = await db.Read("""
            SELECT TOP(500) u.ma_nguoi_dung AS [Mã],u.ten_dang_nhap AS [Tài khoản],u.ho_ten AS [Họ tên],u.ma_nhom AS [Mã nhóm],
            n.ten_nhom AS [Nhóm],u.trang_thai AS [Hoạt động] FROM dbo.NGUOI_DUNG u JOIN dbo.NHOM_NGUOI_DUNG n ON n.ma_nhom=u.ma_nhom
            WHERE @q=N'' OR CHARINDEX(@q,u.ten_dang_nhap)>0 OR CHARINDEX(@q,u.ho_ten)>0 ORDER BY u.ma_nguoi_dung
            """,("@q",query));
        var groups = await Groups(db);
        var addRetry = submitted is not null && submitted["id"] == "0" && submitted["operation"] != "lock";
        string Edit(Row? r) => Form(c,a,Url("accounts"),Hidden("id",r?.GetValueOrDefault("Mã") ?? 0) +
            (r is null ? Input("username","Tên đăng nhập",addRetry ? submitted!["username"].ToString() : null,max:50) : "") +
            Input("name","Họ tên",r is null && addRetry ? submitted!["name"].ToString() : r?.GetValueOrDefault("Họ tên"),max:100) +
            Select("group","Nhóm",groups,r is null && addRetry ? submitted!["group"].ToString() : r?.GetValueOrDefault("Mã nhóm")) +
            Input("password",r is null ? "Mật khẩu" : "Mật khẩu mới nếu đặt lại",type:"password",required:r is null,max:72) +
            Input("confirmation","Nhập lại mật khẩu",type:"password",required:r is null,max:72) + Button("Lưu"));
        var currentActor = Actor(c);
        string LockForm(Row r)
        {
            if (Convert.ToInt32(r["Mã"]) == currentActor)
                return "<span class='phu'>Đang đăng nhập</span>";
            var locking = r["Hoạt động"] is true;
            var username = Convert.ToString(r["Tài khoản"]) ?? "";
            var fullName = Convert.ToString(r["Họ tên"]) ?? "";
            var title = locking ? "Xác nhận khóa tài khoản" : "Xác nhận mở khóa tài khoản";
            var message = locking
                ? $"Bạn có chắc muốn khóa tài khoản \"{username}\" ({fullName})? Tài khoản bị khóa sẽ không thể đăng nhập và phiên hiện tại sẽ mất quyền truy cập."
                : $"Bạn có chắc muốn mở khóa tài khoản \"{username}\" ({fullName})?";
            var attrs = $"data-confirm-title='{E(title)}' data-confirm-message='{E(message)}' data-confirm-ok='Xác nhận'";
            return Form(c, a, Url("accounts"),
                Hidden("id", r["Mã"]) + Hidden("operation", "lock") + Hidden("lock", locking ? 1 : 0) +
                Button(locking ? "Khóa" : "Mở khóa", locking ? "nut canh-bao" : "nut"),
                attrs);
        }
        var errorHtml = string.IsNullOrEmpty(error) ? "" : $"<p class='bao loi' role='alert'>{E(error)}</p>";
        return errorHtml + $"<form>{Input("q","Tìm tài khoản",query,required:false)}{Button("Tìm")}</form>" +
            Grid(accounts, r => "<details><summary>Sửa / đặt lại mật khẩu</summary>" + Edit(r) + "</details>" + LockForm(r)) +
            "<section class='the'><h3>Thêm tài khoản</h3>" + Edit(null) + "</section>" + ConfirmDialog;
    }

    const string AdminWrite = """
        SET XACT_ABORT ON; BEGIN TRANSACTION;
        DECLARE @gate int;
        EXEC @gate=sp_getapplock @Resource='AnhKim-security',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
        IF @gate<0 THROW 51105,N'Không thể khóa dữ liệu quản trị.',1;
        IF dbo.fn_CoQuyen(@actor,1)=0 THROW 51001,N'Không có quyền.',1;
        """;
    static async Task<string> SaveAccount(Db db,int actor,IFormCollection f)
    {
        var id=Int(f["id"],0);
        if (f["operation"] == "lock")
        {
            await db.Run(AdminWrite + "\nEXEC dbo.sp_KhoaMoKhoaTaiKhoan @actor,@id,@lock; COMMIT;",
                ("@actor",actor),("@id",id),("@lock",Int(f["lock"],0,1)));
            return Url("accounts");
        }
        var password=f["password"].ToString();
        string? hash=null;
        if (id == 0 || password.Length != 0)
        {
            if (password.Length < 10 || Encoding.UTF8.GetByteCount(password)>72 || password != f["confirmation"].ToString())
                throw new InvalidDataException("Mật khẩu cần tối thiểu 10 ký tự, tối đa 72 byte và khớp ô nhập lại.");
            hash=BCrypt.Net.BCrypt.HashPassword(password,12);
        }
        var args=new List<(string,object?)> { ("@actor",actor),("@id",id),("@name",Text(f,"name",100)),
            ("@group",Int(f["group"])),("@hash",hash) };
        var sql="EXEC dbo.sp_SuaTaiKhoan @actor,@id,@name,@group,@hash;";
        if (id == 0)
        {
            var name=Text(f,"username",50).ToLowerInvariant();
            if (!Regex.IsMatch(name,@"^[a-z0-9_.]{3,50}$")) throw new InvalidDataException("Tên đăng nhập cần 3–50 ký tự hợp lệ.");
            args.Add(("@user",name));
            sql="INSERT dbo.NGUOI_DUNG(ten_dang_nhap,mat_khau,ho_ten,ma_nhom) VALUES(@user,@hash,@name,@group);";
        }
        await db.Run(AdminWrite + "\n" + sql + " COMMIT;",args.ToArray());
        return Url("accounts");
    }

    static async Task<string> Roles(HttpContext c, Db db, IAntiforgery a,
        IFormCollection? submitted = null, string? error = null)
    {
        var groups=await Groups(db);
        var permissions=await db.Read("SELECT ma_quyen AS Id,ten_quyen AS Ten FROM dbo.QUYEN ORDER BY ma_quyen");
        var assignments=(await db.Read("SELECT ma_nhom,ma_quyen FROM dbo.PHAN_QUYEN"))
            .ToLookup(r=>Convert.ToInt32(r["ma_nhom"]),r=>Convert.ToInt32(r["ma_quyen"]));
        var addRetry = submitted is not null && submitted["id"] == "0" && submitted["operation"] != "delete";
        var submittedPerms = addRetry ? submitted!["permission"].ToHashSet() : null;
        string Edit(int id,object? name) => Form(c,a,Url("roles"),Hidden("id",id)+Input("name","Tên nhóm",id == 0 && addRetry ? submitted!["name"].ToString() : name,max:50)+
            string.Concat(permissions.Select(r=>$"<label>{E(r["Ten"])}<input type='checkbox' name='permission' value='{E(r["Id"])}' "+
                ((id == 0 && submittedPerms is not null ? submittedPerms.Contains(Convert.ToString(r["Id"]) ?? "") : assignments[id].Contains(Convert.ToInt32(r["Id"]))) ? "checked" : "")+"></label>"))+Button("Lưu nhóm"));
        var errorHtml = string.IsNullOrEmpty(error) ? "" : $"<p class='bao loi' role='alert'>{E(error)}</p>";
        return errorHtml + Grid(groups,r=>"<details><summary>Sửa quyền</summary>"+Edit(Convert.ToInt32(r["Id"]),r["Ten"])+"</details>"+
            "<details><summary>Xóa nhóm</summary>"+Form(c,a,Url("roles"),Hidden("id",r["Id"])+Hidden("operation","delete")+Button("Xác nhận xóa"))+"</details>")+
            "<section class='the'><h3>Thêm nhóm</h3>"+Edit(0,null)+"</section>";
    }

    static async Task<string> SaveRole(Db db,int actor,IFormCollection f)
    {
        var id=Int(f["id"],0);
        if (f["operation"] == "delete")
            await db.Run(AdminWrite + "\nEXEC dbo.sp_XoaNhom @actor,@id; COMMIT;",("@actor",actor),("@id",id));
        else
        {
            var table=Table.Create("dbo.DanhSachQuyenType",("ma_quyen",typeof(int)));
            foreach (var p in f["permission"].Distinct()) table.Data.Rows.Add(Int(p,1,11));
            await db.Run("EXEC dbo.sp_LuuNhomWeb @actor,@id,@name,@rights",("@actor",actor),("@id",id),
                ("@name",Text(f,"name",50)),("@rights",table));
        }
        return Url("roles");
    }

    static async Task<string> Rules(HttpContext c, Db db, IAntiforgery a, string? error = null)
    {
        var types=await db.Read("""
            SELECT l.ma_loai AS Id,CONCAT(l.ten_loai,N' · ',l.ty_le_loi_nhuan,N'% · ',d.ten_dvt) AS Ten,
            l.ty_le_loi_nhuan AS ProfitRate,l.ma_dvt AS UnitId
            FROM dbo.LOAI_SAN_PHAM l JOIN dbo.DON_VI_TINH d ON d.ma_dvt=l.ma_dvt WHERE l.trang_thai=1 ORDER BY l.ten_loai
            """);
        var services=await db.Read("SELECT ma_loai_dv AS Id,CONCAT(ten_loai_dv,N' · ',don_gia_dv,N' đ') AS Ten,don_gia_dv AS Price FROM dbo.LOAI_DICH_VU WHERE trang_thai=1 ORDER BY ten_loai_dv");
        var units=await Choices(db,Categories["unit"]);
        var deposit=await db.Run("SELECT gia_tri_so FROM dbo.THAM_SO WHERE ma_tham_so='TyLeTraTruocToiThieu'");
        string Rule(string key,string title,object? expected,string fields) =>
            $"<fieldset class='the'><legend>{E(title)}</legend>{Form(c,a,Url("rules"),Hidden("kind",key)+Hidden("expected",Convert.ToString(expected,CultureInfo.InvariantCulture))+fields+Button("Lưu quy định"))}</fieldset>";
        string RuleWithTarget(string key,string title,string label,List<Row> targets,string valueColumn,string fields)
        {
            var options = string.Concat(targets.Select(row =>
                $"<option value='{E(row["Id"])}' data-current='{E(Convert.ToString(row[valueColumn],CultureInfo.InvariantCulture))}'>{E(row["Ten"])}</option>"));
            return Rule(key,title,null,
                $"<label>{E(label)}<select name='id' required><option value=''>Chọn...</option>{options}</select></label>" + fields);
        }
        var errorHtml = string.IsNullOrEmpty(error) ? "" : $"<p class='bao loi' role='alert'>{E(error)}</p>";
        return errorHtml + "<p>Giá trị mới áp dụng cho giao dịch tiếp theo. Đơn giá đã ghi trên chứng từ được giữ nguyên.</p>"+
            RuleWithTarget("LOI_NHUAN","Tỷ lệ lợi nhuận","Loại sản phẩm",types,"ProfitRate",Input("value","Tỷ lệ mới (%)",type:"number",step:"0.01"))+
            RuleWithTarget("DON_VI","Đơn vị tính","Loại sản phẩm",types,"UnitId",Select("value","Đơn vị mới",units))+
            RuleWithTarget("GIA_DV","Đơn giá dịch vụ","Loại dịch vụ",services,"Price",Input("value","Đơn giá mới (đ)",type:"number"))+
            Rule("TRA_TRUOC","Trả trước tối thiểu",deposit,Input("value",$"Tỷ lệ mới (%). Hiện tại {deposit}%",type:"number",step:"0.01"));
    }

    static async Task<string> SaveRule(Db db,int actor,IFormCollection f)
    {
        var kind=Text(f,"kind",20);
        var number=kind switch
        {
            "LOI_NHUAN" => Num(f["value"],2,max:999.99m),
            "DON_VI" => Int(f["value"]),
            "GIA_DV" => Num(f["value"]),
            "TRA_TRUOC" => Num(f["value"],2,max:100),
            _ => throw new InvalidDataException("Quy định không hợp lệ.")
        };
        var expected = f["expected"].ToString();
        decimal? previous = expected.Length == 0 ? null : kind == "DON_VI" ? Int(expected) : Num(expected,2);
        await db.Run("""
            IF EXISTS (SELECT 1 FROM sys.parameters WHERE object_id=OBJECT_ID(N'dbo.usp_DoiQuyDinh') AND name=N'@GiaTriCu')
                EXEC dbo.usp_DoiQuyDinh @actor,@kind,@id,@value,@expected;
            ELSE
            BEGIN
                SET XACT_ABORT ON;
                IF dbo.fn_CoQuyen(@actor,11)=0 THROW 51001,N'Không có quyền UC10.',1;
                BEGIN TRY
                    BEGIN TRANSACTION;
                    DECLARE @HienHanh decimal(20,2), @DonViMoi int;
                    IF @kind='LOI_NHUAN'
                        SELECT @HienHanh=ty_le_loi_nhuan FROM dbo.LOAI_SAN_PHAM WITH (UPDLOCK,HOLDLOCK)
                        WHERE ma_loai=@id AND trang_thai=1;
                    ELSE IF @kind='DON_VI'
                    BEGIN
                        -- Match the procedure's lock order when changing a unit.
                        SELECT @DonViMoi=ma_dvt FROM dbo.DON_VI_TINH WITH (UPDLOCK,HOLDLOCK)
                        WHERE ma_dvt=@value AND trang_thai=1;
                        SELECT @HienHanh=ma_dvt FROM dbo.LOAI_SAN_PHAM WITH (UPDLOCK,HOLDLOCK)
                        WHERE ma_loai=@id AND trang_thai=1;
                    END
                    ELSE IF @kind='GIA_DV'
                        SELECT @HienHanh=don_gia_dv FROM dbo.LOAI_DICH_VU WITH (UPDLOCK,HOLDLOCK)
                        WHERE ma_loai_dv=@id AND trang_thai=1;
                    ELSE IF @kind='TRA_TRUOC'
                        SELECT @HienHanh=gia_tri_so FROM dbo.THAM_SO WITH (UPDLOCK,HOLDLOCK)
                        WHERE ma_tham_so='TyLeTraTruocToiThieu';

                    IF @HienHanh IS NULL THROW 51008,N'Không tìm thấy đối tượng hoạt động/cấu hình.',1;
                    IF @expected IS NOT NULL AND @HienHanh<>@expected
                        THROW 51112,N'Quy định đã bị thay đổi bởi thao tác khác. Vui lòng tải lại trang trước khi lưu.',1;
                    IF @HienHanh=@value
                        THROW 51111,N'Giá trị mới trùng với giá trị hiện hành, không có thay đổi.',1;
                    IF @kind='DON_VI' AND @DonViMoi IS NULL THROW 51007,N'Đơn vị mới không hoạt động.',1;

                    EXEC dbo.usp_DoiQuyDinh @actor,@kind,@id,@value;
                    COMMIT TRANSACTION;
                END TRY
                BEGIN CATCH
                    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
                    THROW;
                END CATCH;
            END;
            """,("@actor",actor),("@kind",kind),
            ("@id",kind == "TRA_TRUOC" ? null : Int(f["id"])),("@value",number),("@expected",previous));
        return Url("rules");
    }
}
