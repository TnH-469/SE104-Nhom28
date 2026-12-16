CREATE OR ALTER PROCEDURE dbo.sp_BaoCaoTon @ActorId int, @TuNgay date
AS
BEGIN
 SET NOCOUNT ON;
 IF dbo.fn_CoQuyen(@ActorId,7)=0 THROW 51001,N'Không có quyền xem báo cáo.',1;
 IF @TuNgay IS NULL OR DAY(@TuNgay)<>1 THROW 51003,N'Kỳ phải bắt đầu vào ngày đầu tháng.',1;
 DECLARE @DenNgay date=DATEADD(month,1,@TuNgay);
 ;WITH M AS (
 SELECT c.ma_sp,
 SUM(CASE WHEN p.ngay_lap < @TuNgay THEN c.so_luong ELSE 0 END) AS mua_truoc,
 SUM(CASE WHEN p.ngay_lap >= @TuNgay THEN c.so_luong ELSE 0 END) AS mua_ky
 FROM dbo.CT_PHIEU_MUA c JOIN dbo.PHIEU_MUA_HANG p ON p.so_phieu=c.so_phieu
 WHERE p.ngay_lap < @DenNgay GROUP BY c.ma_sp
), B AS (
 SELECT c.ma_sp,
 SUM(CASE WHEN p.ngay_lap < @TuNgay THEN c.so_luong ELSE 0 END) AS ban_truoc,
 SUM(CASE WHEN p.ngay_lap >= @TuNgay THEN c.so_luong ELSE 0 END) AS ban_ky
 FROM dbo.CT_PHIEU_BAN c JOIN dbo.PHIEU_BAN_HANG p ON p.so_phieu=c.so_phieu
 WHERE p.ngay_lap < @DenNgay GROUP BY c.ma_sp
), R AS (
 SELECT sp.ma_sp,sp.ten_sp,
 sp.so_luong_ton_ban_dau + COALESCE(M.mua_truoc,0)-COALESCE(B.ban_truoc,0) AS ton_dau,
 COALESCE(M.mua_ky,0) AS mua_vao,COALESCE(B.ban_ky,0) AS ban_ra,dvt.ten_dvt
 FROM dbo.SAN_PHAM sp JOIN dbo.LOAI_SAN_PHAM l ON l.ma_loai=sp.ma_loai
 JOIN dbo.DON_VI_TINH dvt ON dvt.ma_dvt=l.ma_dvt
 LEFT JOIN M ON M.ma_sp=sp.ma_sp LEFT JOIN B ON B.ma_sp=sp.ma_sp
 WHERE sp.ngay_ap_dung_ton_dau < @DenNgay
)
SELECT ROW_NUMBER() OVER(ORDER BY ma_sp) AS STT,ten_sp AS SanPham,
 ton_dau AS TonDau,mua_vao AS MuaVao,ban_ra AS BanRa,
 ton_dau+mua_vao-ban_ra AS TonCuoi,ten_dvt AS DonViTinh
FROM R ORDER BY ma_sp;
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_LuuNhomWeb
 @ActorId int,@Id int,@Ten nvarchar(50),@Quyen dbo.DanhSachQuyenType READONLY
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRANSACTION;
 DECLARE @lock int;
 EXEC @lock=sp_getapplock @Resource='AnhKim-security',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
 IF @lock<0 THROW 51105,N'Không thể khóa dữ liệu quản trị.',1;
 IF dbo.fn_CoQuyen(@ActorId,1)=0 THROW 51001,N'Không có quyền.',1;
 IF NOT EXISTS(SELECT 1 FROM @Quyen) THROW 50019,N'Nhóm phải có ít nhất một quyền.',1;
 IF @Id=0
 BEGIN
  INSERT dbo.NHOM_NGUOI_DUNG(ten_nhom) VALUES(@Ten);
  SET @Id=CONVERT(int,SCOPE_IDENTITY());
 END
 ELSE
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM dbo.NHOM_NGUOI_DUNG WHERE ma_nhom=@Id)
   THROW 50020,N'Nhóm không tồn tại.',1;
  IF EXISTS(SELECT 1 FROM dbo.NGUOI_DUNG WHERE ma_nguoi_dung=@ActorId AND ma_nhom=@Id)
     AND NOT EXISTS(SELECT 1 FROM @Quyen WHERE ma_quyen=1)
   THROW 51102,N'Không được tự bỏ quyền quản trị.',1;
  UPDATE dbo.NHOM_NGUOI_DUNG SET ten_nhom=@Ten WHERE ma_nhom=@Id;
  DELETE dbo.PHAN_QUYEN WHERE ma_nhom=@Id;
 END;
 INSERT dbo.PHAN_QUYEN(ma_nhom,ma_quyen) SELECT @Id,ma_quyen FROM @Quyen;
 COMMIT;
END;
GO
