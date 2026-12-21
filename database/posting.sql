CREATE TYPE dbo.DongBan AS TABLE(ma_sp int PRIMARY KEY,so_luong decimal(10,3) NOT NULL);
GO
CREATE TYPE dbo.DongMua AS TABLE(ma_sp int PRIMARY KEY,so_luong decimal(10,3) NOT NULL,don_gia_mua decimal(18,0) NOT NULL);
GO
CREATE PROCEDURE dbo.usp_LuuPhieuBan
 @ActorId int,@ma_kh int,@NgayLap date,@Dong dbo.DongBan READONLY
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF dbo.fn_CoQuyen(@ActorId,3)=0 THROW 51001,N'Không có quyền.',1;
 IF @NgayLap IS NULL OR NOT EXISTS(SELECT 1 FROM @Dong) THROW 51002,N'Phiếu phải có ngày và ít nhất một dòng.',1;
 IF EXISTS(SELECT 1 FROM @Dong x WHERE so_luong<=0) THROW 51003,N'Số lượng/đơn giá không hợp lệ.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  IF NOT EXISTS(SELECT 1 FROM dbo.KHACH_HANG WITH(UPDLOCK,HOLDLOCK) WHERE ma_kh=@ma_kh AND trang_thai=1)
   THROW 51004,N'Đối tác không hoạt động.',1;
  DECLARE @C TABLE(ma_sp int PRIMARY KEY,so_luong decimal(10,3),gia decimal(18,0),tien decimal(18,0));
  INSERT @C(ma_sp,so_luong,gia)
   SELECT x.ma_sp,x.so_luong,CONVERT(decimal(18,0),ROUND(CONVERT(decimal(28,5),s.don_gia_mua)*(1+l.ty_le_loi_nhuan/100.0),0))
   FROM @Dong x JOIN dbo.SAN_PHAM s WITH(UPDLOCK,HOLDLOCK) ON s.ma_sp=x.ma_sp
   JOIN dbo.LOAI_SAN_PHAM l WITH(UPDLOCK,HOLDLOCK) ON l.ma_loai=s.ma_loai
   JOIN dbo.DON_VI_TINH d WITH(UPDLOCK,HOLDLOCK) ON d.ma_dvt=l.ma_dvt
   WHERE s.trang_thai=1 AND l.trang_thai=1 AND d.trang_thai=1 AND s.ngay_ap_dung_ton_dau<=@NgayLap;
  IF (SELECT COUNT(*) FROM @C)<>(SELECT COUNT(*) FROM @Dong)
   THROW 51005,N'Sản phẩm/loại/đơn vị không hoạt động hoặc ngày phiếu trước ngày tạo.',1;
  IF EXISTS(SELECT 1 FROM @C c JOIN dbo.SAN_PHAM s ON s.ma_sp=c.ma_sp WHERE c.so_luong>s.so_luong_ton) THROW 51006,N'Không đủ tồn kho.',1;
  IF EXISTS(SELECT 1 FROM @C WHERE gia<=0) THROW 51003,N'Đơn giá phải lớn hơn 0.',1;
  UPDATE @C SET tien=CONVERT(decimal(18,0),ROUND(so_luong*gia,0));
  DECLARE @Tong decimal(18,0)=(SELECT SUM(tien) FROM @C);
  INSERT dbo.PHIEU_BAN_HANG(ngay_lap,tong_tien,ma_kh) VALUES(@NgayLap,@Tong,@ma_kh);
  DECLARE @SoPhieu int=CONVERT(int,SCOPE_IDENTITY());
  INSERT dbo.CT_PHIEU_BAN(so_phieu,ma_sp,so_luong,don_gia_ban,thanh_tien)
   SELECT @SoPhieu,ma_sp,so_luong,gia,tien FROM @C;
  UPDATE s SET so_luong_ton=s.so_luong_ton-c.so_luong FROM dbo.SAN_PHAM s JOIN @C c ON c.ma_sp=s.ma_sp;
  COMMIT TRANSACTION;
  SELECT @SoPhieu AS SoPhieu,@Tong AS TongTien;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
