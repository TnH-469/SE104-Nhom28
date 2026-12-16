-- Synthetic demonstration data; run ONCE after schema in an EMPTY database.
-- Password hashes are demo-only. See database/tests/README.md.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
SET IDENTITY_INSERT dbo.DON_VI_TINH ON;
INSERT INTO dbo.DON_VI_TINH (ma_dvt, ten_dvt, trang_thai) VALUES
(1, N'Cái', 1),
(2, N'Chỉ', 1),
(3, N'Lượng', 0);
SET IDENTITY_INSERT dbo.DON_VI_TINH OFF;
SET IDENTITY_INSERT dbo.LOAI_SAN_PHAM ON;
INSERT INTO dbo.LOAI_SAN_PHAM (ma_loai, ten_loai, ty_le_loi_nhuan, ma_dvt, trang_thai) VALUES
(1, N'Nhẫn mẫu', 10, 1, 1),
(2, N'Vàng theo chỉ', 5, 2, 1),
(3, N'Loại chưa dùng', 0, 1, 1);
SET IDENTITY_INSERT dbo.LOAI_SAN_PHAM OFF;
SET IDENTITY_INSERT dbo.SAN_PHAM ON;
INSERT INTO dbo.SAN_PHAM (ma_sp, ten_sp, don_gia_mua, so_luong_ton_ban_dau, ngay_ap_dung_ton_dau, so_luong_ton, ma_loai, trang_thai) VALUES
(1, N'Nhẫn demo', 1000000, 10, N'2026-10-01', 12, 1, 1),
(2, N'Vàng demo', 2000000, 3, N'2026-11-01', 3, 2, 1),
(3, N'SP tạo sau kỳ', 0, 0, N'2026-12-01', 0, 3, 1),
(4, N'SP đã ngừng', 500000, 0, N'2026-10-01', 0, 1, 0);
SET IDENTITY_INSERT dbo.SAN_PHAM OFF;
SET IDENTITY_INSERT dbo.KHACH_HANG ON;
INSERT INTO dbo.KHACH_HANG (ma_kh, ho_ten, so_dien_thoai, dia_chi, trang_thai) VALUES
(1, N'Khách hàng minh họa', N'0900000001', N'TP. Hồ Chí Minh', 1),
(2, N'Khách ngừng sử dụng', N'0900000002', NULL, 0);
SET IDENTITY_INSERT dbo.KHACH_HANG OFF;
SET IDENTITY_INSERT dbo.NHA_CUNG_CAP ON;
INSERT INTO dbo.NHA_CUNG_CAP (ma_ncc, ten_ncc, dia_chi, so_dien_thoai, trang_thai) VALUES
(1, N'NCC minh họa', N'TP. Hồ Chí Minh', N'0900000003', 1);
SET IDENTITY_INSERT dbo.NHA_CUNG_CAP OFF;
SET IDENTITY_INSERT dbo.LOAI_DICH_VU ON;
INSERT INTO dbo.LOAI_DICH_VU (ma_loai_dv, ten_loai_dv, don_gia_dv, trang_thai) VALUES
(1, N'Gia công mẫu', 600000, 1),
(2, N'Khắc chữ miễn phí', 0, 1),
(3, N'DV ngừng', 100000, 0);
SET IDENTITY_INSERT dbo.LOAI_DICH_VU OFF;
SET IDENTITY_INSERT dbo.PHIEU_MUA_HANG ON;
INSERT INTO dbo.PHIEU_MUA_HANG (so_phieu, ngay_lap, tong_tien, ma_ncc) VALUES
(1, N'2026-10-05', 5000000, 1);
SET IDENTITY_INSERT dbo.PHIEU_MUA_HANG OFF;
INSERT INTO dbo.CT_PHIEU_MUA (so_phieu, ma_sp, so_luong, don_gia_mua, thanh_tien) VALUES
(1, 1, 5, 1000000, 5000000);
SET IDENTITY_INSERT dbo.PHIEU_BAN_HANG ON;
INSERT INTO dbo.PHIEU_BAN_HANG (so_phieu, ngay_lap, tong_tien, ma_kh) VALUES
(1, N'2026-10-10', 3300000, 1);
SET IDENTITY_INSERT dbo.PHIEU_BAN_HANG OFF;
INSERT INTO dbo.CT_PHIEU_BAN (so_phieu, ma_sp, so_luong, don_gia_ban, thanh_tien) VALUES
(1, 1, 3, 1100000, 3300000);
SET IDENTITY_INSERT dbo.PHIEU_DICH_VU ON;
INSERT INTO dbo.PHIEU_DICH_VU (so_phieu, ngay_lap, ma_kh, tong_tien, tong_tra_truoc, tong_con_lai, tinh_trang) VALUES
(1, N'2026-10-12', 1, 2800000, 2100000, 700000, N'Chưa hoàn thành');
SET IDENTITY_INSERT dbo.PHIEU_DICH_VU OFF;
INSERT INTO dbo.CT_PHIEU_DICH_VU (so_phieu, stt, ma_loai_dv, so_luong, ngay_giao, don_gia_dv, chi_phi_rieng, don_gia_tinh, thanh_tien, tra_truoc, con_lai, tinh_trang) VALUES
(1, 1, 1, 2, N'2026-10-20', 600000, 100000, 700000, 1400000, 1400000, 0, N'Đã giao'),
(1, 2, 1, 2, N'2026-10-25', 600000, 100000, 700000, 1400000, 700000, 700000, N'Chưa giao');
COMMIT;
GO
-- 5.1 Tham số: đúng 1 dòng. Ứng dụng chỉ nên được SELECT và UPDATE bảng này.
IF NOT EXISTS (SELECT 1 FROM dbo.THAM_SO WHERE ma_tham_so = 'TyLeTraTruocToiThieu')
    INSERT dbo.THAM_SO (ma_tham_so, gia_tri_so, don_vi, mo_ta)
    VALUES ('TyLeTraTruocToiThieu', 50, N'%',
            N'Tỷ lệ trả trước tối thiểu trên thành tiền từng dòng dịch vụ');
