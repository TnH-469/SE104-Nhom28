# H03 — Từ điển dữ liệu tích hợp 17 bảng

## DON_VI_TINH
Owner: Hoàng. PK: `(ma_dvt)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_dvt` | int | Không / không | PK; IDENTITY(1,1) | Mã tự sinh, bất biến. | QĐ1; Hình 2.42 |
| `ten_dvt` | nvarchar(30) | Không / không | UNIQUE | Tên đơn vị (chỉ, lượng, cái...). | QĐ1; Bảng 1.14 |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: đang sử dụng; 0: ngừng sử dụng. Không xóa vật lý. | UC06; §1.2.8; Bảng 1.14 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## LOAI_SAN_PHAM
Owner: Hoàng. PK: `(ma_loai)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_loai` | int | Không / không | PK; IDENTITY(1,1) | Mã loại tự sinh. | Bảng 1.14; Hình 2.42 |
| `ten_loai` | nvarchar(50) | Không / không | UNIQUE | Tên loại sản phẩm. | UC06 |
| `ty_le_loi_nhuan` | decimal(5,2) | Không / không | Theo CHECK bên dưới | Phần trăm, 10 nghĩa là 10%; >=0. Giới hạn kỹ thuật 999,99%. | QĐ1; UC10 |
| `ma_dvt` | int | Không / không | FK → DON_VI_TINH.ma_dvt | Tham chiếu DON_VI_TINH.ma_dvt | QĐ1; UC10 |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: đang sử dụng; 0: ngừng sử dụng. Không xóa vật lý. | UC06; §1.2.8; Bảng 1.14 |

CHECK: `ty_le_loi_nhuan >= 0`.

## SAN_PHAM
Owner: Hoàng. PK: `(ma_sp)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_sp` | int | Không / không | PK; IDENTITY(1,1) | Mã sản phẩm tự sinh. | Bảng 1.14; Hình 2.42 |
| `ten_sp` | nvarchar(100) | Không / không | Theo CHECK bên dưới | Tên sản phẩm, không giả định duy nhất toàn hệ thống. | UC06; BM1–2 |
| `don_gia_mua` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Giá mua hiện hành; 0 khi chưa có giá. UC02 cập nhật giá >0. | QĐ1–2; UC06 |
| `so_luong_ton_ban_dau` | decimal(10,3) | Không / không | Theo CHECK bên dưới | Tồn tại kỳ khởi tạo, chỉ nhập một lần. | Bảng 1.14; UC05–06 |
| `ngay_ap_dung_ton_dau` | date | Không / không | Theo CHECK bên dưới | Ngày/kỳ bắt đầu tồn ban đầu. BỔ SUNG để khớp Bảng 1.14. | Bảng 1.14; UC05 |
| `so_luong_ton` | decimal(10,3) | Không / không | Theo CHECK bên dưới | Tồn hiện tại; chỉ cập nhật qua transaction UC01–02. | UC01–02; UC06 |
| `ma_loai` | int | Không / không | FK → LOAI_SAN_PHAM.ma_loai | Tham chiếu LOAI_SAN_PHAM.ma_loai | QĐ1; UC06 |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: đang sử dụng; 0: ngừng sử dụng. Không xóa vật lý. | UC06; §1.2.8; Bảng 1.14 |

CHECK: `don_gia_mua >= 0`; `so_luong_ton_ban_dau >= 0`; `so_luong_ton >= 0`.