END;
GO
CREATE PROCEDURE dbo.usp_LuuPhieuMua
 @ActorId int,@ma_ncc int,@NgayLap date,@Dong dbo.DongMua READONLY
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF dbo.fn_CoQuyen(@ActorId,2)=0 THROW 51001,N'Không có quyền.',1;
 IF @NgayLap IS NULL OR NOT EXISTS(SELECT 1 FROM @Dong) THROW 51002,N'Phiếu phải có ngày và ít nhất một dòng.',1;
 IF EXISTS(SELECT 1 FROM @Dong x WHERE so_luong<=0 OR x.don_gia_mua<=0) THROW 51003,N'Số lượng/đơn giá không hợp lệ.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  IF NOT EXISTS(SELECT 1 FROM dbo.NHA_CUNG_CAP WITH(UPDLOCK,HOLDLOCK) WHERE ma_ncc=@ma_ncc AND trang_thai=1)
   THROW 51004,N'Đối tác không hoạt động.',1;
  DECLARE @C TABLE(ma_sp int PRIMARY KEY,so_luong decimal(10,3),gia decimal(18,0),tien decimal(18,0));
  INSERT @C(ma_sp,so_luong,gia)
   SELECT x.ma_sp,x.so_luong,x.don_gia_mua
   FROM @Dong x JOIN dbo.SAN_PHAM s WITH(UPDLOCK,HOLDLOCK) ON s.ma_sp=x.ma_sp
   JOIN dbo.LOAI_SAN_PHAM l WITH(UPDLOCK,HOLDLOCK) ON l.ma_loai=s.ma_loai
   JOIN dbo.DON_VI_TINH d WITH(UPDLOCK,HOLDLOCK) ON d.ma_dvt=l.ma_dvt
   WHERE s.trang_thai=1 AND l.trang_thai=1 AND d.trang_thai=1 AND s.ngay_ap_dung_ton_dau<=@NgayLap;
  IF (SELECT COUNT(*) FROM @C)<>(SELECT COUNT(*) FROM @Dong)
   THROW 51005,N'Sản phẩm/loại/đơn vị không hoạt động hoặc ngày phiếu trước ngày tạo.',1;
  IF EXISTS(SELECT 1 FROM @C WHERE gia<=0) THROW 51003,N'Đơn giá phải lớn hơn 0.',1;
  UPDATE @C SET tien=CONVERT(decimal(18,0),ROUND(so_luong*gia,0));
  DECLARE @Tong decimal(18,0)=(SELECT SUM(tien) FROM @C);
  INSERT dbo.PHIEU_MUA_HANG(ngay_lap,tong_tien,ma_ncc) VALUES(@NgayLap,@Tong,@ma_ncc);
  DECLARE @SoPhieu int=CONVERT(int,SCOPE_IDENTITY());
  INSERT dbo.CT_PHIEU_MUA(so_phieu,ma_sp,so_luong,don_gia_mua,thanh_tien)
   SELECT @SoPhieu,ma_sp,so_luong,gia,tien FROM @C;
  UPDATE s SET so_luong_ton=s.so_luong_ton+c.so_luong,don_gia_mua=c.gia FROM dbo.SAN_PHAM s JOIN @C c ON c.ma_sp=s.ma_sp;
  COMMIT TRANSACTION;
  SELECT @SoPhieu AS SoPhieu,@Tong AS TongTien;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
