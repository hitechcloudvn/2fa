"""Tạo tệp mẫu cho bộ kiểm thử nhập dữ liệu, bằng các thư viện mã hoá độc lập với mã Dart.

    pip install pynacl cryptography argon2-cffi && python3 tool/make_fixtures.py
"""
import base64, hashlib, hmac, json, os, sqlite3, struct, uuid
from pathlib import Path
from argon2.low_level import Type, hash_secret_raw
from cryptography.hazmat.primitives import padding
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from nacl import bindings as na

OUT = Path(__file__).parent.parent / "test/fixtures"
PW = "mật khẩu 123"
P = PW.encode()
SEC = "JBSWY3DPEHPK3PXP"
b64 = lambda b: base64.b64encode(b).decode()


def save(name, data):
    (OUT / name).write_bytes(data if isinstance(data, bytes) else (data if isinstance(data, str) else json.dumps(data)).encode())


# Aegis
db = {"version": 3, "groups": [{"uuid": "g1", "name": "Công việc"}], "entries": [
    {"type": "totp", "uuid": str(uuid.uuid4()), "name": "an@hitechcloud.vn", "issuer": "GitHub", "note": "ghi chú", "favorite": True,
     "icon": None, "groups": ["g1"], "info": {"secret": SEC, "algo": "SHA256", "digits": 8, "period": 60}},
    {"type": "hotp", "uuid": str(uuid.uuid4()), "name": "bank", "issuer": "Bank", "note": "", "favorite": False, "icon": None,
     "groups": [], "info": {"secret": SEC, "algo": "SHA1", "digits": 6, "counter": 7}},
    {"type": "steam", "uuid": str(uuid.uuid4()), "name": "gamer", "issuer": "Steam", "note": "", "favorite": False, "icon": None,
     "groups": [], "info": {"secret": SEC, "algo": "SHA1", "digits": 5, "period": 30}},
    {"type": "yandex", "uuid": str(uuid.uuid4()), "name": "ya", "issuer": "Yandex", "note": "", "favorite": False, "icon": None,
     "groups": [], "info": {"secret": SEC, "algo": "SHA256", "digits": 8, "period": 30, "pin": "1234"}}]}
save("aegis_plain.json", {"version": 1, "header": {"slots": None, "params": None}, "db": db})
master, salt, n1, n2 = os.urandom(32), os.urandom(32), os.urandom(12), os.urandom(12)
kek = hashlib.scrypt(P, salt=salt, n=32768, r=8, p=1, maxmem=1 << 27, dklen=32)
wrapped, enc = AESGCM(kek).encrypt(n1, master, None), AESGCM(master).encrypt(n2, json.dumps(db).encode(), None)
save("aegis_encrypted.json", {"version": 1, "header": {"slots": [
    {"type": 2, "uuid": "x", "key": "00" * 32, "key_params": {"nonce": "00" * 12, "tag": "00" * 16}},
    {"type": 1, "uuid": "y", "key": wrapped[:-16].hex(), "key_params": {"nonce": n1.hex(), "tag": wrapped[-16:].hex()},
     "n": 32768, "r": 8, "p": 1, "salt": salt.hex(), "repaired": True}],
    "params": {"nonce": n2.hex(), "tag": enc[-16:].hex()}}, "db": b64(enc[:-16])})

# 2FAS
services = [{"name": "GitHub", "secret": SEC, "groupId": "g1", "otp": {"label": "GitHub:an", "account": "an", "issuer": "GitHub",
             "digits": 6, "period": 30, "algorithm": "SHA1", "counter": 0, "tokenType": "TOTP", "source": "Link"}},
            {"name": "Tự nhập", "secret": SEC, "otp": {"tokenType": "TOTP", "source": "Manual"}}]
groups = [{"id": "g1", "name": "Công việc", "isExpanded": True}]
save("2fas_plain.2fas", {"services": services, "groups": groups, "schemaVersion": 4, "updatedAt": 1})
salt, iv = os.urandom(256), os.urandom(12)
k = hashlib.pbkdf2_hmac("sha256", P, salt, 10000)
save("2fas_encrypted.2fas", {"services": [], "groups": groups, "schemaVersion": 4,
     "servicesEncrypted": ":".join(map(b64, (AESGCM(k).encrypt(iv, json.dumps(services).encode(), None), salt, iv)))})