## KHACH_HANG
Owner: Hoàng. PK: `(ma_kh)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_kh` | int | Không / không | PK; IDENTITY(1,1) | Mã khách hàng tự sinh. | Bảng 1.14 |
| `ho_ten` | nvarchar(100) | Không / không | Theo CHECK bên dưới | Họ tên; có thể trùng tên. | BM1; BM3 |
| `so_dien_thoai` | varchar(15) | Không / không | Theo CHECK bên dưới | Chuỗi 3–15 ký số, giữ số 0 đầu; không UNIQUE. Chuẩn hóa tại BLL. | BM1; BM3; UC06 |
| `dia_chi` | nvarchar(200) | Có / không | Theo CHECK bên dưới | Địa chỉ; cho phép bỏ trống vì BM1/BM3 không bắt buộc. | Bảng 1.14; đề xuất NULL |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: đang sử dụng; 0: ngừng sử dụng. Không xóa vật lý. | UC06; §1.2.8; Bảng 1.14 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## NHA_CUNG_CAP
Owner: Hoàng. PK: `(ma_ncc)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_ncc` | int | Không / không | PK; IDENTITY(1,1) | Mã nhà cung cấp tự sinh. | Bảng 1.14 |
| `ten_ncc` | nvarchar(100) | Không / không | Theo CHECK bên dưới | Tên NCC; không giả định duy nhất. | BM2; QĐ2 |
| `dia_chi` | nvarchar(200) | Không / không | Theo CHECK bên dưới | Địa chỉ nhà cung cấp. | BM2 |
| `so_dien_thoai` | varchar(15) | Không / không | Theo CHECK bên dưới | Chuỗi 3–15 ký số, không UNIQUE. | BM2 |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: đang sử dụng; 0: ngừng sử dụng. Không xóa vật lý. | UC06; §1.2.8; Bảng 1.14 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## LOAI_DICH_VU
Owner: Hoàng. PK: `(ma_loai_dv)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_loai_dv` | int | Không / không | PK; IDENTITY(1,1) | Mã loại dịch vụ tự sinh. | Bảng 1.14; Hình 2.43 |
| `ten_loai_dv` | nvarchar(50) | Không / không | UNIQUE | Tên dịch vụ. | QĐ3; UC06 |
| `don_gia_dv` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Giá hiện hành >=0; giá 0 hợp lệ theo QĐ3. | QĐ3; UC10 |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: đang sử dụng; 0: ngừng sử dụng. Không xóa vật lý. | UC06; §1.2.8; Bảng 1.14 |

CHECK: `don_gia_dv >= 0`.

## PHIEU_MUA_HANG
Owner: Nguyên. PK: `(so_phieu)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `so_phieu` | int | Không / không | PK; IDENTITY(1,1) | Số phiếu tự sinh theo loại phiếu. | BM2 |
| `ngay_lap` | date | Không / không | Theo CHECK bên dưới | Ngày nghiệp vụ; không trước ngày tạo sản phẩm. | UC01–02; Q01 |
| `tong_tien` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Tổng các thành tiền, đồng bộ trong transaction. | BM1–2; Q05 |
| `ma_ncc` | int | Không / không | FK → NHA_CUNG_CAP.ma_ncc | Tham chiếu NHA_CUNG_CAP.ma_ncc | BM1–2 |

CHECK: `tong_tien >= 0`.

## CT_PHIEU_MUA
Owner: Nguyên. PK: `(so_phieu, ma_sp)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `so_phieu` | int | Không / không | PK; FK → PHIEU_MUA_HANG.so_phieu | Tham chiếu PHIEU_MUA_HANG.so_phieu | Hình 2.42 |
| `ma_sp` | int | Không / không | PK; FK → SAN_PHAM.ma_sp | Tham chiếu SAN_PHAM.ma_sp | BM1–2; UC01–02: mỗi SP một dòng |
| `so_luong` | decimal(10,3) | Không / không | Theo CHECK bên dưới | Số lượng >0, tối đa 3 số thập phân. | QĐ1–2 |
| `don_gia_mua` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Giá CHỐT tại thời điểm lập, không JOIN giá danh mục để in lại. | QĐ1–2; UC10 |
| `thanh_tien` | decimal(18,0) | Không / không | Theo CHECK bên dưới | ROUND(số lượng × đơn giá đã chốt,0). | BM1–2 |

CHECK: `so_luong > 0`; `don_gia_mua > 0`; `thanh_tien >= 0`; `thanh_tien = ROUND(so_luong * don_gia_mua,0)`.

## PHIEU_BAN_HANG
Owner: Nguyên. PK: `(so_phieu)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `so_phieu` | int | Không / không | PK; IDENTITY(1,1) | Số phiếu tự sinh theo loại phiếu. | BM1 |
| `ngay_lap` | date | Không / không | Theo CHECK bên dưới | Ngày nghiệp vụ; không trước ngày tạo sản phẩm. | UC01–02; Q01 |
| `tong_tien` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Tổng các thành tiền, đồng bộ trong transaction. | BM1–2; Q05 |
| `ma_kh` | int | Không / không | FK → KHACH_HANG.ma_kh | Tham chiếu KHACH_HANG.ma_kh | BM1–2 |

CHECK: `tong_tien >= 0`.

## CT_PHIEU_BAN
Owner: Nguyên. PK: `(so_phieu, ma_sp)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `so_phieu` | int | Không / không | PK; FK → PHIEU_BAN_HANG.so_phieu | Tham chiếu PHIEU_BAN_HANG.so_phieu | Hình 2.42 |
| `ma_sp` | int | Không / không | PK; FK → SAN_PHAM.ma_sp | Tham chiếu SAN_PHAM.ma_sp | BM1–2; UC01–02: mỗi SP một dòng |
| `so_luong` | decimal(10,3) | Không / không | Theo CHECK bên dưới | Số lượng >0, tối đa 3 số thập phân. | QĐ1–2 |
| `don_gia_ban` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Giá CHỐT tại thời điểm lập, không JOIN giá danh mục để in lại. | QĐ1–2; UC10 |
| `thanh_tien` | decimal(18,0) | Không / không | Theo CHECK bên dưới | ROUND(số lượng × đơn giá đã chốt,0). | BM1–2 |

