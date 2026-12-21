-- ============================================================================
-- Script kiểm chứng toàn vẹn dữ liệu & trigger/ràng buộc SQL lõi (SE104-Nhom28)
-- Phần 1: Đối soát dữ liệu (read-only, báo lỗi nếu bất kỳ số lỗi nào > 0)
-- Phần 2: Kiểm thử các mã lỗi trigger/SP (bọc TRANSACTION + ROLLBACK an toàn)
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT OFF;

PRINT N'=== PHẦN 1: ĐỐI SOÁT TOÀN VẸN DỮ LIỆU ===';
SELECT @@VERSION AS SqlVersion;
SELECT
    (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped = 0) AS tables_count,
    (SELECT COUNT(*) FROM sys.procedures) AS procs_count,
    (SELECT COUNT(*) FROM dbo.PHAN_QUYEN) AS grants_count,
    (SELECT COUNT(*) FROM dbo.SAN_PHAM) AS products_count,
    (SELECT COUNT(*) FROM dbo.YEU_CAU_LAP_PHIEU) AS dedup_requests;

DECLARE @stock_errors int = 0, @mua_errors int = 0, @ban_errors int = 0, @dv_errors int = 0;
DECLARE @stDone nvarchar(20) = N'Ho' + NCHAR(224) + N'n th' + NCHAR(224) + N'nh';
DECLARE @stPending nvarchar(20) = N'Ch' + NCHAR(432) + N'a giao';

SELECT @stock_errors = COUNT(*)
FROM dbo.SAN_PHAM s
WHERE s.so_luong_ton <> s.so_luong_ton_ban_dau
    + ISNULL((SELECT SUM(so_luong) FROM dbo.CT_PHIEU_MUA WHERE ma_sp = s.ma_sp), 0)
    - ISNULL((SELECT SUM(so_luong) FROM dbo.CT_PHIEU_BAN WHERE ma_sp = s.ma_sp), 0);
SELECT @stock_errors AS stock_errors;

SELECT COUNT(*) AS MUA_count,
       COUNT(CASE WHEN d.total IS NULL OR p.tong_tien <> d.total THEN 1 END) AS MUA_errors
FROM dbo.PHIEU_MUA_HANG p
CROSS APPLY (SELECT SUM(thanh_tien) AS total FROM dbo.CT_PHIEU_MUA WHERE so_phieu = p.so_phieu) d;
SELECT @mua_errors = COUNT(CASE WHEN d.total IS NULL OR p.tong_tien <> d.total THEN 1 END)
FROM dbo.PHIEU_MUA_HANG p
CROSS APPLY (SELECT SUM(thanh_tien) AS total FROM dbo.CT_PHIEU_MUA WHERE so_phieu = p.so_phieu) d;

SELECT COUNT(*) AS BAN_count,
       COUNT(CASE WHEN d.total IS NULL OR p.tong_tien <> d.total THEN 1 END) AS BAN_errors
FROM dbo.PHIEU_BAN_HANG p
CROSS APPLY (SELECT SUM(thanh_tien) AS total FROM dbo.CT_PHIEU_BAN WHERE so_phieu = p.so_phieu) d;
SELECT @ban_errors = COUNT(CASE WHEN d.total IS NULL OR p.tong_tien <> d.total THEN 1 END)
FROM dbo.PHIEU_BAN_HANG p
CROSS APPLY (SELECT SUM(thanh_tien) AS total FROM dbo.CT_PHIEU_BAN WHERE so_phieu = p.so_phieu) d;

SELECT COUNT(*) AS DICH_VU_count,
       COUNT(CASE WHEN d.total IS NULL OR p.tong_tien <> d.total
                    OR p.tong_tra_truoc <> d.paid
                    OR p.tong_con_lai <> d.due
                    OR (p.tinh_trang = @stDone AND d.pending > 0)
                    OR (p.tinh_trang <> @stDone AND d.pending = 0)
                  THEN 1 END) AS DICH_VU_errors
