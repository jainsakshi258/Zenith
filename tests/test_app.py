import json
import threading
import unittest
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer

from app.main import Handler


class HealthEndpointTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()
        cls.port = cls.server.server_address[1]

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join()

    def test_healthz_returns_200_and_json(self) -> None:
        connection = HTTPConnection("127.0.0.1", self.port)
        connection.request("GET", "/healthz")
        response = connection.getresponse()
        self.assertEqual(response.status, 200)
        self.assertEqual(json.loads(response.read()), {"status": "ok"})
        connection.close()

    def test_unknown_route_returns_404(self) -> None:
        connection = HTTPConnection("127.0.0.1", self.port)
        connection.request("GET", "/missing")
        response = connection.getresponse()
        self.assertEqual(response.status, 404)
        connection.close()


if __name__ == "__main__":
    unittest.main()