END;
GO
CREATE PROCEDURE dbo.usp_DoiQuyDinh
 @ActorId int,@Loai varchar(20),@Ma int=NULL,@GiaTri decimal(20,2),@GiaTriCu decimal(20,2)=NULL
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF dbo.fn_CoQuyen(@ActorId,11)=0 THROW 51001,N'Không có quyền UC10.',1;
 IF @GiaTri IS NULL THROW 51003,N'Giá trị không được rỗng.',1;
 BEGIN TRY
  BEGIN TRANSACTION;
  DECLARE @HienHanh decimal(20,2),@DonViMoi int;
  IF @Loai='LOI_NHUAN'
  BEGIN
   IF @GiaTri<0 OR @GiaTri>999.99 THROW 51003,N'Tỷ lệ lợi nhuận ngoài miền kỹ thuật.',1;
   SELECT @HienHanh=ty_le_loi_nhuan FROM dbo.LOAI_SAN_PHAM WITH(UPDLOCK,HOLDLOCK) WHERE ma_loai=@Ma AND trang_thai=1;
  END
  ELSE IF @Loai='DON_VI'
  BEGIN
   IF @GiaTri<>FLOOR(@GiaTri) OR @GiaTri<1 OR @GiaTri>2147483647 THROW 51003,N'Mã đơn vị không hợp lệ.',1;
   SELECT @DonViMoi=ma_dvt FROM dbo.DON_VI_TINH WITH(UPDLOCK,HOLDLOCK) WHERE ma_dvt=CONVERT(int,@GiaTri) AND trang_thai=1;
   SELECT @HienHanh=ma_dvt FROM dbo.LOAI_SAN_PHAM WITH(UPDLOCK,HOLDLOCK) WHERE ma_loai=@Ma AND trang_thai=1;
  END
  ELSE IF @Loai='GIA_DV'
  BEGIN
   IF @GiaTri<0 OR @GiaTri<>FLOOR(@GiaTri) THROW 51003,N'Giá DV phải là số nguyên VNĐ không âm.',1;
   SELECT @HienHanh=don_gia_dv FROM dbo.LOAI_DICH_VU WITH(UPDLOCK,HOLDLOCK) WHERE ma_loai_dv=@Ma AND trang_thai=1;
  END
  ELSE IF @Loai='TRA_TRUOC'
  BEGIN
   IF @GiaTri<0 OR @GiaTri>100 THROW 51003,N'Tỷ lệ trả trước phải từ 0 đến 100.',1;
   SELECT @HienHanh=gia_tri_so FROM dbo.THAM_SO WITH(UPDLOCK,HOLDLOCK) WHERE ma_tham_so='TyLeTraTruocToiThieu';
  END
  ELSE THROW 51003,N'Loại quy định không hợp lệ.',1;

  IF @HienHanh IS NULL THROW 51008,N'Không tìm thấy đối tượng hoạt động/cấu hình.',1;
  IF @GiaTriCu IS NOT NULL AND @HienHanh<>@GiaTriCu
   THROW 51112,N'Quy định đã bị thay đổi bởi thao tác khác. Vui lòng tải lại trang trước khi lưu.',1;
  IF @HienHanh=@GiaTri
   THROW 51111,N'Giá trị mới trùng với giá trị hiện hành, không có thay đổi.',1;

  IF @Loai='LOI_NHUAN'
   UPDATE dbo.LOAI_SAN_PHAM SET ty_le_loi_nhuan=@GiaTri WHERE ma_loai=@Ma AND trang_thai=1;
  ELSE IF @Loai='DON_VI'
  BEGIN
   IF @DonViMoi IS NULL THROW 51007,N'Đơn vị mới không hoạt động.',1;
   UPDATE dbo.LOAI_SAN_PHAM SET ma_dvt=@DonViMoi WHERE ma_loai=@Ma AND trang_thai=1;
  END
  ELSE IF @Loai='GIA_DV'
   UPDATE dbo.LOAI_DICH_VU SET don_gia_dv=@GiaTri WHERE ma_loai_dv=@Ma AND trang_thai=1;
  ELSE
   UPDATE dbo.THAM_SO SET gia_tri_so=@GiaTri WHERE ma_tham_so='TyLeTraTruocToiThieu';
  COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
