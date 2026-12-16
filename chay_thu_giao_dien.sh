#!/usr/bin/env bash
# Isolated UI integration demo. No existing database or volume is removed.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
export COMPOSE_PROJECT_NAME=nhom28-anhkim-ui-tich-hop
if [ ! -e .env ]; then
  umask 077
  python3 - <<'PY'
from pathlib import Path
from secrets import token_hex
path = Path('.env')
with path.open('x', encoding='utf-8') as file:
    file.write('ANHKIM_SA_PASSWORD=AKa1!' + token_hex(20) + '\nANHKIM_PORT=58082\n')
PY
fi
docker compose up -d --wait db
docker compose exec -T db sh -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b' <<'SQL'
IF DB_ID(N'AnhKimDemo') IS NULL
BEGIN
    CREATE DATABASE AnhKimDemo;
    ALTER DATABASE AnhKimDemo SET READ_COMMITTED_SNAPSHOT ON;
END
GO
SQL
tables=$(docker compose exec -T db sh -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -d AnhKimDemo -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0;"' | tr -d '[:space:]')
if ! [[ "$tables" =~ ^[0-9]+$ ]]; then
  printf 'Không xác định được trạng thái CSDL; dừng để giữ dữ liệu.\n' >&2
  exit 1
fi
if [ "$tables" != 0 ]; then
  guard=$(docker compose exec -T db sh -c 'exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -d AnhKimDemo -h -1 -W -Q "$1"' sh "SET NOCOUNT ON; SELECT CASE WHEN OBJECT_ID(N'dbo.YEU_CAU_LAP_PHIEU', N'U') IS NULL THEN 0 ELSE 1 END;" | tr -d '[:space:]')
  if [ "$guard" != 1 ]; then
    printf 'CSDL này thuộc phiên bản cũ. Dừng để giữ dữ liệu. Dùng bản sao lưu và quy trình nâng cấp riêng hoặc chạy trên máy khác với volume mới.\n' >&2
    exit 1
  fi
fi
docker compose build web
if [ "$tables" = 0 ]; then
  docker compose run --rm --no-deps web --init
else
  printf 'CSDL đã có %s bảng; giữ nguyên và không khởi tạo lại.\n' "$tables"
fi
docker compose up -d --no-deps web
docker compose ps
endpoint=$(docker compose port web 8080)
python3 scripts/wait_http.py "http://${endpoint}/login"
printf 'Mở ứng dụng tại http://%s.\n' "$endpoint"
