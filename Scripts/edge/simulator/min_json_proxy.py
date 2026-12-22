"""mitmproxy addon: answers for min.json with what /tmp/edge/control.json says; everything else passes through."""
import asyncio
import json
import time

from mitmproxy import http

DIR = "/tmp/edge"
APP_HOSTS = ("raw.githubusercontent.com", "vault.edgeitky.com")


def control():
    with open(f"{DIR}/control.json") as f:
        return json.load(f)


def log(line):
    with open(f"{DIR}/requests.log", "a") as f:
        f.write(f"{line} t={time.time():.1f}\n")


class MinJson:
    def http_connect(self, flow):
        if flow.request.host in APP_HOSTS and control().get("offline"):
            log(f"REFUSED {flow.request.host}")
            flow.response = http.Response.make(502, "offline test")
        elif flow.request.host in APP_HOSTS:
            log(f"CONNECT {flow.request.host}")

    async def request(self, flow):
        if not flow.request.path.endswith("/app-min/min.json"):
            return
        c = control()
        log("ASKED")
        if c.get("offline"):
            flow.kill()
        elif not c.get("real"):
            await asyncio.sleep(c.get("delay", 0))
            flow.response = http.Response.make(c.get("status", 200), c["body"], {"Content-Type": "text/plain"})

    def error(self, flow):
        log(f"ERROR {flow.request.pretty_host} {flow.error}")

    def tls_failed_client(self, data):
        log(f"TLS FAILED {data.context.client.sni} {data.conn.error}")

    def response(self, flow):
        if flow.request.path.endswith("/app-min/min.json"):
            log(f"GET MIN {flow.response.status_code} {' '.join(flow.response.get_text().split())}")


addons = [MinJson()]
