# H01 — Đối chiếu yêu cầu, dữ liệu và màn hình

Đề tài: Quản lý cửa hàng kinh doanh vàng bạc đá quý — Nhóm 28, SE104.R13. Phần của Trần Nhật Hoàng — 24520571. Ngày lập bản bàn giao: 06/11/2026.

## Cách đọc nguồn

- **[BC]** `01_Nguon/01-TaiLieu/Nhom_28.docx`: căn cứ nghiệp vụ, Chương 1–2, không coi ERD phân tích là thiết kế đã nghiệm thu.
- **[PC]** `01_Nguon/00-QuanLyDuAn/Phancong.docx`: phân công H01–H05 và tiêu chí nghiệm thu nội bộ. Kế hoạch 7 ngày, thang điểm và bộ TC không phải yêu cầu chấm điểm chính thức của giảng viên.
- **[BT]** `01_Nguon/01-TaiLieu/Bai tap thuc hanh.docx`: BT3 yêu cầu DFD PDF/PNG; BT4 kiến trúc và dữ liệu đưa lên repository, UI liên kết Figma trong README.
- **[C3]** bài giảng Chương 3, slide 5–6, 14–16: phân rã, trách nhiệm, quan hệ giữa thành phần; không gọi vượt lớp.
- **[C4]** bài giảng Chương 4, slide 4–21, 23–27: đúng đắn, tiến hóa, hiệu quả; PK/FK; THAMSO độc lập; chuẩn hóa theo phụ thuộc hàm.
- **[C5]** bài giảng Chương 5, slide 8–10, 28–32, 54–65: quen thuộc, nhất quán, phục hồi, phản hồi lỗi; màn hình phải có control và biến cố/xử lý.

Toàn bộ 6 tệp trong ba thư mục con đã được lưu nguyên bản. Công thức Word được đọc cả phần OMML; ví dụ giá mua **>0**, giá DV **>=0**, số lượng dịch vụ **nguyên >=1**, ngày hẹn **>=ngày lập**. Không suy đoán từ bản trích xuất làm mất biểu thức toán.

## UC → bảng → màn hình → owner

| UC / căn cứ | Dữ liệu ghi | Dữ liệu đọc / trường tính | UI / owner UI | Owner Data |
|---|---|---|---|---|
| UC01 / BM1-QĐ1 / BC §2.4.1 | PHIEU_BAN_HANG, CT_PHIEU_BAN; SAN_PHAM.so_luong_ton | KHACH_HANG, SAN_PHAM → LOAI_SAN_PHAM → DON_VI_TINH; ROUND(giá mua×(1+LN/100),0) | UI03 / Tú | Nguyên; Hoàng: danh mục |
| UC02 / BM2-QĐ2 / §2.4.2 | PHIEU_MUA_HANG, CT_PHIEU_MUA; SAN_PHAM.so_luong_ton, don_gia_mua | NHA_CUNG_CAP; SP/loại/ĐVT; tổng dòng | UI04 / Tú | Nguyên; Hoàng: danh mục |
| UC03 / BM3-QĐ3 / §2.4.3 | PHIEU_DICH_VU, CT_PHIEU_DICH_VU | KHACH_HANG, LOAI_DICH_VU, THAM_SO; giá DV+phí; kiểm cọc theo từng dòng | UI05 / Tuyền | Phúc; Hoàng: KH/loại DV |
| UC04 / BM4-QĐ4 / §2.4.4 | Tất toán + trạng thái dòng/phiếu khi xác nhận giao | Tra cứu SAN_PHAM, LOAI_SAN_PHAM, DON_VI_TINH; phiếu DV/KH/chi tiết; trạng thái toàn phiếu | UI06–08 / Tuyền | Phúc; Nguyên: nguồn tồn; Hoàng: danh mục |
| UC05 / BM5 / §2.4.5 | Không ghi bảng báo cáo | SAN_PHAM.ngay_ap_dung_ton_dau, so_luong_ton_ban_dau + tổng mua/bán; kỳ [đầu tháng, đầu tháng sau) | UI09 / Tú | Nguyên; Hoàng: mốc tồn |
| UC06 / §2.4.6, Bảng 2.8 | 6 danh mục; cập nhật trang_thai=0 khi ngừng | Các FK; chỉ đọc tồn khi sửa; thông tin nhanh KH/NCC theo quyền hẹp | UI10 / Tú; thêm nhanh UI03–05 | Hoàng |
| UC07 / §2.4.7 | NGUOI_DUNG | NHOM_NGUOI_DUNG; mật khẩu băm; không tự khóa chính mình | UI11 / Tuyền | Phúc |
| UC08 / §2.4.8 | NHOM_NGUOI_DUNG, PHAN_QUYEN | QUYEN; nhóm >=1 quyền; không xóa nhóm còn user | UI12 / Tuyền | Phúc |
| UC09 / §2.4.9 | Phiên trong bộ nhớ; không thêm bảng phiên | NGUOI_DUNG, NHOM_NGUOI_DUNG, PHAN_QUYEN, QUYEN | UI01–02 / Tú | Phúc |
| UC10 / §2.4.10 | LOAI_SAN_PHAM.ty_le_loi_nhuan, ma_dvt; LOAI_DICH_VU.don_gia_dv; THAM_SO.gia_tri_so | Đối tượng đang hoạt động, kiểm tồn/chứng từ trước đổi ĐVT; không sửa phiếu cũ | UI13 / Tuyền | Hoàng: 3 field danh mục; Phúc: THAM_SO |