END;
GO
-- Q04: no conversion workflow in current scope. Same-value update is a no-op.
CREATE TRIGGER dbo.trg_Loai_ChanDoiDonVi ON dbo.LOAI_SAN_PHAM AFTER UPDATE AS
BEGIN
 SET NOCOUNT ON;
 IF EXISTS(SELECT 1 FROM inserted i JOIN deleted d ON d.ma_loai=i.ma_loai
  JOIN dbo.SAN_PHAM s WITH(UPDLOCK,HOLDLOCK) ON s.ma_loai=i.ma_loai
  WHERE i.ma_dvt<>d.ma_dvt AND (s.so_luong_ton<>0 OR s.so_luong_ton_ban_dau<>0
   OR EXISTS(SELECT 1 FROM dbo.CT_PHIEU_MUA c WHERE c.ma_sp=s.ma_sp)
   OR EXISTS(SELECT 1 FROM dbo.CT_PHIEU_BAN c WHERE c.ma_sp=s.ma_sp)))
 THROW 51009,N'Loại đã có tồn ban đầu/tồn hiện tại/chứng từ: không thể đổi đơn vị.',1;
END;
GO
CREATE TRIGGER dbo.trg_SanPham_BaoVeMocTon ON dbo.SAN_PHAM AFTER UPDATE AS
BEGIN
 SET NOCOUNT ON;
 IF EXISTS(SELECT 1 FROM inserted i JOIN deleted d ON d.ma_sp=i.ma_sp
 WHERE i.so_luong_ton_ban_dau<>d.so_luong_ton_ban_dau OR i.ngay_ap_dung_ton_dau<>d.ngay_ap_dung_ton_dau)
 THROW 51010,N'Tồn ban đầu và ngày tạo chỉ thiết lập một lần.',1;
 IF EXISTS(SELECT 1 FROM inserted i JOIN deleted d ON d.ma_sp=i.ma_sp
 WHERE i.ma_loai<>d.ma_loai AND (d.so_luong_ton_ban_dau<>0 OR d.so_luong_ton<>0
 OR EXISTS(SELECT 1 FROM dbo.CT_PHIEU_MUA c WHERE c.ma_sp=i.ma_sp)
 OR EXISTS(SELECT 1 FROM dbo.CT_PHIEU_BAN c WHERE c.ma_sp=i.ma_sp)))
 THROW 51011,N'Sản phẩm đã có tồn/lịch sử: không đổi loại.',1;
END;
GO
CREATE TRIGGER dbo.trg_DON_VI_TINH_KhongXoaVatLy ON dbo.DON_VI_TINH INSTEAD OF DELETE AS
BEGIN
 THROW 51012,N'Danh mục chỉ được ngừng sử dụng, không xóa vật lý.',1;
END;
GO
CREATE TRIGGER dbo.trg_LOAI_SAN_PHAM_KhongXoaVatLy ON dbo.LOAI_SAN_PHAM INSTEAD OF DELETE AS
BEGIN
 THROW 51012,N'Danh mục chỉ được ngừng sử dụng, không xóa vật lý.',1;
END;
GO
CREATE TRIGGER dbo.trg_SAN_PHAM_KhongXoaVatLy ON dbo.SAN_PHAM INSTEAD OF DELETE AS
BEGIN
 THROW 51012,N'Danh mục chỉ được ngừng sử dụng, không xóa vật lý.',1;
END;
GO
CREATE TRIGGER dbo.trg_KHACH_HANG_KhongXoaVatLy ON dbo.KHACH_HANG INSTEAD OF DELETE AS
BEGIN
 THROW 51012,N'Danh mục chỉ được ngừng sử dụng, không xóa vật lý.',1;
END;
GO
CREATE TRIGGER dbo.trg_NHA_CUNG_CAP_KhongXoaVatLy ON dbo.NHA_CUNG_CAP INSTEAD OF DELETE AS
BEGIN
 THROW 51012,N'Danh mục chỉ được ngừng sử dụng, không xóa vật lý.',1;
END;
GO
CREATE TRIGGER dbo.trg_LOAI_DICH_VU_KhongXoaVatLy ON dbo.LOAI_DICH_VU INSTEAD OF DELETE AS
BEGIN
 THROW 51012,N'Danh mục chỉ được ngừng sử dụng, không xóa vật lý.',1;
END;
GO
