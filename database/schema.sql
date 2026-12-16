-- SQL Server / T-SQL. Run against an EMPTY database. No DROP/CREATE DATABASE.
-- Physical names follow existing group ERD (snake_case), see Q08.
SET XACT_ABORT ON;
GO
CREATE TABLE dbo.DON_VI_TINH (
    ma_dvt int IDENTITY(1,1) NOT NULL,
    ten_dvt nvarchar(30) NOT NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    CONSTRAINT PK_DON_VI_TINH PRIMARY KEY (ma_dvt),
    CONSTRAINT UQ_DON_VI_TINH_ten_dvt UNIQUE (ten_dvt),
    CHECK (LEN(LTRIM(RTRIM(ten_dvt))) > 0)
 );
GO
CREATE TABLE dbo.LOAI_SAN_PHAM (
    ma_loai int IDENTITY(1,1) NOT NULL,
    ten_loai nvarchar(50) NOT NULL,
    ty_le_loi_nhuan decimal(5,2) NOT NULL,
    ma_dvt int NOT NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    CONSTRAINT PK_LOAI_SAN_PHAM PRIMARY KEY (ma_loai),
    CONSTRAINT UQ_LOAI_SAN_PHAM_ten_loai UNIQUE (ten_loai),
    CONSTRAINT FK_LOAI_SAN_PHAM_ma_dvt FOREIGN KEY (ma_dvt) REFERENCES DON_VI_TINH(ma_dvt),
    CONSTRAINT CK_LOAI_SAN_PHAM_1 CHECK (ty_le_loi_nhuan >= 0),
    CHECK (LEN(LTRIM(RTRIM(ten_loai))) > 0)
 );
GO
CREATE TABLE dbo.SAN_PHAM (
    ma_sp int IDENTITY(1,1) NOT NULL,
    ten_sp nvarchar(100) NOT NULL,
    don_gia_mua decimal(18,0) NOT NULL,
    so_luong_ton_ban_dau decimal(10,3) NOT NULL,
    ngay_ap_dung_ton_dau date NOT NULL,
    so_luong_ton decimal(10,3) NOT NULL,
    ma_loai int NOT NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    CONSTRAINT PK_SAN_PHAM PRIMARY KEY (ma_sp),
    CONSTRAINT FK_SAN_PHAM_ma_loai FOREIGN KEY (ma_loai) REFERENCES LOAI_SAN_PHAM(ma_loai),
    CONSTRAINT CK_SAN_PHAM_1 CHECK (don_gia_mua >= 0),
    CONSTRAINT CK_SAN_PHAM_2 CHECK (so_luong_ton_ban_dau >= 0),
    CONSTRAINT CK_SAN_PHAM_3 CHECK (so_luong_ton >= 0),
    CHECK (LEN(LTRIM(RTRIM(ten_sp))) > 0)
 );
GO
CREATE TABLE dbo.KHACH_HANG (
    ma_kh int IDENTITY(1,1) NOT NULL,
    ho_ten nvarchar(100) NOT NULL,
    so_dien_thoai varchar(15) NOT NULL,
    dia_chi nvarchar(200) NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    CONSTRAINT PK_KHACH_HANG PRIMARY KEY (ma_kh),
    CHECK (LEN(LTRIM(RTRIM(ho_ten))) > 0),
    CHECK (LEN(LTRIM(RTRIM(so_dien_thoai))) > 0)
 );
GO
CREATE TABLE dbo.NHA_CUNG_CAP (
    ma_ncc int IDENTITY(1,1) NOT NULL,
    ten_ncc nvarchar(100) NOT NULL,
    dia_chi nvarchar(200) NOT NULL,
    so_dien_thoai varchar(15) NOT NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    CONSTRAINT PK_NHA_CUNG_CAP PRIMARY KEY (ma_ncc),
    CHECK (LEN(LTRIM(RTRIM(ten_ncc))) > 0),
    CHECK (LEN(LTRIM(RTRIM(dia_chi))) > 0),
    CHECK (LEN(LTRIM(RTRIM(so_dien_thoai))) > 0)
 );
