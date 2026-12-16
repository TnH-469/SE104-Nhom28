using System.Data;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using Microsoft.Data.SqlClient;

sealed class Db(IConfiguration config)
{
    readonly string connectionString = config.GetConnectionString("AnhKim")
        ?? throw new InvalidOperationException("Thiếu ConnectionStrings__AnhKim.");

    public async Task<SqlConnection> Open()
    {
        var connection = new SqlConnection(connectionString);
        try { await connection.OpenAsync(); return connection; }
        catch { await connection.DisposeAsync(); throw; }
    }

    public static SqlCommand Command(SqlConnection connection, string sql, params (string Key, object? Value)[] parameters)
    {
        var command = new SqlCommand(sql, connection);
        foreach (var (key, value) in parameters)
        {
            if (value is Table table)
            {
                command.Parameters.Add(new SqlParameter(key, SqlDbType.Structured) { TypeName = table.Type, Value = table.Data });
            }
            else
            {
                command.Parameters.AddWithValue(key, value ?? DBNull.Value);
            }
        }
        return command;
    }

    public async Task<List<Row>> Read(string sql, params (string, object?)[] parameters)
    {
        await using var connection = await Open();
        await using var command = Command(connection, sql, parameters);
        await using var reader = await command.ExecuteReaderAsync();
        var rows = new List<Row>();
        while (await reader.ReadAsync())
        {
            var row = new Row();
            for (var i = 0; i < reader.FieldCount; i++)
                row.Add(reader.GetName(i), reader.IsDBNull(i) ? null : reader.GetValue(i));
            rows.Add(row);
        }
        return rows;
    }

    public async Task<object?> Run(string sql, params (string, object?)[] parameters)
    {
        await using var connection = await Open();
        await using var command = Command(connection, sql, parameters);
        return await command.ExecuteScalarAsync();
    }

    // A request key, its fingerprint and its receipt commit together with the posting.
    public async Task<int> RunOnce(Guid key, int actor, string kind, byte[] fingerprint,
        string sql, params (string, object?)[] parameters)
    {
        await using var connection = await Open();
        await using var tx = (SqlTransaction)await connection.BeginTransactionAsync();
        await using var lookup = Command(connection, """
            DECLARE @result int;
            EXEC @result=sys.sp_getapplock @Resource=@resource, @LockMode='Exclusive',
                @LockOwner='Transaction', @LockTimeout=10000;
            IF @result<0 THROW 51120,N'Không thể khóa yêu cầu. Vui lòng kiểm tra rồi thử lại.',1;
            SELECT ma_nguoi_dung,loai_phieu,dau_noi_dung,so_phieu
            FROM dbo.YEU_CAU_LAP_PHIEU WITH(UPDLOCK,HOLDLOCK) WHERE ma_yeu_cau=@key;
            """, ("@resource", "AnhKim:Phieu:" + key.ToString("D")), ("@key", key));
        lookup.Transaction = tx;
        int? previous = null;
        await using (var reader = await lookup.ExecuteReaderAsync())
        {
            if (await reader.ReadAsync())
            {
                if (reader.GetInt32(0) != actor || reader.GetString(1) != kind ||
                    !CryptographicOperations.FixedTimeEquals((byte[])reader.GetValue(2), fingerprint))
                    throw new InvalidDataException("Mã yêu cầu đã được dùng cho nội dung khác. Hãy lập phiếu mới.");
                previous = reader.GetInt32(3);
            }
        }
        if (previous is not null)
        {
            await tx.CommitAsync();
            return previous.Value;
        }
        await using var post = Command(connection, sql, parameters);
        post.Transaction = tx;
        var result = await post.ExecuteScalarAsync();
        if (result is null || result is DBNull) throw new InvalidDataException("Không nhận được số phiếu đã lưu.");
        var receipt = Convert.ToInt32(result);
        await using var save = Command(connection, """
            INSERT dbo.YEU_CAU_LAP_PHIEU(ma_yeu_cau,ma_nguoi_dung,loai_phieu,dau_noi_dung,so_phieu)
            VALUES(@key,@actor,@kind,@fingerprint,@receipt);
            """, ("@key",key),("@actor",actor),("@kind",kind),("@fingerprint",fingerprint),("@receipt",receipt));
        save.Transaction = tx;
        await save.ExecuteNonQueryAsync();
        await tx.CommitAsync();
        return receipt;
    }

    public async Task Initialize(string root)
    {
        var builder = new SqlConnectionStringBuilder(connectionString);
        if (builder.InitialCatalog != "AnhKimDemo")
            throw new InvalidOperationException("Khởi tạo demo chỉ dành cho CSDL AnhKimDemo.");
        await using var connection = await Open();
        await using var transaction = (SqlTransaction)await connection.BeginTransactionAsync();
        await using var check = Command(connection, """
            DECLARE @lock int;
            EXEC @lock=sp_getapplock @Resource='AnhKimDemo-init',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
            IF @lock < 0 THROW 51100,N'Khong the khoa khoi tao.',1;
            SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0;
            """);
        check.Transaction = transaction;
        if (Convert.ToInt32(await check.ExecuteScalarAsync()) != 0)
            throw new InvalidOperationException("CSDL đã có bảng. Dừng khởi tạo để bảo toàn dữ liệu.");
        foreach (var path in new[] { "schema.sql", "modules/services-security.sql", "posting.sql", "sale-price-check.sql", "service-price-check.sql", "request-dedup.sql", "web.sql", "seed.sql" })
        {
            var source = await File.ReadAllTextAsync(Path.Combine(root, "database", path));
            foreach (var batch in Regex.Split(source, @"^\s*GO\s*$", RegexOptions.Multiline | RegexOptions.IgnoreCase))
            {
                if (string.IsNullOrWhiteSpace(batch)) continue;
                await using var command = Command(connection, batch);
                command.Transaction = transaction;
                await command.ExecuteNonQueryAsync();
            }
        }
        await transaction.CommitAsync();
    }
}

sealed class Row : Dictionary<string, object?> { }
sealed record Table(string Type, DataTable Data)
{
    public static Table Create(string type, params (string Name, Type Kind)[] columns)
    {
        var data = new DataTable();
        foreach (var (name, kind) in columns) data.Columns.Add(name, kind);
        return new Table(type, data);
    }
}