# Ente Auth. Văn bản dài hơn 64 byte nhiều lần để đi qua nhiều khối ChaCha.
from urllib.parse import quote
disp = quote(json.dumps({"pinned": True, "trashed": False, "tags": ["Công việc"], "note": "hi"}))
gone = quote(json.dumps({"trashed": True}))
text = (f"otpauth://totp/GitHub:an%40x.vn?secret={SEC}&issuer=GitHub&algorithm=SHA1&digits=6&period=30&codeDisplay={disp}\n"
        f"otpauth://totp/Old:x?secret={SEC}&issuer=Old&codeDisplay={gone}\n"
        f"otpauth://steam/Steam:g?secret={SEC}&issuer=Steam&algorithm=sha1&digits=5&period=30")
salt = os.urandom(16)
key = hash_secret_raw(P, salt, 2, 8192, 1, 32, Type.ID)
st = na.crypto_secretstream_xchacha20poly1305_state()
head = na.crypto_secretstream_xchacha20poly1305_init_push(st, key)
ct = na.crypto_secretstream_xchacha20poly1305_push(st, text.encode(), None, na.crypto_secretstream_xchacha20poly1305_TAG_FINAL)
save("ente_encrypted.txt", {"version": 1, "kdfParams": {"memLimit": 8192 * 1024, "opsLimit": 2, "salt": b64(salt)},
                            "encryptedData": b64(ct), "encryptionNonce": b64(head)})
save("ente_plain.txt", text)

# Bitwarden
bw = {"encrypted": False, "folders": [{"id": "f1", "name": "Công việc"}], "items": [
    {"name": "GitHub", "folderId": "f1", "favorite": True, "login": {"username": "an", "password": "KHONG-DUOC-GIU", "totp": f"otpauth://totp/GitHub:an?secret={SEC}&issuer=GitHub"}},
    {"name": "Raw", "folderId": None, "favorite": False, "login": {"username": "b", "totp": "jbsw y3dp ehpk 3pxp"}},
    {"name": "Steam", "folderId": None, "favorite": False, "login": {"username": "g", "totp": f"steam://{SEC}"}},
    {"name": "Không 2FA", "folderId": None, "favorite": False, "login": {"username": "c", "totp": None}}]}
save("bitwarden_plain.json", bw)
for kdf in (0, 1):
    salt = b64(os.urandom(16))
    if kdf == 0:
        base = hashlib.pbkdf2_hmac("sha256", P, salt.encode(), 100000)
    else:
        base = hash_secret_raw(P, hashlib.sha256(salt.encode()).digest(), 2, 16 * 1024, 2, 32, Type.ID)
    ex = lambda info: hmac.new(base, info + b"\x01", hashlib.sha256).digest()
    def encstr(t):
        iv, pad = os.urandom(16), padding.PKCS7(128).padder()
        e = Cipher(algorithms.AES(ex(b"enc")), modes.CBC(iv)).encryptor()
        ct = e.update(pad.update(t) + pad.finalize()) + e.finalize()
        return "2." + "|".join(map(b64, (iv, ct, hmac.new(ex(b"mac"), iv + ct, hashlib.sha256).digest())))
    save(f"bitwarden_encrypted_{kdf}.json", {"encrypted": True, "passwordProtected": True, "salt": salt, "kdfType": kdf,
         "kdfIterations": 100000 if kdf == 0 else 2, "kdfMemory": 16, "kdfParallelism": 2,
         "encKeyValidation_DO_NOT_EDIT": encstr(b"x"), "data": encstr(json.dumps(bw).encode())})

# andOTP
ao = [{"secret": SEC, "issuer": "GitHub", "label": "an", "digits": 6, "type": "TOTP", "algorithm": "SHA1", "period": 30, "tags": ["Công việc"]},
      {"secret": SEC, "issuer": "Bank", "label": "b", "digits": 8, "type": "HOTP", "algorithm": "SHA512", "counter": 3, "tags": []}]