FROM dbo.PHIEU_DICH_VU p
CROSS APPLY (
    SELECT SUM(thanh_tien) AS total,
           SUM(tra_truoc) AS paid,
           SUM(con_lai) AS due,
           SUM(CASE WHEN tinh_trang = @stPending THEN 1 ELSE 0 END) AS pending
    FROM dbo.CT_PHIEU_DICH_VU
    WHERE so_phieu = p.so_phieu
) d;
SELECT @dv_errors = COUNT(CASE WHEN d.total IS NULL OR p.tong_tien <> d.total
                                OR p.tong_tra_truoc <> d.paid
                                OR p.tong_con_lai <> d.due
                                OR (p.tinh_trang = @stDone AND d.pending > 0)
                                OR (p.tinh_trang <> @stDone AND d.pending = 0)
                              THEN 1 END)
FROM dbo.PHIEU_DICH_VU p
CROSS APPLY (
    SELECT SUM(thanh_tien) AS total,
           SUM(tra_truoc) AS paid,
           SUM(con_lai) AS due,
           SUM(CASE WHEN tinh_trang = @stPending THEN 1 ELSE 0 END) AS pending
    FROM dbo.CT_PHIEU_DICH_VU
    WHERE so_phieu = p.so_phieu
) d;

PRINT N'=== PHẦN 2: KIỂM THỬ TRIGGER & RÀNG BUỘC SQL (ROLLBACK AN TOÀN) ===';
DECLARE @pass int = 0, @fail int = 0;
DECLARE @integrity_errors int = @stock_errors + @mua_errors + @ban_errors + @dv_errors;
IF @integrity_errors > 0
BEGIN
    SET @fail += @integrity_errors;
    PRINT N'FAIL [TOAN_VEN] Phát hiện sai lệch đối soát dữ liệu: ' + CAST(@integrity_errors AS nvarchar(20));
END;

-- 2.1 Trigger 51012: cấm xóa vật lý 6 bảng danh mục (kiểm tra bản ghi tồn tại trước khi DELETE)
DECLARE @tbls TABLE (id int IDENTITY(1,1), name sysname, pk sysname);
INSERT @tbls VALUES
    (N'DON_VI_TINH', N'ma_dvt'),
    (N'LOAI_SAN_PHAM', N'ma_loai'),
    (N'SAN_PHAM', N'ma_sp'),
    (N'KHACH_HANG', N'ma_kh'),
    (N'NHA_CUNG_CAP', N'ma_ncc'),
    (N'LOAI_DICH_VU', N'ma_loai_dv');

DECLARE @i int = 1, @tname sysname, @pk sysname, @sql nvarchar(400), @exists int;
WHILE @i <= 6
BEGIN
    SELECT @tname = name, @pk = pk FROM @tbls WHERE id = @i;
    SET @exists = 0;
    SET @sql = N'SELECT @c = COUNT(*) FROM dbo.' + QUOTENAME(@tname) + N' WHERE ' + QUOTENAME(@pk) + N' = 1;';
    EXEC sp_executesql @sql, N'@c int OUTPUT', @c = @exists OUTPUT;
    IF @exists = 0
    BEGIN
        SET @fail += 1;
        PRINT N'FAIL [51012] Không có bản ghi ID=1 trên ' + @tname + N' để kiểm trigger DELETE';
    END
    ELSE
    BEGIN
        SET @sql = N'DELETE FROM dbo.' + QUOTENAME(@tname) + N' WHERE ' + QUOTENAME(@pk) + N' = 1;';
        BEGIN TRY
            BEGIN TRANSACTION;
            EXEC sp_executesql @sql;
            IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
            SET @fail += 1;
            PRINT N'FAIL [51012] Cho phép DELETE trên ' + @tname;
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
            IF ERROR_NUMBER() = 51012
            BEGIN SET @pass += 1; PRINT N'PASS [51012] Chặn DELETE vật lý trên ' + @tname; END
            ELSE
            BEGIN SET @fail += 1; PRINT N'FAIL [51012] Sai mã lỗi trên ' + @tname + N': ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
        END CATCH;
    END;
    SET @i += 1;
