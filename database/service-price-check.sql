-- Additive migration for an existing demo database; no existing rows are changed.
IF TYPE_ID(N'dbo.DongDichVuGiaXemTruoc') IS NULL
 EXEC(N'CREATE TYPE dbo.DongDichVuGiaXemTruoc AS TABLE
     (stt int NOT NULL PRIMARY KEY, gia_xem_truoc decimal(18,0) NOT NULL)');
GO
CREATE OR ALTER PROCEDURE dbo.sp_LapPhieuDichVuXacNhanGia
 @ma_nguoi_dung int,
 @ma_kh int,
 @ngay_lap date,
 @dong dbo.DongDichVuType READONLY,
 @gia dbo.DongDichVuGiaXemTruoc READONLY,
 @ty_le_xem_truoc decimal(5,2),
 @so_phieu int OUTPUT
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET @so_phieu = NULL;
 BEGIN TRY
  BEGIN TRANSACTION;
  IF dbo.fn_CoQuyen(@ma_nguoi_dung,4)=0
   THROW 50011,N'Bạn không có quyền lập phiếu dịch vụ.',1;
  IF NOT EXISTS(SELECT 1 FROM @dong)
     OR (SELECT COUNT(*) FROM @dong)<>(SELECT COUNT(*) FROM @gia)
     OR EXISTS(SELECT 1 FROM @dong d LEFT JOIN @gia g ON g.stt=d.stt WHERE g.stt IS NULL)
   THROW 51108,N'Thiếu giá dịch vụ đã xem. Vui lòng tải lại phiếu.',1;
  DECLARE @ty_le_hien_tai decimal(5,2);
  SELECT @ty_le_hien_tai=gia_tri_so FROM dbo.THAM_SO WITH(HOLDLOCK)
   WHERE ma_tham_so='TyLeTraTruocToiThieu';
  IF @ty_le_hien_tai IS NULL OR @ty_le_xem_truoc IS NULL OR @ty_le_hien_tai<>@ty_le_xem_truoc
   THROW 51109,N'Tỷ lệ trả trước đã thay đổi. Vui lòng tải lại phiếu và kiểm tra lại.',1;
  DECLARE @hien_tai TABLE(stt int NOT NULL PRIMARY KEY, gia decimal(18,0) NOT NULL);
  INSERT @hien_tai(stt,gia)
   SELECT d.stt,l.don_gia_dv FROM @dong d
   JOIN dbo.LOAI_DICH_VU l WITH(HOLDLOCK) ON l.ma_loai_dv=d.ma_loai_dv
   WHERE l.trang_thai=1;
  IF (SELECT COUNT(*) FROM @hien_tai)<>(SELECT COUNT(*) FROM @dong)
   THROW 50005,N'Loại dịch vụ không tồn tại hoặc đã ngừng sử dụng.',1;
  IF EXISTS(SELECT 1 FROM @hien_tai h JOIN @gia g ON g.stt=h.stt WHERE h.gia<>g.gia_xem_truoc)
   THROW 51110,N'Giá dịch vụ đã thay đổi. Vui lòng tải lại phiếu và xác nhận giá mới.',1;
  EXEC dbo.sp_LapPhieuDichVu @ma_nguoi_dung,@ma_kh,@ngay_lap,@dong,@so_phieu OUTPUT;
  COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