CHECK: `so_luong > 0`; `don_gia_ban >= 0`; `thanh_tien >= 0`; `thanh_tien = ROUND(so_luong * don_gia_ban,0)`.

## PHIEU_DICH_VU
Owner: Phúc. PK: `(so_phieu)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `so_phieu` | int | Không / không | PK; IDENTITY(1,1) | Số phiếu dịch vụ tự sinh. | BM3–4 |
| `ngay_lap` | date | Không / không | Theo CHECK bên dưới | Ngày lập phiếu. | BM3 |
| `ma_kh` | int | Không / không | FK → KHACH_HANG.ma_kh | Tham chiếu KHACH_HANG.ma_kh | BM3 |
| `tong_tien` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Tổng tiền các dòng. | BM3–4 |
| `tong_tra_truoc` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Tổng đã thanh toán theo phương án Q03-A theo xác nhận ngày 10/11/2026. | UC04 A2; Q03 phương án A theo xác nhận ngày 10/11/2026 |
| `tong_con_lai` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Tổng còn phải thu. | BM3–4 |
| `tinh_trang` | nvarchar(20) | Không / không | Theo CHECK bên dưới | Chưa hoàn thành / Hoàn thành; đồng bộ từ chi tiết. | QĐ4 |

CHECK: `tong_tien >= 0`; `tong_tra_truoc >= 0`; `tong_con_lai >= 0`; `tong_con_lai = tong_tien - tong_tra_truoc`; `tinh_trang IN ('Chưa hoàn thành','Hoàn thành')`.

## CT_PHIEU_DICH_VU
Owner: Phúc. PK: `(so_phieu, stt)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `so_phieu` | int | Không / không | PK; FK → PHIEU_DICH_VU.so_phieu | Tham chiếu PHIEU_DICH_VU.so_phieu | Hình 2.43 |
| `stt` | int | Không / không | PK | Số dòng trong phiếu, >0; cho phép cùng loại DV nhiều dòng. | Hình 2.43; Q02 |
| `ma_loai_dv` | int | Không / không | FK → LOAI_DICH_VU.ma_loai_dv | Tham chiếu LOAI_DICH_VU.ma_loai_dv | BM3 |
| `so_luong` | int | Không / không | Theo CHECK bên dưới | Số lượng nguyên >=1. | UC03 |
| `ngay_giao` | date | Không / không | Theo CHECK bên dưới | Ngày HẸN giao >= ngày lập, không phải thời điểm thực giao. | BM3; UC03 |
| `don_gia_dv` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Giá dịch vụ chốt khi lập. | QĐ3; UC10 |
| `chi_phi_rieng` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Phí riêng >=0. | QĐ3 |
| `don_gia_tinh` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Giá dịch vụ chốt + phí riêng. | BM3; QĐ3 |
| `thanh_tien` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Số lượng × đơn giá tính. | QĐ3 |
| `tra_truoc` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Tiền đã trả; Q03-A cập nhật bằng thành tiền khi tất toán. Không lưu lịch sử cọc gốc. | UC04 A2; Q03 phương án A theo xác nhận ngày 10/11/2026 |
| `con_lai` | decimal(18,0) | Không / không | Theo CHECK bên dưới | Thành tiền − tiền đã trả. | QĐ3–4 |
| `tinh_trang` | nvarchar(20) | Không / không | Theo CHECK bên dưới | Chưa giao / Đã giao. Khi đã giao phải còn lại=0. | QĐ4 |

