
/* ---------------------------------------------------------------------
   4. KIỂU BẢNG DÙNG ĐỂ TRUYỀN DANH SÁCH VÀO THỦ TỤC
   --------------------------------------------------------------------- */
IF TYPE_ID(N'dbo.DongDichVuType') IS NULL
    CREATE TYPE dbo.DongDichVuType AS TABLE (
        stt            int NOT NULL PRIMARY KEY,
        ma_loai_dv     int NOT NULL,
        so_luong       int NOT NULL,
        chi_phi_rieng  decimal(18,0) NOT NULL DEFAULT (0),
        tra_truoc      decimal(18,0) NOT NULL,
        ngay_giao      date NOT NULL
    );

GO

IF TYPE_ID(N'dbo.DanhSachQuyenType') IS NULL
    CREATE TYPE dbo.DanhSachQuyenType AS TABLE (
        ma_quyen int NOT NULL PRIMARY KEY
    );

GO
CREATE OR ALTER FUNCTION dbo.fn_CoQuyen (@ma_nguoi_dung int, @ma_quyen int)
RETURNS bit
AS
BEGIN
    RETURN CASE WHEN EXISTS (
                    SELECT 1
                    FROM dbo.NGUOI_DUNG u
                    JOIN dbo.PHAN_QUYEN pq ON pq.ma_nhom = u.ma_nhom
                    WHERE u.ma_nguoi_dung = @ma_nguoi_dung
                      AND u.trang_thai = 1
                      AND pq.ma_quyen = @ma_quyen)
                THEN CAST(1 AS bit) ELSE CAST(0 AS bit) END;
END
GO

-- UC09: lấy thông tin để ứng dụng tự kiểm tra băm mật khẩu và trang_thai.
-- Ứng dụng phải từ chối nếu không có dòng nào, sai mật khẩu hoặc trang_thai = 0.
CREATE OR ALTER PROCEDURE dbo.sp_LayNguoiDungDeDangNhap
    @ten_dang_nhap varchar(50)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT ma_nguoi_dung, ten_dang_nhap, mat_khau, ho_ten, trang_thai, ma_nhom
    FROM dbo.NGUOI_DUNG
    WHERE ten_dang_nhap = @ten_dang_nhap;
END
GO

-- UC09/UI02: danh sách quyền của nhóm để dựng menu theo vai trò
CREATE OR ALTER PROCEDURE dbo.sp_LayQuyenCuaNhom
    @ma_nhom int
AS
BEGIN
    SET NOCOUNT ON;
    SELECT q.ma_quyen, q.ten_quyen
    FROM dbo.PHAN_QUYEN p
    JOIN dbo.QUYEN q ON q.ma_quyen = p.ma_quyen
    WHERE p.ma_nhom = @ma_nhom
    ORDER BY q.ma_quyen;
END
GO