END;

-- 2.2a Trigger 51010: cấm sửa so_luong_ton_ban_dau
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.SAN_PHAM SET so_luong_ton_ban_dau = so_luong_ton_ban_dau + 1 WHERE ma_sp = 1;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [51010] Cho phép sửa so_luong_ton_ban_dau';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 51010
    BEGIN SET @pass += 1; PRINT N'PASS [51010] Chặn sửa so_luong_ton_ban_dau'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [51010] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

-- 2.2b Trigger 51010: cấm sửa ngay_ap_dung_ton_dau
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.SAN_PHAM SET ngay_ap_dung_ton_dau = DATEADD(day, 1, ngay_ap_dung_ton_dau) WHERE ma_sp = 1;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [51010] Cho phép sửa ngay_ap_dung_ton_dau';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 51010
    BEGIN SET @pass += 1; PRINT N'PASS [51010] Chặn sửa ngay_ap_dung_ton_dau'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [51010-date] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

-- 2.3 Trigger 51011: cấm đổi ma_loai của SP đã có tồn/lịch sử
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @other_loai int = (SELECT TOP(1) ma_loai FROM dbo.LOAI_SAN_PHAM WHERE ma_loai <> (SELECT ma_loai FROM dbo.SAN_PHAM WHERE ma_sp = 1));
    UPDATE dbo.SAN_PHAM SET ma_loai = @other_loai WHERE ma_sp = 1;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [51011] Cho phép đổi ma_loai của SP có lịch sử';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 51011
    BEGIN SET @pass += 1; PRINT N'PASS [51011] Chặn đổi ma_loai của SP có lịch sử'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [51011] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

-- 2.4 Trigger 51009: cấm đổi ma_dvt của loại đã có lịch sử
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @other_dvt int = (SELECT TOP(1) ma_dvt FROM dbo.DON_VI_TINH WHERE ma_dvt <> (SELECT ma_dvt FROM dbo.LOAI_SAN_PHAM WHERE ma_loai = 1));
    UPDATE dbo.LOAI_SAN_PHAM SET ma_dvt = @other_dvt WHERE ma_loai = 1;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [51009] Cho phép đổi ma_dvt của loại có lịch sử';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 51009
    BEGIN SET @pass += 1; PRINT N'PASS [51009] Chặn đổi ma_dvt của loại có lịch sử'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [51009] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

-- 2.5 SP 51005: chặn lập phiếu bán trước ngay_ap_dung_ton_dau (bọc transaction rollback an toàn)
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @dongBan dbo.DongBan;
    INSERT @dongBan VALUES (1, 1);
    DECLARE @beforeDate date = DATEADD(day, -1, (SELECT ngay_ap_dung_ton_dau FROM dbo.SAN_PHAM WHERE ma_sp = 1));
    DECLARE @mgr int = (SELECT TOP(1) ma_nguoi_dung FROM dbo.NGUOI_DUNG WHERE ten_dang_nhap = 'quanly');
    EXEC dbo.usp_LuuPhieuBan @mgr, 1, @beforeDate, @dongBan;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [51005] Cho phép bán trước ngay_ap_dung_ton_dau';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 51005
    BEGIN SET @pass += 1; PRINT N'PASS [51005] Chặn lập phiếu trước ngày tạo mốc tồn'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [51005] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