GO
CREATE TABLE dbo.LOAI_DICH_VU (
    ma_loai_dv int IDENTITY(1,1) NOT NULL,
    ten_loai_dv nvarchar(50) NOT NULL,
    don_gia_dv decimal(18,0) NOT NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    CONSTRAINT PK_LOAI_DICH_VU PRIMARY KEY (ma_loai_dv),
    CONSTRAINT UQ_LOAI_DICH_VU_ten_loai_dv UNIQUE (ten_loai_dv),
    CONSTRAINT CK_LOAI_DICH_VU_1 CHECK (don_gia_dv >= 0),
    CHECK (LEN(LTRIM(RTRIM(ten_loai_dv))) > 0)
 );
GO
CREATE TABLE dbo.PHIEU_MUA_HANG (
    so_phieu int IDENTITY(1,1) NOT NULL,
    ngay_lap date NOT NULL DEFAULT (CAST(GETDATE() AS date)),
    tong_tien decimal(18,0) NOT NULL,
    ma_ncc int NOT NULL,
    CONSTRAINT PK_PHIEU_MUA_HANG PRIMARY KEY (so_phieu),
    CONSTRAINT FK_PHIEU_MUA_HANG_ma_ncc FOREIGN KEY (ma_ncc) REFERENCES NHA_CUNG_CAP(ma_ncc),
    CONSTRAINT CK_PHIEU_MUA_HANG_1 CHECK (tong_tien >= 0)
 );
GO
CREATE TABLE dbo.CT_PHIEU_MUA (
    so_phieu int NOT NULL,
    ma_sp int NOT NULL,
    so_luong decimal(10,3) NOT NULL,
    don_gia_mua decimal(18,0) NOT NULL,
    thanh_tien decimal(18,0) NOT NULL,
    CONSTRAINT PK_CT_PHIEU_MUA PRIMARY KEY (so_phieu, ma_sp),
    CONSTRAINT FK_CT_PHIEU_MUA_so_phieu FOREIGN KEY (so_phieu) REFERENCES PHIEU_MUA_HANG(so_phieu),
    CONSTRAINT FK_CT_PHIEU_MUA_ma_sp FOREIGN KEY (ma_sp) REFERENCES SAN_PHAM(ma_sp),
    CONSTRAINT CK_CT_PHIEU_MUA_1 CHECK (so_luong > 0),
    CONSTRAINT CK_CT_PHIEU_MUA_2 CHECK (don_gia_mua > 0),
    CONSTRAINT CK_CT_PHIEU_MUA_3 CHECK (thanh_tien >= 0),
    CONSTRAINT CK_CT_PHIEU_MUA_4 CHECK (thanh_tien = ROUND(so_luong * don_gia_mua,0))
 );
GO
CREATE TABLE dbo.PHIEU_BAN_HANG (
    so_phieu int IDENTITY(1,1) NOT NULL,
    ngay_lap date NOT NULL DEFAULT (CAST(GETDATE() AS date)),
    tong_tien decimal(18,0) NOT NULL,
    ma_kh int NOT NULL,
    CONSTRAINT PK_PHIEU_BAN_HANG PRIMARY KEY (so_phieu),
    CONSTRAINT FK_PHIEU_BAN_HANG_ma_kh FOREIGN KEY (ma_kh) REFERENCES KHACH_HANG(ma_kh),
    CONSTRAINT CK_PHIEU_BAN_HANG_1 CHECK (tong_tien >= 0)
 );
GO
CREATE TABLE dbo.CT_PHIEU_BAN (
    so_phieu int NOT NULL,
    ma_sp int NOT NULL,
    so_luong decimal(10,3) NOT NULL,
    don_gia_ban decimal(18,0) NOT NULL,
    thanh_tien decimal(18,0) NOT NULL,
    CONSTRAINT PK_CT_PHIEU_BAN PRIMARY KEY (so_phieu, ma_sp),
    CONSTRAINT FK_CT_PHIEU_BAN_so_phieu FOREIGN KEY (so_phieu) REFERENCES PHIEU_BAN_HANG(so_phieu),
    CONSTRAINT FK_CT_PHIEU_BAN_ma_sp FOREIGN KEY (ma_sp) REFERENCES SAN_PHAM(ma_sp),
    CONSTRAINT CK_CT_PHIEU_BAN_1 CHECK (so_luong > 0),
    CONSTRAINT CK_CT_PHIEU_BAN_2 CHECK (don_gia_ban > 0),
    CONSTRAINT CK_CT_PHIEU_BAN_3 CHECK (thanh_tien >= 0),
    CONSTRAINT CK_CT_PHIEU_BAN_4 CHECK (thanh_tien = ROUND(so_luong * don_gia_ban,0))
 );
