-- Additional objects, safe to apply once to an existing demo database.
IF TYPE_ID(N'dbo.DongBanGiaXemTruoc') IS NULL
 EXEC(N'CREATE TYPE dbo.DongBanGiaXemTruoc AS TABLE
     (ma_sp int NOT NULL PRIMARY KEY, gia_xem_truoc decimal(18,0) NOT NULL)');
GO
CREATE OR ALTER PROCEDURE dbo.usp_LuuPhieuBanXacNhanGia
 @ActorId int,
 @ma_kh int,
 @NgayLap date,
 @Dong dbo.DongBan READONLY,
 @Gia dbo.DongBanGiaXemTruoc READONLY
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 BEGIN TRY
  BEGIN TRANSACTION;
  IF dbo.fn_CoQuyen(@ActorId,3)=0
   THROW 51001,N'Không có quyền.',1;
  IF NOT EXISTS(SELECT 1 FROM @Dong)
     OR (SELECT COUNT(*) FROM @Dong)<>(SELECT COUNT(*) FROM @Gia)
     OR EXISTS(SELECT 1 FROM @Dong d LEFT JOIN @Gia g ON g.ma_sp=d.ma_sp WHERE g.ma_sp IS NULL)
   THROW 51106,N'Thiếu giá đã xem của sản phẩm. Vui lòng tải lại phiếu.',1;
  DECLARE @HienTai TABLE(ma_sp int NOT NULL PRIMARY KEY, gia decimal(18,0) NOT NULL);
  INSERT @HienTai(ma_sp,gia)
  SELECT d.ma_sp, CONVERT(decimal(18,0),ROUND(CONVERT(decimal(28,5),s.don_gia_mua)*(1+l.ty_le_loi_nhuan/100.0),0))
  FROM @Dong d
  JOIN dbo.SAN_PHAM s WITH(UPDLOCK,HOLDLOCK) ON s.ma_sp=d.ma_sp
  JOIN dbo.LOAI_SAN_PHAM l WITH(UPDLOCK,HOLDLOCK) ON l.ma_loai=s.ma_loai
  JOIN dbo.DON_VI_TINH v WITH(UPDLOCK,HOLDLOCK) ON v.ma_dvt=l.ma_dvt
  WHERE s.trang_thai=1 AND l.trang_thai=1 AND v.trang_thai=1 AND s.ngay_ap_dung_ton_dau<=@NgayLap;
  IF (SELECT COUNT(*) FROM @HienTai)<>(SELECT COUNT(*) FROM @Dong)
   THROW 51005,N'Sản phẩm, loại hoặc đơn vị không còn hợp lệ.',1;
  IF EXISTS(SELECT 1 FROM @HienTai h JOIN @Gia g ON g.ma_sp=h.ma_sp WHERE h.gia<>g.gia_xem_truoc)
   THROW 51107,N'Giá sản phẩm đã thay đổi. Vui lòng tải lại phiếu và xác nhận giá mới.',1;
  EXEC dbo.usp_LuuPhieuBan @ActorId=@ActorId,@ma_kh=@ma_kh,@NgayLap=@NgayLap,@Dong=@Dong;
  COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