-- UC03: lập phiếu dịch vụ (QĐ3). @ngay_lap = NULL nghĩa là hôm nay.
-- Giao diện không cho người dùng sửa ngày lập; tham số này chỉ để kiểm thử.
CREATE OR ALTER PROCEDURE dbo.sp_LapPhieuDichVu
    @ma_nguoi_dung int,
    @ma_kh         int,
    @ngay_lap      date,
    @dong          dbo.DongDichVuType READONLY,
    @so_phieu      int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @so_phieu = NULL;
    SET @ngay_lap = ISNULL(@ngay_lap, CAST(GETDATE() AS date));

    DECLARE @ty_le decimal(5,2), @tt decimal(18,0), @min_tra bigint, @msg nvarchar(400);

    BEGIN TRY
        IF dbo.fn_CoQuyen(@ma_nguoi_dung, 4) = 0
            THROW 50011, N'Bạn không có quyền lập phiếu dịch vụ.', 1;
        IF NOT EXISTS (SELECT 1 FROM @dong)
            THROW 50002, N'Phiếu dịch vụ phải có ít nhất 01 dòng dịch vụ.', 1;

        BEGIN TRANSACTION;

        -- Kiểm tra lại danh mục còn hoạt động tại thời điểm lưu
        IF NOT EXISTS (SELECT 1 FROM dbo.KHACH_HANG WITH (HOLDLOCK) WHERE ma_kh = @ma_kh AND trang_thai = 1)
            THROW 50001, N'Khách hàng không tồn tại hoặc đã ngừng sử dụng.', 1;

        -- Đọc tỷ lệ và giữ khóa đến hết giao dịch: Quản lý không đổi được giữa chừng
        SELECT @ty_le = gia_tri_so FROM dbo.THAM_SO WITH (HOLDLOCK) WHERE ma_tham_so = 'TyLeTraTruocToiThieu';
        IF @ty_le IS NULL
            THROW 50003, N'Chưa cấu hình tỷ lệ trả trước tối thiểu (THAM_SO).', 1;
        IF @ty_le < 0 OR @ty_le > 100
            THROW 50004, N'Tỷ lệ trả trước tối thiểu trong THAM_SO phải nằm từ 0 đến 100.', 1;

        SELECT d.stt, d.ma_loai_dv, d.so_luong, d.chi_phi_rieng, d.tra_truoc, d.ngay_giao,
               l.don_gia_dv, l.trang_thai AS loai_trang_thai
        INTO #dong
        FROM @dong AS d
        LEFT JOIN dbo.LOAI_DICH_VU AS l WITH (HOLDLOCK) ON l.ma_loai_dv = d.ma_loai_dv;

        IF EXISTS (SELECT 1 FROM #dong WHERE don_gia_dv IS NULL OR loai_trang_thai = 0)
            THROW 50005, N'Loại dịch vụ không tồn tại hoặc đã ngừng sử dụng.', 1;
        IF EXISTS (SELECT 1 FROM #dong WHERE so_luong < 1)
            THROW 50006, N'Số lượng của mỗi dòng phải từ 1 trở lên.', 1;
        IF EXISTS (SELECT 1 FROM #dong WHERE chi_phi_rieng < 0)
            THROW 50007, N'Chi phí riêng không được âm.', 1;
        IF EXISTS (SELECT 1 FROM #dong WHERE ngay_giao < @ngay_lap)
            THROW 50008, N'Ngày giao không được nhỏ hơn ngày lập phiếu.', 1;

        SELECT *,
               don_gia_dv + chi_phi_rieng                  AS don_gia_tinh,
               so_luong * (don_gia_dv + chi_phi_rieng)     AS thanh_tien
        INTO #dong2
        FROM #dong;

        IF EXISTS (SELECT 1 FROM #dong2 WHERE tra_truoc < 0 OR tra_truoc > thanh_tien)
            THROW 50010, N'Tiền trả trước không được âm hoặc vượt thành tiền của dòng.', 1;

        -- So sánh không làm tròn: tra_truoc * 100 >= thanh_tien * ty_le
        SELECT TOP (1) @tt = thanh_tien
        FROM #dong2
        WHERE tra_truoc * 100 < thanh_tien * @ty_le
        ORDER BY stt;
        IF @@ROWCOUNT > 0
        BEGIN
            SET @min_tra = CAST(CEILING(@tt * @ty_le / 100.0) AS bigint);
            SET @msg = CONCAT(N'Tiền trả trước tối thiểu của dòng là ', @min_tra,
                              N' (', @ty_le, N'%% của thành tiền ', CAST(@tt AS bigint), N').');
            THROW 50009, @msg, 1;
        END

        INSERT dbo.PHIEU_DICH_VU (ngay_lap, ma_kh, tong_tien, tong_tra_truoc, tong_con_lai, tinh_trang)
        SELECT @ngay_lap, @ma_kh, SUM(thanh_tien), SUM(tra_truoc), SUM(thanh_tien - tra_truoc), N'Chưa hoàn thành'
        FROM #dong2;
        SET @so_phieu = SCOPE_IDENTITY();

        INSERT dbo.CT_PHIEU_DICH_VU
            (so_phieu, stt, ma_loai_dv, so_luong, ngay_giao, don_gia_dv, chi_phi_rieng,
             don_gia_tinh, thanh_tien, tra_truoc, con_lai, tinh_trang)
        SELECT @so_phieu, stt, ma_loai_dv, so_luong, ngay_giao, don_gia_dv, chi_phi_rieng,
               don_gia_tinh, thanh_tien, tra_truoc, thanh_tien - tra_truoc, N'Chưa giao'
        FROM #dong2;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @so_phieu = NULL;
        THROW;
    END CATCH
END
GO

-- UC04 luồng A2: xác nhận giao một dòng (QĐ4). Theo giả định Q03 phương án A.
CREATE OR ALTER PROCEDURE dbo.sp_XacNhanGiaoDong
    @ma_nguoi_dung int,
    @so_phieu      int,
    @stt           int,
    @tien_thu      decimal(18,0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @tinh_trang nvarchar(20), @con_lai decimal(18,0), @khoa_phieu int;

    BEGIN TRY
        IF dbo.fn_CoQuyen(@ma_nguoi_dung, 6) = 0
            THROW 50011, N'Bạn không có quyền xác nhận giao dịch vụ.', 1;

        BEGIN TRANSACTION;

        SELECT @khoa_phieu=so_phieu FROM dbo.PHIEU_DICH_VU WITH (UPDLOCK,HOLDLOCK)
        WHERE so_phieu=@so_phieu;

        -- Khóa dòng: hai lần bấm hoặc hai người cùng bấm chỉ một lần thành công
        SELECT @tinh_trang = tinh_trang, @con_lai = con_lai
        FROM dbo.CT_PHIEU_DICH_VU WITH (UPDLOCK, HOLDLOCK)
        WHERE so_phieu = @so_phieu AND stt = @stt;
        IF @@ROWCOUNT = 0
            THROW 50012, N'Không tìm thấy dòng dịch vụ.', 1;
        IF @tinh_trang <> N'Chưa giao'
            THROW 50013, N'Dòng dịch vụ này đã được giao, không thể xác nhận lại.', 1;

        IF @tien_thu IS NULL OR @tien_thu <> @con_lai
            THROW 51101, N'Số tiền thu khi giao phải bằng đúng số tiền còn lại.', 1;

        UPDATE dbo.CT_PHIEU_DICH_VU
        SET tra_truoc = thanh_tien,
            con_lai   = 0,
            tinh_trang = N'Đã giao'
        WHERE so_phieu = @so_phieu AND stt = @stt AND tinh_trang = N'Chưa giao';
        IF @@ROWCOUNT <> 1
            THROW 50014, N'Cập nhật dòng dịch vụ thất bại.', 1;

        -- Đồng bộ các cột tổng và tình trạng phiếu (QĐ4, Q05)
        UPDATE p
        SET tong_tien      = x.tong_tien,
            tong_tra_truoc = x.tong_tra_truoc,
            tong_con_lai   = x.tong_con_lai,
            tinh_trang     = CASE WHEN x.so_chua_giao = 0 THEN N'Hoàn thành' ELSE N'Chưa hoàn thành' END
        FROM dbo.PHIEU_DICH_VU AS p
        CROSS APPLY (
            SELECT SUM(thanh_tien) AS tong_tien,
                   SUM(tra_truoc)  AS tong_tra_truoc,
                   SUM(con_lai)    AS tong_con_lai,
                   SUM(CASE WHEN tinh_trang = N'Chưa giao' THEN 1 ELSE 0 END) AS so_chua_giao
            FROM dbo.CT_PHIEU_DICH_VU
            WHERE so_phieu = p.so_phieu
        ) AS x
        WHERE p.so_phieu = @so_phieu;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- UC10: đổi tỷ lệ trả trước tối thiểu. Chỉ ảnh hưởng phiếu lập sau đó.
CREATE OR ALTER PROCEDURE dbo.sp_DoiTyLeTraTruoc
    @ma_nguoi_dung int,
    @gia_tri       decimal(5,2)
AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_CoQuyen(@ma_nguoi_dung, 11) = 0
        THROW 50011, N'Bạn không có quyền thay đổi quy định.', 1;
    IF @gia_tri IS NULL OR @gia_tri < 0 OR @gia_tri > 100
        THROW 50021, N'Tỷ lệ trả trước tối thiểu phải nằm từ 0 đến 100.', 1;

    UPDATE dbo.THAM_SO SET gia_tri_so = @gia_tri WHERE ma_tham_so = 'TyLeTraTruocToiThieu';
    IF @@ROWCOUNT = 0
        THROW 50003, N'Chưa cấu hình tỷ lệ trả trước tối thiểu (THAM_SO).', 1;
END
GO

-- UC07: khóa (@khoa = 1) hoặc mở khóa (@khoa = 0). Hộp thoại xác nhận nằm ở giao diện.
CREATE OR ALTER PROCEDURE dbo.sp_KhoaMoKhoaTaiKhoan
    @ma_nguoi_thuc_hien int,
    @ma_nguoi_dung      int,
    @khoa               bit
AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_CoQuyen(@ma_nguoi_thuc_hien, 1) = 0
        THROW 50011, N'Bạn không có quyền quản lý tài khoản.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.NGUOI_DUNG WHERE ma_nguoi_dung = @ma_nguoi_dung)
        THROW 50015, N'Tài khoản không tồn tại.', 1;
    IF @khoa = 1 AND @ma_nguoi_thuc_hien = @ma_nguoi_dung
        THROW 50016, N'Không thể tự khóa tài khoản đang đăng nhập.', 1;

    UPDATE dbo.NGUOI_DUNG
    SET trang_thai = CASE WHEN @khoa = 1 THEN 0 ELSE 1 END
    WHERE ma_nguoi_dung = @ma_nguoi_dung;
END
GO

-- UC07: sửa thông tin tài khoản, chặn chuyển nhóm tài khoản quản trị hệ thống hoạt động cuối cùng.
CREATE OR ALTER PROCEDURE dbo.sp_SuaTaiKhoan
    @ma_nguoi_thuc_hien int,
    @ma_nguoi_dung      int,
    @ho_ten             nvarchar(100),
    @ma_nhom_moi        int,
    @mat_khau_bam_moi   nvarchar(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ho_ten = LTRIM(RTRIM(@ho_ten));

    BEGIN TRY
        IF dbo.fn_CoQuyen(@ma_nguoi_thuc_hien, 1) = 0
            THROW 50011, N'Bạn không có quyền quản lý tài khoản.', 1;
        IF @ho_ten IS NULL OR @ho_ten = N''
            THROW 50025, N'Họ tên không được để trống.', 1;

        BEGIN TRANSACTION;

        DECLARE @ma_nhom_cu int, @trang_thai bit;
        SELECT @ma_nhom_cu = ma_nhom, @trang_thai = trang_thai
        FROM dbo.NGUOI_DUNG WITH (UPDLOCK, HOLDLOCK)
        WHERE ma_nguoi_dung = @ma_nguoi_dung;

        IF @@ROWCOUNT = 0
            THROW 50015, N'Tài khoản không tồn tại.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.NHOM_NGUOI_DUNG WITH (HOLDLOCK) WHERE ma_nhom = @ma_nhom_moi)
            THROW 50020, N'Nhóm không tồn tại.', 1;

        -- Chặn chuyển nhóm nếu đây là tài khoản quản trị hệ thống đang hoạt động cuối cùng
        IF @trang_thai = 1
           AND EXISTS (SELECT 1 FROM dbo.PHAN_QUYEN WHERE ma_nhom = @ma_nhom_cu AND ma_quyen = 1)
           AND NOT EXISTS (SELECT 1 FROM dbo.PHAN_QUYEN WHERE ma_nhom = @ma_nhom_moi AND ma_quyen = 1)
        BEGIN
            IF NOT EXISTS (
                SELECT 1
                FROM dbo.NGUOI_DUNG u WITH (HOLDLOCK)
                JOIN dbo.PHAN_QUYEN pq ON pq.ma_nhom = u.ma_nhom
                WHERE u.ma_nguoi_dung <> @ma_nguoi_dung
                  AND u.trang_thai = 1
                  AND pq.ma_quyen = 1
            )
                THROW 50017, N'Không thể chuyển nhóm cho tài khoản quản trị hệ thống đang hoạt động cuối cùng.', 1;
        END

        UPDATE dbo.NGUOI_DUNG
        SET ho_ten   = @ho_ten,
            ma_nhom  = @ma_nhom_moi,
            mat_khau = ISNULL(@mat_khau_bam_moi, mat_khau)
        WHERE ma_nguoi_dung = @ma_nguoi_dung;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- UC08: thêm nhóm, bắt buộc có ít nhất 1 quyền (DB không tự ép được điều này)
CREATE OR ALTER PROCEDURE dbo.sp_ThemNhom
    @ma_nguoi_dung int,
    @ten_nhom      nvarchar(50),
    @ds_quyen      dbo.DanhSachQuyenType READONLY,
    @ma_nhom       int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ma_nhom = NULL;
    SET @ten_nhom = LTRIM(RTRIM(@ten_nhom));

    BEGIN TRY
        IF dbo.fn_CoQuyen(@ma_nguoi_dung, 1) = 0
            THROW 50011, N'Bạn không có quyền quản lý nhóm người dùng.', 1;
        IF @ten_nhom IS NULL OR @ten_nhom = N''
            THROW 50023, N'Tên nhóm không được để trống.', 1;
        IF NOT EXISTS (SELECT 1 FROM @ds_quyen)
            THROW 50019, N'Nhóm phải được cấp ít nhất 01 quyền.', 1;
        IF EXISTS (SELECT 1 FROM @ds_quyen AS q WHERE NOT EXISTS (SELECT 1 FROM dbo.QUYEN AS r WHERE r.ma_quyen = q.ma_quyen))
            THROW 50024, N'Danh sách có mã quyền không tồn tại.', 1;

        BEGIN TRANSACTION;

        IF EXISTS (SELECT 1 FROM dbo.NHOM_NGUOI_DUNG WITH (UPDLOCK, HOLDLOCK) WHERE ten_nhom = @ten_nhom)
            THROW 50022, N'Tên nhóm đã tồn tại.', 1;

        INSERT dbo.NHOM_NGUOI_DUNG (ten_nhom) VALUES (@ten_nhom);
        SET @ma_nhom = SCOPE_IDENTITY();

        INSERT dbo.PHAN_QUYEN (ma_nhom, ma_quyen)
        SELECT @ma_nhom, ma_quyen FROM @ds_quyen;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @ma_nhom = NULL;
        THROW;
    END CATCH
END
GO

-- UC08: xóa nhóm, từ chối nếu còn người dùng. FK NGUOI_DUNG -> nhóm không cascade,
-- nên nếu có người được gán vào nhóm sau bước kiểm tra thì lệnh xóa vẫn thất bại và hoàn tác.
CREATE OR ALTER PROCEDURE dbo.sp_XoaNhom
    @ma_nguoi_dung int,
    @ma_nhom       int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF dbo.fn_CoQuyen(@ma_nguoi_dung, 1) = 0
            THROW 50011, N'Bạn không có quyền quản lý nhóm người dùng.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.NHOM_NGUOI_DUNG WHERE ma_nhom = @ma_nhom)
            THROW 50020, N'Nhóm không tồn tại.', 1;
        IF EXISTS (SELECT 1 FROM dbo.NGUOI_DUNG WHERE ma_nhom = @ma_nhom)
            THROW 50018, N'Nhóm đang có người dùng, không thể xóa.', 1;

        BEGIN TRANSACTION;
        DELETE FROM dbo.PHAN_QUYEN WHERE ma_nhom = @ma_nhom;
        DELETE FROM dbo.NHOM_NGUOI_DUNG WHERE ma_nhom = @ma_nhom;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