GO
CREATE TABLE dbo.PHIEU_DICH_VU (
    so_phieu int IDENTITY(1,1) NOT NULL,
    ngay_lap date NOT NULL DEFAULT (CAST(GETDATE() AS date)),
    ma_kh int NOT NULL,
    tong_tien decimal(18,0) NOT NULL,
    tong_tra_truoc decimal(18,0) NOT NULL,
    tong_con_lai decimal(18,0) NOT NULL,
    tinh_trang nvarchar(20) NOT NULL,
    CONSTRAINT PK_PHIEU_DICH_VU PRIMARY KEY (so_phieu),
    CONSTRAINT FK_PHIEU_DICH_VU_ma_kh FOREIGN KEY (ma_kh) REFERENCES KHACH_HANG(ma_kh),
    CONSTRAINT CK_PHIEU_DICH_VU_1 CHECK (tong_tien >= 0),
    CONSTRAINT CK_PHIEU_DICH_VU_2 CHECK (tong_tra_truoc >= 0),
    CONSTRAINT CK_PHIEU_DICH_VU_3 CHECK (tong_con_lai >= 0),
    CONSTRAINT CK_PHIEU_DICH_VU_4 CHECK (tong_con_lai = tong_tien - tong_tra_truoc),
    CONSTRAINT CK_PHIEU_DICH_VU_5 CHECK (tinh_trang IN (N'Chưa hoàn thành',N'Hoàn thành')),
    CHECK (LEN(LTRIM(RTRIM(tinh_trang))) > 0)
 );
GO
CREATE TABLE dbo.CT_PHIEU_DICH_VU (
    so_phieu int NOT NULL,
    stt int NOT NULL,
    ma_loai_dv int NOT NULL,
    so_luong int NOT NULL,
    ngay_giao date NOT NULL,
    don_gia_dv decimal(18,0) NOT NULL,
    chi_phi_rieng decimal(18,0) NOT NULL,
    don_gia_tinh decimal(18,0) NOT NULL,
    thanh_tien decimal(18,0) NOT NULL,
    tra_truoc decimal(18,0) NOT NULL,
    con_lai decimal(18,0) NOT NULL,
    tinh_trang nvarchar(20) NOT NULL,
    CONSTRAINT PK_CT_PHIEU_DICH_VU PRIMARY KEY (so_phieu, stt),
    CONSTRAINT FK_CT_PHIEU_DICH_VU_so_phieu FOREIGN KEY (so_phieu) REFERENCES PHIEU_DICH_VU(so_phieu),
    CONSTRAINT FK_CT_PHIEU_DICH_VU_ma_loai_dv FOREIGN KEY (ma_loai_dv) REFERENCES LOAI_DICH_VU(ma_loai_dv),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_1 CHECK (stt > 0),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_2 CHECK (so_luong > 0),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_3 CHECK (don_gia_dv >= 0),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_4 CHECK (chi_phi_rieng >= 0),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_5 CHECK (don_gia_tinh = don_gia_dv + chi_phi_rieng),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_6 CHECK (thanh_tien = so_luong * don_gia_tinh),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_7 CHECK (tra_truoc >= 0 AND tra_truoc <= thanh_tien),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_8 CHECK (con_lai = thanh_tien - tra_truoc),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_9 CHECK (tinh_trang IN (N'Chưa giao',N'Đã giao')),
    CONSTRAINT CK_CT_PHIEU_DICH_VU_10 CHECK (tinh_trang <> N'Đã giao' OR con_lai = 0),
    CHECK (LEN(LTRIM(RTRIM(tinh_trang))) > 0)
 );
GO
CREATE TABLE dbo.NHOM_NGUOI_DUNG (
    ma_nhom int IDENTITY(1,1) NOT NULL,
    ten_nhom nvarchar(50) NOT NULL,
    CONSTRAINT PK_NHOM_NGUOI_DUNG PRIMARY KEY (ma_nhom),
    CONSTRAINT UQ_NHOM_NGUOI_DUNG_ten_nhom UNIQUE (ten_nhom),
    CHECK (LEN(LTRIM(RTRIM(ten_nhom))) > 0)
 );
GO
CREATE TABLE dbo.QUYEN (
    ma_quyen int NOT NULL,
    ten_quyen nvarchar(100) NOT NULL,
    CONSTRAINT PK_QUYEN PRIMARY KEY (ma_quyen),
    CONSTRAINT UQ_QUYEN_ten_quyen UNIQUE (ten_quyen),
    CHECK (LEN(LTRIM(RTRIM(ten_quyen))) > 0)
 );