100% UC có owner Data và UI. Hoàng điều phối tích hợp; không thay vai trò owner của Nguyên/Phúc. Bảng ownership chi tiết: `../handover/owner-map.md`.

## Từ biểu mẫu sang thiết kế

| Biểu mẫu | Trường nhập/chọn | Trường tính/hiển thị | Nơi lưu |
|---|---|---|---|
| BM1 | KH; ngày; SP; SL | SĐT; loại; ĐVT; đơn giá bán; thành tiền; tổng | Header + CT_PHIEU_BAN; giá chốt tại dòng |
| BM2 | NCC; ngày; SP; SL; giá mua>0 | Địa chỉ/SĐT; loại/ĐVT; thành tiền; tổng | Header + CT_PHIEU_MUA; cập nhật giá mua/tồn SP |
| BM3 | KH; ngày; loại DV; phí riêng; SL nguyên; cọc; ngày hẹn | Giá DV; giá tính; tiền dòng; còn lại; tổng/trạng thái | Header + CT_PHIEU_DICH_VU; STT phân biệt dòng |
| BM4 | Tiêu chí tìm; số phiếu/dòng khi giao | STT; số phiếu; ngày; KH; tổng; đã trả; còn lại; trạng thái | Đọc phiếu DV/chi tiết/KH; chỉ ghi khi giao |
| BM5 | Tháng, năm | STT; SP; tồn đầu; mua; bán; tồn cuối; ĐVT | Query, không có BAO_CAO_TON_KHO |

STT của BM1/BM2/BM4/BM5 là số thứ tự trình bày, không phải một bảng mới. STT của chi tiết DV là thành phần khóa theo Hình 2.43. Số điện thoại/địa chỉ trên phiếu được đọc từ đối tác; khóa giữ liên kết lịch sử nhưng không đóng băng nội dung liên hệ khi đối tác đổi địa chỉ. Snapshot thông tin in là mở rộng cần nhóm duyệt nếu có yêu cầu.

## Tính đúng đắn – tiến hóa – hiệu quả theo C4

| Yêu cầu | Đúng đắn | Tiến hóa | Hiệu quả / nhất quán |
|---|---|---|---|
| Bán/mua | Header/chi tiết, FK, SL>0, giá, tồn, phiếu không rỗng | Loại/ĐVT/LN trong danh mục; giá lịch sử tại dòng | Tồn hiện tại lưu có chủ đích; cập nhật cùng transaction |
| Dịch vụ/giao | Cọc từng dòng; STT; ngày hẹn; đủ tiền mới giao | Giá DV trong danh mục; tỷ lệ chung trong THAM_SO | Lưu tổng/trạng thái cùng transaction; không tính lại lịch sử |
| BM5 | Mốc tồn ban đầu/ngày tạo; không nhân đôi JOIN | Không hardcode danh sách SP/ĐVT | Tổng hợp riêng mua/bán; chỉ mục ngày/SP |
| Quyền/danh mục | Nhóm–quyền n–n qua PHAN_QUYEN; xóa mềm | Thêm nhóm/quyền/danh mục bằng dữ liệu | BLL kiểm quyền mọi lệnh, UI chỉ phản hồi sớm |

## Khoảng thiếu đã xử lý và giới hạn nguồn

ERD trong Word là ảnh; đã đối chiếu trực quan Hình 2.41–2.44, không chỉ dựa vào text. Chi tiết đối chiếu đủ 17 bảng ở `source-audit.md`. Thư mục Drive không chứa repository, Figma, link Trello hay các script module hiện hành của các bạn. Vì vậy có thể kết luận **chưa thấy trong bộ nguồn này**, không kết luận nhóm chưa làm ở nơi khác. Đã bổ sung DFD và kiến trúc local phục vụ bàn giao; chưa công bố thay mặt nhóm.