save("andotp_plain.json", ao)
it, salt, iv = 150123, os.urandom(12), os.urandom(12)
save("andotp_encrypted.json.aes", struct.pack(">I", it) + salt + iv
     + AESGCM(hashlib.pbkdf2_hmac("sha1", P, salt, it, 32)).encrypt(iv, json.dumps(ao).encode(), None))

save("raivo.json", [{"issuer": "GitHub", "account": "an", "secret": SEC, "algorithm": "SHA1", "digits": "6", "kind": "TOTP", "timer": "30", "counter": "0", "pinned": "true", "iconType": "", "iconValue": ""}])
save("lastpass.json", {"version": 3, "accounts": [{"accountID": "1", "issuerName": "GitHub", "originalIssuerName": "github", "userName": "an", "originalUserName": "an", "secret": SEC, "timeStep": 30, "digits": 6, "algorithm": "SHA1"}], "folders": []})
save("proton.json", {"version": 1, "entries": [{"id": "1", "content": {"uri": f"otpauth://totp/an?secret={SEC}&issuer=GitHub&algorithm=SHA1&digits=6&period=30", "entry_type": "Totp", "name": "an"}, "note": "n"}]})
save("stratum.json", {"Authenticators": [{"Type": 2, "Icon": "github", "Issuer": "GitHub", "Username": "an", "Secret": SEC, "Pin": None, "Algorithm": 1, "Digits": 6, "Period": 30, "Counter": 0, "Ranking": 0}], "Categories": [{"Id": "c1", "Name": "Công việc", "Ranking": 0}], "AuthenticatorCategories": [{"CategoryId": "c1", "AuthenticatorSecret": SEC, "Ranking": 0}]})
signed = [b - 256 if b > 127 else b for b in base64.b32decode(SEC)]
save("freeotp_plus.json", {"tokenOrder": ["GitHub:an"], "tokens": [{"algo": "SHA1", "counter": 0, "digits": 6, "issuerExt": "GitHub", "issuerInt": "GitHub", "label": "an", "period": 30, "secret": signed, "type": "TOTP"}]})
save("apple.csv", f'Title,URL,Username,Password,Notes,OTPAuth\n"GitHub, Inc",https://github.com,an,"p""w","nhiều\ndòng",otpauth://totp/GitHub:an?secret={SEC}&issuer=GitHub\nKhông,https://x,b,p,,\n')

# SQLite: Microsoft Authenticator và Google Authenticator. Trang nhỏ và nhiều dòng để có trang nhánh và trang tràn.
def sqlite(name, page, ddl, insert, rows):
    f = OUT / name
    f.unlink(missing_ok=True)
    d = sqlite3.connect(f)
    d.execute(f"pragma page_size={page}")
    d.execute("create table android_metadata (locale text)")
    d.execute(ddl)
    d.executemany(insert, rows)
    d.commit(); d.close()
sqlite("PhoneFactor", 512, "CREATE TABLE accounts (_id integer primary key autoincrement, group_key text not null, name text not null, username text not null, paws_url text, oath_secret_key text, encrypted_oath_secret_key text default (''), account_type integer not null default 0, primary_key_note text, unique (name, username))",
       "insert into accounts (group_key,name,username,oath_secret_key,account_type,primary_key_note) values (?,?,?,?,?,?)",
       [("", "Microsoft", "an@outlook.com", b64(base64.b32decode(SEC)), 1, "x" * 3000), ("", "Công ty", "an@congty.vn", "", 2, None)]
       + [("", f"GitHub {i}", f"user{i}", SEC, 0, None) for i in range(60)])
sqlite("google.db", 4096, "CREATE TABLE accounts (_id INTEGER PRIMARY KEY, email TEXT NOT NULL, secret TEXT NOT NULL, counter INTEGER DEFAULT 0, type INTEGER, provider INTEGER DEFAULT 0, issuer TEXT DEFAULT NULL, original_name TEXT DEFAULT NULL)",
       "insert into accounts (email,secret,counter,type,issuer) values (?,?,?,?,?)",
       [("GitHub:an", SEC, 0, 0, "GitHub"), ("bank", SEC, 9, 1, None)])
print("ok", len(list(OUT.iterdir())))