-- 2.6 SP 50009: kiểm chứng trực tiếp mã động 50009 khi tiền cọc < mức tối thiểu (dùng biến @today)
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @today date = CAST(GETDATE() AS date);
    DECLARE @dongDv dbo.DongDichVuType;
    INSERT @dongDv VALUES (1, 1, 1, 0, 1, @today);
    DECLARE @soPhieuOut int;
    DECLARE @sales int = (SELECT TOP(1) ma_nguoi_dung FROM dbo.NGUOI_DUNG WHERE ten_dang_nhap = 'nvban');
    EXEC dbo.sp_LapPhieuDichVu @sales, 1, @today, @dongDv, @soPhieuOut OUTPUT;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [50009] Cho phép lập phiếu dịch vụ dưới mức cọc tối thiểu';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 50009
    BEGIN SET @pass += 1; PRINT N'PASS [50009] Ném đúng mã động 50009: ' + ERROR_MESSAGE(); END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [50009] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

-- 2.7 SP 50013: kiểm chứng trực tiếp mã SQL 50013 khi xác nhận giao dòng đã giao
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @today50013 date = CAST(GETDATE() AS date);
    DECLARE @dvPrice decimal(18,2) = (SELECT don_gia_dv FROM dbo.LOAI_DICH_VU WHERE ma_loai_dv = 1);
    DECLARE @dongDvDone dbo.DongDichVuType;
    INSERT @dongDvDone VALUES (1, 1, 1, 0, @dvPrice, @today50013);
    DECLARE @pDone int;
    DECLARE @sales2 int = (SELECT TOP(1) ma_nguoi_dung FROM dbo.NGUOI_DUNG WHERE ten_dang_nhap = 'nvban');
    DECLARE @afterFirstDelivery bit = 0;
    EXEC dbo.sp_LapPhieuDichVu @sales2, 1, @today50013, @dongDvDone, @pDone OUTPUT;
    -- Phiếu đã cọc đủ (@con_lai = 0), nên lần giao 1 với @tien_thu = 0 phải thành công
    EXEC dbo.sp_XacNhanGiaoDong @sales2, @pDone, 1, 0;
    SET @afterFirstDelivery = 1;
    -- Lần giao 2 phải bị chặn bằng mã 50013
    EXEC dbo.sp_XacNhanGiaoDong @sales2, @pDone, 1, 0;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [50013] Cho phép xác nhận giao lần hai';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF @afterFirstDelivery = 1 AND ERROR_NUMBER() = 50013
    BEGIN SET @pass += 1; PRINT N'PASS [50013] Chặn xác nhận giao lần hai trực tiếp ở SQL'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [50013] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)) + N' (afterFirst=' + CAST(@afterFirstDelivery AS nvarchar(5)) + N')'; END
END CATCH;

-- 2.8 SP 50017: chặn chuyển nhóm tài khoản Admin hoạt động cuối cùng (bọc transaction rollback an toàn)
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @adm int = (SELECT TOP(1) ma_nguoi_dung FROM dbo.NGUOI_DUNG WHERE ten_dang_nhap = 'admin');
    DECLARE @nonAdmGrp int = (SELECT TOP(1) n.ma_nhom FROM dbo.NHOM_NGUOI_DUNG n WHERE NOT EXISTS (SELECT 1 FROM dbo.PHAN_QUYEN pq WHERE pq.ma_nhom = n.ma_nhom AND pq.ma_quyen = 1));
    EXEC dbo.sp_SuaTaiKhoan @adm, @adm, N'Quản trị viên', @nonAdmGrp, NULL;
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @fail += 1; PRINT N'FAIL [50017] Cho phép chuyển nhóm Admin cuối cùng';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() = 50017
    BEGIN SET @pass += 1; PRINT N'PASS [50017] Chặn chuyển nhóm Admin hoạt động cuối cùng'; END
    ELSE
    BEGIN SET @fail += 1; PRINT N'FAIL [50017] Nhận mã ' + CAST(ERROR_NUMBER() AS nvarchar(20)); END
END CATCH;

SELECT @pass AS sql_trigger_pass, @fail AS sql_trigger_fail, @integrity_errors AS integrity_errors;
IF @fail > 0 THROW 59999, N'Có ca kiểm thử SQL trigger/đối soát thất bại.', 1;
GO