CHECK: `stt > 0`; `so_luong > 0`; `don_gia_dv >= 0`; `chi_phi_rieng >= 0`; `don_gia_tinh = don_gia_dv + chi_phi_rieng`; `thanh_tien = so_luong * don_gia_tinh`; `tra_truoc >= 0 AND tra_truoc <= thanh_tien`; `con_lai = thanh_tien - tra_truoc`; `tinh_trang IN ('Chưa giao','Đã giao')`; `tinh_trang <> 'Đã giao' OR con_lai = 0`.

## NHOM_NGUOI_DUNG
Owner: Phúc. PK: `(ma_nhom)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_nhom` | int | Không / không | PK; IDENTITY(1,1) | Mã nhóm tự sinh. | UC08; Hình 2.44 |
| `ten_nhom` | nvarchar(50) | Không / không | UNIQUE | Tên nhóm duy nhất. | UC08 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## QUYEN
Owner: Phúc. PK: `(ma_quyen)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_quyen` | int | Không / không | PK | Mã quyền, gán trong seed. | UC08; Hình 2.44 |
| `ten_quyen` | nvarchar(100) | Không / không | UNIQUE | Tên chức năng/quyền duy nhất. | UC08 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## NGUOI_DUNG
Owner: Phúc. PK: `(ma_nguoi_dung)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_nguoi_dung` | int | Không / không | PK; IDENTITY(1,1) | Mã người dùng tự sinh. | UC07 |
| `ten_dang_nhap` | varchar(50) | Không / không | UNIQUE | Tên đăng nhập duy nhất; chuẩn hóa chữ thường ở BLL. | UC07–09 |
| `mat_khau` | nvarchar(255) | Không / không | Theo CHECK bên dưới | Chuỗi băm có muối và tham số, KHÔNG mật khẩu rõ. | §1.2.5; UC07–09 |
| `ho_ten` | nvarchar(100) | Không / không | Theo CHECK bên dưới | Họ tên người dùng. | UC07 |
| `trang_thai` | bit | Không / 1 | Theo CHECK bên dưới | 1: hoạt động; 0: khóa. | UC07–09 |
| `ma_nhom` | int | Không / không | FK → NHOM_NGUOI_DUNG.ma_nhom | Tham chiếu NHOM_NGUOI_DUNG.ma_nhom | UC07–08 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## PHAN_QUYEN
Owner: Phúc. PK: `(ma_nhom, ma_quyen)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_nhom` | int | Không / không | PK; FK → NHOM_NGUOI_DUNG.ma_nhom | Tham chiếu NHOM_NGUOI_DUNG.ma_nhom | UC08; Hình 2.44 |
| `ma_quyen` | int | Không / không | PK; FK → QUYEN.ma_quyen | Tham chiếu QUYEN.ma_quyen | UC08; Hình 2.44 |

CHECK: Chuỗi bắt buộc không rỗng; PK/FK/UNIQUE như trên..

## THAM_SO
Owner: Phúc. PK: `(ma_tham_so)`. FK mặc định NO ACTION; không CASCADE lịch sử.

| Cột | Kiểu SQL Server | NULL / mặc định | Ràng buộc | Ý nghĩa | Nguồn |
|---|---|---|---|---|---|
| `ma_tham_so` | varchar(50) | Không / không | PK | Khóa quy định: TyLeTraTruocToiThieu. Không có FK tới phiếu. | Bảng 1.14; Ch4 slide 16–17 |
| `gia_tri_so` | decimal(5,2) | Không / không | Theo CHECK bên dưới | Tỷ lệ trong [0,100], khởi tạo 50. | QĐ3; UC10 |
| `don_vi` | nvarchar(20) | Không / không | Theo CHECK bên dưới | Đơn vị %, không nhầm 50 và 0,5. | Bảng 1.14 |
| `mo_ta` | nvarchar(200) | Có / không | Theo CHECK bên dưới | Mô tả tham số. | Bảng 1.14 |

CHECK: `ma_tham_so = 'TyLeTraTruocToiThieu'`; `gia_tri_so BETWEEN 0 AND 100`; `don_vi = '%'`.

Các tổng tiền, trạng thái, tồn hiện tại là dữ liệu dẫn xuất lưu có chủ đích; cơ chế đồng bộ ở `03-normalization.md` và hợp đồng giao dịch. Tên, điện thoại và địa chỉ trên phiếu cũ hiện tham chiếu danh mục; snapshot toàn bộ thông tin in là mở rộng chưa áp dụng.
