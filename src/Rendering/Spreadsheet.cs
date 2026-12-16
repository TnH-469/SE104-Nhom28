using System.Globalization;
using System.IO.Compression;
using System.Xml;

static class Spreadsheet
{
    const string MainNs = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
    static readonly string[] Headings = ["STT", "Sản phẩm", "Tồn đầu", "Mua vào", "Bán ra", "Tồn cuối", "Đơn vị tính"];
    static readonly string[] Columns = ["STT", "SanPham", "TonDau", "MuaVao", "BanRa", "TonCuoi", "DonViTinh"];

    public static byte[] Create(IReadOnlyList<Row> rows)
    {
        using var memory = new MemoryStream();
        using (var archive = new ZipArchive(memory, ZipArchiveMode.Create, true))
        {
            Text(archive, "[Content_Types].xml", """
                <?xml version="1.0" encoding="utf-8"?>
                <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
                  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
                  <Default Extension="xml" ContentType="application/xml"/>
                  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
                  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
                </Types>
                """);
            Text(archive, "_rels/.rels", """
                <?xml version="1.0" encoding="utf-8"?>
                <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
                  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
                </Relationships>
                """);
            Text(archive, "xl/workbook.xml", """
                <?xml version="1.0" encoding="utf-8"?>
                <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
                  <sheets><sheet name="Tồn kho" sheetId="1" r:id="rId1"/></sheets>
                </workbook>
                """);
            Text(archive, "xl/_rels/workbook.xml.rels", """
                <?xml version="1.0" encoding="utf-8"?>
                <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
                  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
                </Relationships>
                """);

            using var stream = archive.CreateEntry("xl/worksheets/sheet1.xml").Open();
            using var xml = XmlWriter.Create(stream, new XmlWriterSettings { Encoding = new System.Text.UTF8Encoding(false) });
            xml.WriteStartDocument();
            xml.WriteStartElement("worksheet", MainNs);
            xml.WriteStartElement("sheetData", MainNs);
            WriteRow(xml, Headings.Cast<object?>());
            foreach (var row in rows)
                WriteRow(xml, Columns.Select(column => row.GetValueOrDefault(column)));
            xml.WriteEndElement();
            xml.WriteEndElement();
            xml.WriteEndDocument();
        }
        return memory.ToArray();
    }

    static void Text(ZipArchive archive, string path, string content)
    {
        using var writer = new StreamWriter(archive.CreateEntry(path).Open(), new System.Text.UTF8Encoding(false));
        writer.Write(content);
    }

    static void WriteRow(XmlWriter xml, IEnumerable<object?> cells)
    {
        xml.WriteStartElement("row", MainNs);
        foreach (var value in cells)
        {
            xml.WriteStartElement("c", MainNs);
            if (value is decimal or int or long or short)
            {
                xml.WriteElementString("v", MainNs, Convert.ToString(value, CultureInfo.InvariantCulture));
            }
            else
            {
                xml.WriteAttributeString("t", "inlineStr");
                xml.WriteStartElement("is", MainNs);
                xml.WriteElementString("t", MainNs, Convert.ToString(value, CultureInfo.InvariantCulture) ?? "");
                xml.WriteEndElement();
            }
            xml.WriteEndElement();
        }
        xml.WriteEndElement();
    }
}