GO

-- 5.2 Quyền: mã cố định, code ánh xạ theo số này
INSERT dbo.QUYEN (ma_quyen, ten_quyen)
SELECT v.ma_quyen, v.ten_quyen
FROM (VALUES
    (1,  N'QL_TAI_KHOAN – Quản lý tài khoản và nhóm quyền (UC07, UC08)'),
    (2,  N'LAP_PHIEU_MUA – Lập phiếu mua hàng (UC02)'),
    (3,  N'LAP_PHIEU_BAN – Lập phiếu bán hàng (UC01)'),
    (4,  N'LAP_PHIEU_DV – Lập phiếu dịch vụ (UC03)'),
    (5,  N'TRA_CUU – Tra cứu sản phẩm và phiếu dịch vụ (UC04)'),
    (6,  N'XAC_NHAN_GIAO – Xác nhận giao dòng dịch vụ (UC04, luồng A2)'),
    (7,  N'BAO_CAO_TON – Lập báo cáo tồn kho (UC05)'),
    (8,  N'QL_DANH_MUC – Quản lý danh mục (UC06)'),
    (9,  N'THEM_NHANH_KH – Thêm nhanh khách hàng (UC01, UC03)'),
    (10, N'THEM_NHANH_NCC – Thêm nhanh nhà cung cấp (UC02)'),
    (11, N'DOI_QUY_DINH – Thay đổi quy định (UC10)')
) AS v(ma_quyen, ten_quyen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.QUYEN q WHERE q.ma_quyen = v.ma_quyen);
GO

-- 5.3 Bốn nhóm mặc định
INSERT dbo.NHOM_NGUOI_DUNG (ten_nhom)
SELECT v.ten_nhom
FROM (VALUES (N'Nhân viên Bán hàng'), (N'Nhân viên Kho'), (N'Quản lý Cửa hàng'), (N'Quản trị hệ thống')) AS v(ten_nhom)
WHERE NOT EXISTS (SELECT 1 FROM dbo.NHOM_NGUOI_DUNG n WHERE n.ten_nhom = v.ten_nhom);
GO

-- 5.4 Phân quyền theo Bảng 1.10 (và mục 1.2.5 cho thêm nhanh)
INSERT dbo.PHAN_QUYEN (ma_nhom, ma_quyen)
SELECT n.ma_nhom, v.ma_quyen
FROM (VALUES
    (N'Quản trị hệ thống', 1),
    (N'Quản lý Cửa hàng', 2), (N'Quản lý Cửa hàng', 3), (N'Quản lý Cửa hàng', 4), (N'Quản lý Cửa hàng', 5),
    (N'Quản lý Cửa hàng', 6), (N'Quản lý Cửa hàng', 7), (N'Quản lý Cửa hàng', 8), (N'Quản lý Cửa hàng', 9),
    (N'Quản lý Cửa hàng', 10), (N'Quản lý Cửa hàng', 11),
    (N'Nhân viên Bán hàng', 3), (N'Nhân viên Bán hàng', 4), (N'Nhân viên Bán hàng', 5),
    (N'Nhân viên Bán hàng', 6), (N'Nhân viên Bán hàng', 9),
    (N'Nhân viên Kho', 2), (N'Nhân viên Kho', 5), (N'Nhân viên Kho', 7), (N'Nhân viên Kho', 10)
) AS v(ten_nhom, ma_quyen)
JOIN dbo.NHOM_NGUOI_DUNG n ON n.ten_nhom = v.ten_nhom
WHERE NOT EXISTS (SELECT 1 FROM dbo.PHAN_QUYEN p WHERE p.ma_nhom = n.ma_nhom AND p.ma_quyen = v.ma_quyen);
GO

/* 5.5 Tài khoản DEMO. Mật khẩu của cả 4 tài khoản: Demo@12345
       Chuỗi băm là bcrypt (có muối trong chuỗi). Nếu nhóm chọn thuật toán khác ở H04
       thì phải tạo lại chuỗi băm. KHÔNG dùng các tài khoản này ngoài môi trường demo. */
INSERT dbo.NGUOI_DUNG (ten_dang_nhap, mat_khau, ho_ten, trang_thai, ma_nhom)
SELECT v.ten_dang_nhap, N'$2b$12$MQkLqml.3tp4V4Ta04j0s.iAjNJIDCaFo7.26qQsmCXCLyH6XDyji',
       v.ho_ten, 1, n.ma_nhom
FROM (VALUES
    ('admin',  N'Quản trị hệ thống (demo)', N'Quản trị hệ thống'),
    ('quanly', N'Quản lý cửa hàng (demo)',  N'Quản lý Cửa hàng'),
    ('nvban',  N'Nhân viên bán hàng (demo)', N'Nhân viên Bán hàng'),
    ('nvkho',  N'Nhân viên kho (demo)',     N'Nhân viên Kho')
) AS v(ten_dang_nhap, ho_ten, ten_nhom)
JOIN dbo.NHOM_NGUOI_DUNG n ON n.ten_nhom = v.ten_nhom
WHERE NOT EXISTS (SELECT 1 FROM dbo.NGUOI_DUNG u WHERE u.ten_dang_nhap = v.ten_dang_nhap);
GO

