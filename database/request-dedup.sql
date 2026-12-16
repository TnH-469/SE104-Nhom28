-- Additive migration. Used only by the web's transaction-safe request replay guard.
IF OBJECT_ID(N'dbo.YEU_CAU_LAP_PHIEU', N'U') IS NULL
BEGIN
 CREATE TABLE dbo.YEU_CAU_LAP_PHIEU (
  ma_yeu_cau uniqueidentifier NOT NULL CONSTRAINT PK_YEU_CAU_LAP_PHIEU PRIMARY KEY,
  ma_nguoi_dung int NOT NULL,
  loai_phieu varchar(7) NOT NULL,
  dau_noi_dung binary(32) NOT NULL,
  so_phieu int NOT NULL,
  thoi_gian_utc datetime2(3) NOT NULL CONSTRAINT DF_YEU_CAU_LAP_PHIEU_UTC DEFAULT SYSUTCDATETIME(),
  CONSTRAINT CK_YEU_CAU_LAP_PHIEU_LOAI CHECK (loai_phieu IN ('buy','sell','service')),
  CONSTRAINT FK_YEU_CAU_LAP_PHIEU_NGUOI_DUNG FOREIGN KEY (ma_nguoi_dung) REFERENCES dbo.NGUOI_DUNG(ma_nguoi_dung)
 );
 CREATE INDEX IX_YEU_CAU_LAP_PHIEU_thoi_gian_utc ON dbo.YEU_CAU_LAP_PHIEU(thoi_gian_utc);
END;
GO
