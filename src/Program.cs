using System.Globalization;
using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Data.SqlClient;

CultureInfo.DefaultThreadCurrentCulture = CultureInfo.InvariantCulture;
var builder = WebApplication.CreateBuilder(args.Where(arg => arg != "--init").ToArray());
builder.Services.AddSingleton<Db>();
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(options =>
{
    options.LoginPath = "/login";
    options.Cookie.Name = "AnhKim.Session";
    options.Cookie.HttpOnly = true;
    options.Cookie.SameSite = SameSiteMode.Lax;
    options.ExpireTimeSpan = TimeSpan.FromHours(4);
});
builder.Services.AddAuthorization();
builder.Services.AddAntiforgery();
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = 429;
    options.AddPolicy("login", context => RateLimitPartition.GetFixedWindowLimiter(
        context.Connection.RemoteIpAddress?.ToString() ?? "local",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 10, Window = TimeSpan.FromMinutes(1) }));
});
var app = builder.Build();
if (args.Contains("--init"))
{
    await app.Services.GetRequiredService<Db>().Initialize(app.Environment.ContentRootPath);
    Console.WriteLine("Đã khởi tạo AnhKimDemo.");
    return;
}
const string DummyPasswordHash = "$2b$12$MQkLqml.3tp4V4Ta04j0s.iAjNJIDCaFo7.26qQsmCXCLyH6XDyji";

app.Use(async (context, next) =>
{
    context.Response.Headers["X-Content-Type-Options"] = "nosniff";
    context.Response.Headers["X-Frame-Options"] = "DENY";
    context.Response.Headers["Referrer-Policy"] = "same-origin";
    await next();
});
app.UseStaticFiles();
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/login", (HttpContext c, IAntiforgery a) => Html.Raw(Html.Page(c, a, "Đăng nhập",
    Html.Form(c, a, "/login", Html.Input("username", "Tên đăng nhập", max: 50) +
    "<label>Mật khẩu<span class='nhom-o'><input name='password' type='password' maxlength='72' autocomplete='current-password' required>" +
    "<button type='button' class='nut' data-toggle-password aria-label='Hiện mật khẩu' aria-pressed='false'>Hiện</button></span></label>" + Html.Button("Đăng nhập")))));
app.MapPost("/login", async (HttpContext c, Db db, IAntiforgery a) =>
{
    if (!await a.IsRequestValidAsync(c)) return Results.BadRequest("Phiên biểu mẫu đã hết hạn.");
    var form = await c.Request.ReadFormAsync();
    var user = (await db.Read("EXEC dbo.sp_LayNguoiDungDeDangNhap @u", ("@u", form["username"].ToString().Trim().ToLowerInvariant()))).FirstOrDefault();
    var password = form["password"].ToString();
    var hash = user is not null ? Convert.ToString(user["mat_khau"]) ?? DummyPasswordHash : DummyPasswordHash;
    var passwordWithinLimit = System.Text.Encoding.UTF8.GetByteCount(password) <= 72;
    var passwordMatches = passwordWithinLimit && BCrypt.Net.BCrypt.Verify(password, hash);
    if (user is null || user["trang_thai"] is not true || !passwordMatches)
        return Results.Redirect("/login?message=" + Uri.EscapeDataString("Thông tin đăng nhập không hợp lệ"));
    var identity = new ClaimsIdentity(new[] { new Claim(ClaimTypes.NameIdentifier, Convert.ToString(user["ma_nguoi_dung"])!),
        new Claim(ClaimTypes.Name, Convert.ToString(user["ho_ten"])!) }, CookieAuthenticationDefaults.AuthenticationScheme);
    await c.SignInAsync(new ClaimsPrincipal(identity));
    return Results.Redirect("/");
}).RequireRateLimiting("login");
app.MapPost("/logout", async (HttpContext c, IAntiforgery a) =>
{
    if (!await a.IsRequestValidAsync(c)) return Results.BadRequest();
    await c.SignOutAsync();
    return Results.Redirect("/login");
}).RequireAuthorization();

app.MapGet("/", (HttpContext c, Db db, IAntiforgery a) => Web.Show(c, db, a, "home")).RequireAuthorization();
app.MapGet("/ui/{screen}", (HttpContext c, Db db, IAntiforgery a, string screen) => Web.Show(c, db, a, screen)).RequireAuthorization();
app.MapPost("/ui/{screen}", (HttpContext c, Db db, IAntiforgery a, string screen) => Web.Submit(c, db, a, screen)).RequireAuthorization();
app.Run();