GO
CREATE TABLE dbo.NGUOI_DUNG (
    ma_nguoi_dung int IDENTITY(1,1) NOT NULL,
    ten_dang_nhap varchar(50) NOT NULL,
    mat_khau nvarchar(255) NOT NULL,
    ho_ten nvarchar(100) NOT NULL,
    trang_thai bit NOT NULL DEFAULT (1),
    ma_nhom int NOT NULL,
    CONSTRAINT PK_NGUOI_DUNG PRIMARY KEY (ma_nguoi_dung),
    CONSTRAINT UQ_NGUOI_DUNG_ten_dang_nhap UNIQUE (ten_dang_nhap),
    CONSTRAINT FK_NGUOI_DUNG_ma_nhom FOREIGN KEY (ma_nhom) REFERENCES NHOM_NGUOI_DUNG(ma_nhom),
    CHECK (LEN(LTRIM(RTRIM(ten_dang_nhap))) > 0),
    CHECK (LEN(LTRIM(RTRIM(ho_ten))) > 0)
 );
GO
CREATE TABLE dbo.PHAN_QUYEN (
    ma_nhom int NOT NULL,
    ma_quyen int NOT NULL,
    CONSTRAINT PK_PHAN_QUYEN PRIMARY KEY (ma_nhom, ma_quyen),
    CONSTRAINT FK_PHAN_QUYEN_ma_nhom FOREIGN KEY (ma_nhom) REFERENCES NHOM_NGUOI_DUNG(ma_nhom),
    CONSTRAINT FK_PHAN_QUYEN_ma_quyen FOREIGN KEY (ma_quyen) REFERENCES QUYEN(ma_quyen)
 );
GO
CREATE TABLE dbo.THAM_SO (
    ma_tham_so varchar(50) NOT NULL,
    gia_tri_so decimal(5,2) NOT NULL,
    don_vi nvarchar(20) NOT NULL,
    mo_ta nvarchar(200) NULL,
    CONSTRAINT PK_THAM_SO PRIMARY KEY (ma_tham_so),
    CONSTRAINT CK_THAM_SO_1 CHECK (ma_tham_so = 'TyLeTraTruocToiThieu'),
    CONSTRAINT CK_THAM_SO_2 CHECK (gia_tri_so BETWEEN 0 AND 100),
    CONSTRAINT CK_THAM_SO_3 CHECK (don_vi = '%'),
    CHECK (LEN(LTRIM(RTRIM(ma_tham_so))) > 0),
    CHECK (LEN(LTRIM(RTRIM(don_vi))) > 0)
 );
GO
CREATE INDEX IX_PHIEU_MUA_HANG_ngay_lap ON dbo.PHIEU_MUA_HANG(ngay_lap);
CREATE INDEX IX_PHIEU_BAN_HANG_ngay_lap ON dbo.PHIEU_BAN_HANG(ngay_lap);
CREATE INDEX IX_PHIEU_DICH_VU_ngay_lap ON dbo.PHIEU_DICH_VU(ngay_lap);
CREATE INDEX IX_PHIEU_DICH_VU_tinh_trang ON dbo.PHIEU_DICH_VU(tinh_trang);
CREATE INDEX IX_PHIEU_DICH_VU_ma_kh ON dbo.PHIEU_DICH_VU(ma_kh);
CREATE INDEX IX_SAN_PHAM_ma_loai ON dbo.SAN_PHAM(ma_loai);
CREATE INDEX IX_LOAI_SAN_PHAM_ma_dvt ON dbo.LOAI_SAN_PHAM(ma_dvt);
CREATE INDEX IX_CT_PHIEU_MUA_ma_sp ON dbo.CT_PHIEU_MUA(ma_sp);
CREATE INDEX IX_CT_PHIEU_BAN_ma_sp ON dbo.CT_PHIEU_BAN(ma_sp);
CREATE INDEX IX_CT_PHIEU_DICH_VU_ma_loai_dv ON dbo.CT_PHIEU_DICH_VU(ma_loai_dv);
CREATE INDEX IX_PHAN_QUYEN_ma_quyen ON dbo.PHAN_QUYEN(ma_quyen);
GO
-- Cross-table rules are enforced by Business Layer + transaction, see posting.sql.
-- DDL alone does NOT enforce a nonempty voucher, header sums or active catalogs.
