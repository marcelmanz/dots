import base64
import hashlib
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

import requests
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import padding

ROUTER = os.environ.get("ROUTER_URL", "http://192.168.1.1")
RBW_ENTRY = os.environ.get("ROUTER_RBW_ENTRY", "F8748")
DEFAULT_USERNAME = "user"

ROUTER_PUBLIC_KEY = b"""-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAodPTerkUVCYmv28SOfRV
7UKHVujx/HjCUTAWy9l0L5H0JV0LfDudTdMNPEKloZsNam3YrtEnq6jqMLJV4ASb
1d6axmIgJ636wyTUS99gj4BKs6bQSTUSE8h/QkUYv4gEIt3saMS0pZpd90y6+B/9
hZxZE/RKU8e+zgRqp1/762TB7vcjtjOwXRDEL0w71Jk9i8VUQ59MR1Uj5E8X3WIc
fYSK5RWBkMhfaTRM6ozS9Bqhi40xlSOb3GBxCmliCifOJNLoO9kFoWgAIw5hkSIb
GH+4Csop9Uy8VvmmB+B3ubFLN35qIa5OG5+SDXn4L7FeAA5lRiGxRi8tsWrtew8w
nwIDAQAB
-----END PUBLIC KEY-----"""


def rbw_field(*args):
    return subprocess.run(
        ["rbw", "get", *args, RBW_ENTRY],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.rstrip("\n")


def check_header(body):
    public_key = serialization.load_pem_public_key(ROUTER_PUBLIC_KEY)
    digest = hashlib.sha256(body.encode()).hexdigest()
    encrypted = public_key.encrypt(digest.encode(), padding.PKCS1v15())
    return base64.b64encode(encrypted).decode()


class Router:
    def __init__(self):
        self.http = requests.Session()
        self.session_token = ""

    def get(self, path):
        response = self.http.get(ROUTER + path, timeout=10)
        response.raise_for_status()
        return response.text

    def refresh_session_token(self, text):
        match = re.search(r'_sessionTmpToken = "([^"]*)"', text) or re.search(
            r'"sess_token"\s*:\s*"([^"]*)"', text
        )
        if match:
            self.session_token = match.group(1).encode().decode("unicode_escape")

    def login(self):
        self.get("/")
        entry = json.loads(self.get("/?_type=loginData&_tag=login_entry"))
        self.session_token = entry.get("sess_token", "")
        if entry.get("lockingTime", 0):
            sys.exit(f"login locked for {entry['lockingTime']}s, not trying")
        random_value = ET.fromstring(self.get("/?_type=loginData&_tag=login_token")).text or ""
        try:
            username = rbw_field("--field", "username") or DEFAULT_USERNAME
        except subprocess.CalledProcessError:
            username = DEFAULT_USERNAME
        hashed_password = hashlib.sha256((rbw_field() + random_value).encode()).hexdigest()
        response = self.http.post(
            ROUTER + "/?_type=loginData&_tag=login_entry",
            data={
                "Password": hashed_password,
                "Username": username,
                "_sessionTOKEN": self.session_token,
                "action": "login",
            },
            timeout=10,
        )
        result = response.json()
        if not result.get("login_need_refresh"):
            sys.exit(f"login failed: {result.get('loginErrMsg') or result}")
        self.refresh_session_token(self.get("/"))

    def logout(self):
        self.http.post(
            ROUTER + "/?_type=loginData&_tag=logout_entry",
            data={"IF_LogOff": "1", "_sessionTOKEN": self.session_token},
            timeout=10,
        )

    def post(self, path, fields):
        body = "&".join(
            f"{key}={requests.utils.quote(value, safe='')}" for key, value in fields
        )
        body += "&_sessionTOKEN=" + self.session_token
        response = self.http.post(
            ROUTER + path,
            data=body,
            headers={
                "Check": check_header(body),
                "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
            },
            timeout=15,
        )
        response.raise_for_status()
        self.refresh_session_token(response.text)
        return response.text


USAGE = """usage:
  router.py login                       test the login, then log out
  router.py get <path>...               GET pages, e.g. "/?_type=menuData&_tag=..."
  router.py post <path> key=value...    POST a change with the Check header"""


def main():
    if len(sys.argv) < 2:
        sys.exit(USAGE)
    command, arguments = sys.argv[1], sys.argv[2:]
    router = Router()
    router.login()
    try:
        if command == "login":
            print("login ok")
        elif command == "get" and arguments:
            for path in arguments:
                print(f"===== {path}")
                print(router.get(path))
        elif command == "post" and len(arguments) >= 1:
            fields = [argument.split("=", 1) for argument in arguments[1:]]
            print(router.post(arguments[0], fields))
        else:
            sys.exit(USAGE)
    finally:
        router.logout()


if __name__ == "__main__":
    main()
