"""Wait briefly for the local web application to start listening."""
from time import monotonic, sleep
from urllib.error import HTTPError, URLError
from urllib.request import urlopen
import sys


def wait_for_http(url, timeout=45):
    deadline = monotonic() + timeout
    last_error = None
    while monotonic() < deadline:
        try:
            with urlopen(url, timeout=2) as response:
                if response.status == 200:
                    return
                last_error = f"HTTP {response.status}"
        except (HTTPError, URLError, OSError, TimeoutError) as error:
            last_error = str(error)
        sleep(min(0.5, max(0, deadline - monotonic())))
    raise RuntimeError(f"Web chưa sẵn sàng sau {timeout} giây: {last_error}")


if __name__ == '__main__':
    try:
        wait_for_http(sys.argv[1])
        print('Ứng dụng đã sẵn sàng nhận kết nối HTTP.')
    except (IndexError, RuntimeError) as error:
        print(f'Không thể kiểm tra ứng dụng: {error}', file=sys.stderr)
        sys.exit(1)
