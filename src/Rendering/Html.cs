using System.Net;
using System.Globalization;
using System.Text;
using Microsoft.AspNetCore.Antiforgery;

static class Html
{
    static readonly CultureInfo Vietnamese = CultureInfo.GetCultureInfo("vi-VN");

    public static string DecimalDisplay(object? value)
        => Convert.ToDecimal(value, CultureInfo.InvariantCulture).ToString("#,##0.###", Vietnamese);

    static object? CellDisplay(string key, object? value)
    {
        if (value is not decimal and not int and not long) return value;
        return key switch
        {
            "Giá bán" or "Đơn giá" or "Thành tiền" or "Tổng tiền" or "Đã trả" or "Còn lại" or
            "Tồn" or "Tồn đầu" or "Mua vào" or "Bán ra" or "Tồn cuối" or "Số lượng" or "SL" or
            "TonDau" or "MuaVao" or "BanRa" or "TonCuoi" => DecimalDisplay(value),
            _ => value
        };
    }
    public static string E(object? value) => WebUtility.HtmlEncode(value switch
    {
        DateTime date => date.ToString("yyyy-MM-dd"),
        bool flag => flag ? "Có" : "Không",
        _ => Convert.ToString(value) ?? ""
    });

    public static IResult Raw(string html, int status = 200) => Results.Content(html, "text/html; charset=utf-8", statusCode: status);

    public static string Page(HttpContext c, IAntiforgery a, string title, string body, string nav = "")
    {
        var rawMessage = c.Request.Query.ContainsKey("message") ? c.Request.Query["message"].ToString() : "";
        var messageClass = c.User.Identity?.IsAuthenticated == true && rawMessage.Contains("thành công", StringComparison.OrdinalIgnoreCase)
            ? "bao thanh-cong" : "bao nhac";
        var message = rawMessage.Length > 0 ? $"<p class='{messageClass}' role='status'>{E(rawMessage)}</p>" : "";
        var head = $"<!doctype html><html lang='vi'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'><title>{E(title)} | Tiệm vàng Ánh Kim</title><link rel='stylesheet' href='/assets/css/fonts.css'><link rel='stylesheet' href='/assets/css/style.css'><link rel='stylesheet' href='/app.css'><script defer src='/app.js'></script></head>";
        if (c.User.Identity?.IsAuthenticated != true)
            return head + $"""
                <body><main class='trang-dang-nhap'><section class='dn-trai'>
                <img src='/assets/img/logo.png' alt='' class='logo-lon'><h1>Tiệm vàng Ánh Kim</h1>
                <p>Hệ thống quản lý cửa hàng kinh doanh vàng bạc đá quý</p>
                <div class='trang-suc'><img src='/assets/img/sp/ring_kc.png' alt=''><img src='/assets/img/sp/chain.png' alt=''><img src='/assets/img/sp/earrings.png' alt=''></div>
                </section><section class='dn-phai'><div class='hop-dang-nhap'><h2>{E(title)}</h2>
                <p class='phu'>Sử dụng tài khoản do Quản trị hệ thống cấp.</p>{message}{body}</div></section></main></body></html>
                """;
        return head + $"""
            <body><header class='thanh-tren'><a class='thuong-hieu' href='/'><img src='/assets/img/logo.png' alt=''><span>Tiệm vàng Ánh Kim</span></a>
            <div class='tieu-de'>{E(title.ToUpperInvariant())}</div><div class='nguoi-dung'><span>{E(c.User.Identity?.Name)}</span>
            <span class='anh-dai-dien' aria-hidden='true'>AK</span>{Form(c,a,"/logout","<button class='nut-dong logout' title='Đăng xuất'>Đăng xuất</button>")}</div></header>
            <div class='khung'><nav class='thanh-ben' aria-label='Điều hướng chính'>{nav}</nav>
            <main id='noi-dung' class='noi-dung'><h1 class='page-heading'>{E(title)}</h1>{message}{body}</main></div></body></html>
            """;
    }

    public static string Form(HttpContext c, IAntiforgery a, string action, string body, string attributes = "")
    {
        var token = a.GetAndStoreTokens(c);
        var extra = string.IsNullOrEmpty(attributes) ? "" : " " + attributes;
        return $"<form method='post' action='{E(action)}'{extra}>{Hidden(token.FormFieldName, token.RequestToken)}{body}</form>";
    }

    public static string Hidden(string name, object? value) => $"<input type='hidden' name='{E(name)}' value='{E(value)}'>";
    public static string Button(string text, string cssClass = "nut chinh") => $"<button class='{E(cssClass)}'>{E(text)}</button>";
    public static string Input(string name, string label, object? value = null, string type = "text",
        bool required = true, int max = 200, string step = "1")
    {
        var maxAttr = type is "text" or "password" or "tel" or "search" or "email" ? $" maxlength='{max}'" : "";
        var stepAttr = type == "number" ? $" step='{E(step)}'" : "";
        var reqAttr = required ? " required" : "";
        return $"<label>{E(label)}<input name='{E(name)}' type='{E(type)}' value='{E(value)}'{maxAttr}{stepAttr}{reqAttr}></label>";
    }

    public static string Select(string name, string label, IEnumerable<Row> rows, object? current = null, bool required = true)
        => $"<label>{E(label)}<select name='{E(name)}' {(required ? "required" : "")}><option value=''>Chọn…</option>" +
        string.Concat(rows.Select(row => $"<option value='{E(row["Id"])}' {(Equals(Convert.ToString(current), Convert.ToString(row["Id"])) ? "selected" : "")}>{E(row["Ten"])}</option>")) +
        "</select></label>";

    public static string Grid(List<Row> rows, Func<Row, string>? actions = null)
    {
        if (rows.Count == 0) return "<p class='muted'>Không có dữ liệu.</p>";
        var s = new StringBuilder("<div class='cuon-ngang'><table class='bang'><thead><tr>");
        foreach (var key in rows[0].Keys)
        {
            var label = key switch
            {
                "Id" => "Mã", "Ten" => "Tên", "SanPham" => "Sản phẩm", "TonDau" => "Tồn đầu",
                "MuaVao" => "Mua vào", "BanRa" => "Bán ra", "TonCuoi" => "Tồn cuối", "DonViTinh" => "Đơn vị tính",
                _ => key
            };
            s.Append($"<th scope='col'>{E(label)}</th>");
        }
        if (actions != null) s.Append("<th class='no-print'>Thao tác</th>");
        s.Append("</tr></thead><tbody>");
        foreach (var row in rows)
        {
            s.Append("<tr>");
            foreach (var (key, value) in row) s.Append($"<td>{E(CellDisplay(key, value))}</td>");
            if (actions != null) s.Append($"<td class='actions no-print'>{actions(row)}</td>");
            s.Append("</tr>");
        }
        return s.Append("</tbody></table></div>").ToString();
    }

    public static string Print => "<button type='button' data-print class='nut no-print'>In / lưu PDF</button>";
}
