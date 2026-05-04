from flask import Flask, request, jsonify
from flask_cors import CORS
from PIL import Image, ImageDraw, ImageFont, ImageStat
import textwrap, io, base64, sqlite3, hashlib, os, secrets, time
import math, struct, zlib, re, json, zipfile

app = Flask(__name__)
CORS(app)

DB_PATH = os.path.join(os.path.dirname(__file__), 'stegdog.db')

# ── Database ───────────────────────────────────────────────────────────────────
def get_db():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn

def init_db():
    with get_db() as db:
        db.execute('''CREATE TABLE IF NOT EXISTS users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT UNIQUE NOT NULL,
            email TEXT UNIQUE NOT NULL,
            password_hash TEXT NOT NULL,
            created_at INTEGER NOT NULL
        )''')
        db.execute('''CREATE TABLE IF NOT EXISTS sessions (
            token TEXT PRIMARY KEY,
            user_id INTEGER NOT NULL,
            created_at INTEGER NOT NULL,
            FOREIGN KEY(user_id) REFERENCES users(id)
        )''')
        db.execute('''CREATE TABLE IF NOT EXISTS history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            operation TEXT NOT NULL,
            thumbnail TEXT,
            created_at INTEGER NOT NULL,
            filename TEXT,
            file_path TEXT,
            file_size_bytes INTEGER,
            image_width INTEGER,
            image_height INTEGER,
            image_mode TEXT,
            memory_bytes INTEGER,
            threats TEXT,
            bugs TEXT,
            trash TEXT,
            anomaly_score REAL,
            FOREIGN KEY(user_id) REFERENCES users(id)
        )''')
        db.commit()

init_db()

def hash_password(pw): return hashlib.sha256(pw.encode()).hexdigest()

def get_user_from_token(token):
    if not token: return None
    with get_db() as db:
        return db.execute(
            'SELECT u.* FROM users u JOIN sessions s ON u.id=s.user_id WHERE s.token=?',
            (token,)
        ).fetchone()

def make_thumbnail(img_bytes, max_size=120):
    img = Image.open(io.BytesIO(img_bytes)).convert("RGB")
    img.thumbnail((max_size, max_size))
    buf = io.BytesIO()
    img.save(buf, format='JPEG', quality=70)
    return base64.b64encode(buf.getvalue()).decode()

# ─────────────────────────────────────────────────────────────────────────────
#  IMAGE ANALYSIS ENGINE
# ─────────────────────────────────────────────────────────────────────────────
def analyze_image(img_bytes, filename=None):
    results = {
        "threats": [], "bugs": [], "trash": [],
        "memory": {}, "file_info": {}, "anomaly_score": 0.0,
    }
    raw_size = len(img_bytes)
    results["memory"]["raw_bytes"] = raw_size
    results["memory"]["raw_kb"]    = round(raw_size / 1024, 2)
    results["memory"]["raw_mb"]    = round(raw_size / (1024*1024), 4)

    try:
        img = Image.open(io.BytesIO(img_bytes))
    except Exception as e:
        results["bugs"].append(f"CORRUPT_IMAGE: Cannot open image — {e}")
        results["anomaly_score"] = 1.0
        return results

    fmt = img.format or "UNKNOWN"
    mode = img.mode
    width, height = img.size
    total_pixels = width * height

    results["file_info"] = {
        "format": fmt, "mode": mode, "width": width,
        "height": height, "total_pixels": total_pixels,
        "filename": filename or "uploaded_image",
    }

    channels = len(mode)
    decoded_bytes = total_pixels * channels
    results["memory"].update({
        "decoded_bytes": decoded_bytes,
        "decoded_kb": round(decoded_bytes/1024, 2),
        "decoded_mb": round(decoded_bytes/(1024*1024), 4),
        "channels": channels, "bits_per_channel": 8,
        "compression_ratio": round(decoded_bytes/raw_size, 2) if raw_size > 0 else 0,
    })

    score = 0.0

    # LSB steganography detection
    try:
        rgb = img.convert("RGB")
        sample = [p[0] for p in list(rgb.getdata())[:10000]]
        lsb_ratio = sum(v & 1 for v in sample) / len(sample) if sample else 0.5
        dev = abs(lsb_ratio - 0.5)
        if dev < 0.04:
            results["threats"].append(f"STEG_LSB_SUSPECTED: Red-channel LSB uniformity (ratio={lsb_ratio:.3f}) — hidden payload may be present.")
            score += 0.35
        elif dev < 0.07:
            results["threats"].append(f"STEG_LSB_POSSIBLE: Slight LSB uniformity (ratio={lsb_ratio:.3f}) — low probability of hidden data.")
            score += 0.10
    except Exception as e:
        results["bugs"].append(f"LSB_ANALYSIS_ERROR: {e}")

    # Metadata threat
    try:
        info = img.info or {}
        for k in ['comment','software','artist','copyright','description']:
            if k in info:
                val = str(info[k])
                if len(val) > 100:
                    results["threats"].append(f"METADATA_LARGE_FIELD: '{k}' is {len(val)} chars — possible hidden text.")
                    score += 0.15
                elif any(c in val for c in ['<','>','http','exec','eval','script']):
                    results["threats"].append(f"METADATA_SUSPICIOUS_CONTENT: '{k}' contains suspicious content: {val[:80]}")
                    score += 0.25
    except Exception as e:
        results["bugs"].append(f"METADATA_READ_ERROR: {e}")

    # Polyglot / embedded files
    try:
        header = img_bytes[:16]
        is_png = header[:8] == b'\x89PNG\r\n\x1a\n'
        is_jpg = header[:2] == b'\xff\xd8'
        declared = fmt.upper()
        if declared == 'PNG' and not is_png:
            results["threats"].append("POLYGLOT_MISMATCH: Declared PNG but magic bytes don't match.")
            score += 0.30
        if declared == 'JPEG' and not is_jpg:
            results["threats"].append("POLYGLOT_MISMATCH: Declared JPEG but magic bytes don't match.")
            score += 0.30
        if is_jpg:
            eoi = img_bytes.rfind(b'\xff\xd9')
            if eoi != -1 and eoi < len(img_bytes)-2:
                results["threats"].append(f"TRAILING_DATA: {len(img_bytes)-eoi-2} bytes after JPEG EOI — possible hidden archive.")
                score += 0.40
        for magic, label in [(b'PK\x03\x04','ZIP'),(b'Rar!','RAR'),(b'%PDF','PDF'),(b'MZ','EXE/PE')]:
            idx = img_bytes.find(magic, 10)
            if idx != -1:
                results["threats"].append(f"EMBEDDED_{label}: {label} signature at offset {idx} — file-within-file detected!")
                score += 0.60
    except Exception as e:
        results["bugs"].append(f"POLYGLOT_CHECK_ERROR: {e}")

    # Entropy
    try:
        counts = [0]*256
        for b in img_bytes[:8192]: counts[b] += 1
        total = sum(counts)
        ent = -sum((c/total)*math.log2(c/total) for c in counts if c>0)
        results["memory"]["byte_entropy"] = round(ent, 4)
        if ent > 7.95:
            results["threats"].append(f"HIGH_ENTROPY: Image entropy {ent:.4f}/8.0 — may contain encrypted/compressed hidden data.")
            score += 0.20
    except Exception as e:
        results["bugs"].append(f"ENTROPY_ANALYSIS_ERROR: {e}")

    # File integrity
    try:
        img.verify()
    except Exception as e:
        results["bugs"].append(f"FILE_INTEGRITY_FAIL: {e} — file may be truncated or corrupted.")
        score += 0.40

    # Aspect ratio
    if width > 0 and height > 0 and max(width,height)/min(width,height) > 20:
        results["bugs"].append(f"SUSPICIOUS_ASPECT_RATIO: {width}x{height} — extreme ratio may indicate crafted image.")
        score += 0.15

    # PNG CRC
    try:
        if fmt == "PNG":
            pos = 8
            while pos < len(img_bytes)-12:
                length = struct.unpack('>I', img_bytes[pos:pos+4])[0]
                chunk_type = img_bytes[pos+4:pos+8]
                chunk_data = img_bytes[pos+8:pos+8+length]
                stored = struct.unpack('>I', img_bytes[pos+8+length:pos+12+length])[0]
                calc   = zlib.crc32(chunk_type+chunk_data) & 0xFFFFFFFF
                if stored != calc:
                    results["bugs"].append(f"PNG_CRC_MISMATCH: Chunk '{chunk_type.decode(errors='replace')}' CRC mismatch — data corruption.")
                    score += 0.35
                    break
                pos += 12 + length
    except Exception as e:
        results["bugs"].append(f"PNG_CRC_CHECK_ERROR: {e}")

    # Visual noise
    try:
        gray = img.convert("L")
        stat = ImageStat.Stat(gray)
        stddev, mean = stat.stddev[0], stat.mean[0]
        if stddev < 2.0:
            results["trash"].append(f"NEAR_UNIFORM_IMAGE: stddev={stddev:.2f} — image appears nearly blank.")
            score += 0.15
        if mean < 5 or mean > 250:
            results["trash"].append(f"EXTREME_BRIGHTNESS: mean={mean:.1f}/255 — nearly all black or white.")
            score += 0.10
    except Exception as e:
        results["bugs"].append(f"VISUAL_NOISE_CHECK_ERROR: {e}")

    if total_pixels < 100:
        results["trash"].append(f"TINY_IMAGE: Only {total_pixels} pixels — too small for meaningful steganography.")
        score += 0.20

    try:
        if mode in ('RGB','RGBA','L'):
            colors = img.convert("RGB").getcolors(maxcolors=16)
            if colors and len(colors) <= 4:
                results["trash"].append(f"LOW_COLOR_COUNT: Only {len(colors)} unique colours — synthetic or near-blank image.")
                score += 0.10
    except Exception:
        pass

    results["anomaly_score"] = min(round(score, 4), 1.0)
    return results


# ─────────────────────────────────────────────────────────────────────────────
#  APK ANALYSIS ENGINE
# ─────────────────────────────────────────────────────────────────────────────

DANGEROUS_PERMISSIONS = {
    'android.permission.READ_CONTACTS':               ('HIGH',     'Reads all device contacts'),
    'android.permission.WRITE_CONTACTS':              ('HIGH',     'Modifies device contacts'),
    'android.permission.READ_CALL_LOG':               ('HIGH',     'Reads call history'),
    'android.permission.PROCESS_OUTGOING_CALLS':      ('HIGH',     'Intercepts outgoing calls'),
    'android.permission.RECORD_AUDIO':                ('HIGH',     'Accesses microphone — possible spyware'),
    'android.permission.CAMERA':                      ('MEDIUM',   'Accesses device camera'),
    'android.permission.ACCESS_FINE_LOCATION':        ('HIGH',     'Tracks precise GPS location'),
    'android.permission.ACCESS_COARSE_LOCATION':      ('MEDIUM',   'Tracks approximate location'),
    'android.permission.SEND_SMS':                    ('HIGH',     'Can send SMS — billing risk'),
    'android.permission.RECEIVE_SMS':                 ('HIGH',     'Reads incoming SMS — privacy risk'),
    'android.permission.READ_SMS':                    ('HIGH',     'Reads all SMS messages'),
    'android.permission.READ_EXTERNAL_STORAGE':       ('MEDIUM',   'Reads device storage files'),
    'android.permission.WRITE_EXTERNAL_STORAGE':      ('MEDIUM',   'Writes to device storage'),
    'android.permission.INSTALL_PACKAGES':            ('CRITICAL', 'Can silently install other APKs — dropper risk'),
    'android.permission.DELETE_PACKAGES':             ('HIGH',     'Can uninstall apps'),
    'android.permission.GET_ACCOUNTS':                ('MEDIUM',   'Reads user account list'),
    'android.permission.USE_CREDENTIALS':             ('HIGH',     'Uses saved account credentials'),
    'android.permission.MANAGE_ACCOUNTS':             ('HIGH',     'Manages user accounts'),
    'android.permission.AUTHENTICATE_ACCOUNTS':       ('HIGH',     'Acts as account authenticator'),
    'android.permission.INTERNET':                    ('LOW',      'Network access — required but monitor usage'),
    'android.permission.RECEIVE_BOOT_COMPLETED':      ('MEDIUM',   'Auto-starts on device boot'),
    'android.permission.CHANGE_NETWORK_STATE':        ('MEDIUM',   'Can toggle Wi-Fi / mobile data'),
    'android.permission.READ_PHONE_STATE':            ('HIGH',     'Reads IMEI, phone number, carrier info'),
    'android.permission.CALL_PHONE':                  ('HIGH',     'Makes calls without user confirmation'),
    'android.permission.SYSTEM_ALERT_WINDOW':         ('HIGH',     'Overlay on other apps — adware / phishing risk'),
    'android.permission.BIND_ACCESSIBILITY_SERVICE':  ('CRITICAL', 'Reads screen & injects input — spyware risk'),
    'android.permission.BIND_DEVICE_ADMIN':           ('CRITICAL', 'Device admin — can wipe/lock device'),
    'android.permission.NFC':                         ('MEDIUM',   'NFC chip access'),
    'android.permission.BLUETOOTH':                   ('MEDIUM',   'Bluetooth access'),
    'android.permission.VIBRATE':                     ('LOW',      'Controls device vibration'),
    'android.permission.WAKE_LOCK':                   ('LOW',      'Keeps CPU awake in background'),
}

SUSPICIOUS_STRINGS = [
    (rb'/system/bin/su',              'ROOT_PATH',      'Hardcoded root binary path'),
    (rb'chmod 777',                   'CHMOD_777',      'World-writable chmod — privilege escalation'),
    (rb'TrustAllCerts',               'SSL_BYPASS',     'SSL certificate trust bypass — MITM vulnerability'),
    (rb'ALLOW_ALL_HOSTNAME_VERIFIER', 'HOSTNAME_SKIP',  'Hostname verification disabled — MITM vulnerability'),
    (rb'DexClassLoader',              'DEX_LOAD',       'Dynamic DEX class loading — possible code injection'),
    (rb'loadLibrary',                 'NATIVE_LOAD',    'Dynamic native library loading'),
    (rb'ProcessBuilder',              'PROCESS_BUILD',  'Shell command execution via ProcessBuilder'),
    (rb'getDeviceId',                 'DEVICE_ID',      'Reads device IMEI — tracking risk'),
    (rb'getMacAddress',               'MAC_ADDR',       'Reads MAC address — device tracking'),
    (rb'getSubscriberId',             'IMSI',           'Reads IMSI — carrier tracking'),
    (rb'addJavascriptInterface',      'JS_BRIDGE',      'JavaScript-to-Java bridge — high risk if public'),
    (rb'http://',                     'HTTP_CLEAR',     'Unencrypted HTTP endpoint found — data in transit risk'),
    (rb'android.os.Debug',           'DEBUGGER_DET',   'Debugger detection — anti-analysis technique'),
    (rb'Base64.decode',               'B64_DECODE',     'Base64 decode — possible obfuscated payload'),
    (rb'Reflection',                  'REFLECTION',     'Java reflection — can bypass access controls'),
    (rb'Runtime.getRuntime',          'SHELL_EXEC',     'Shell execution via Runtime — command injection risk'),
    (rb'setJavaScriptEnabled',        'JS_ENABLED',     'JavaScript enabled in WebView'),
    (rb'getSimSerialNumber',          'SIM_ID',         'Reads SIM serial number'),
    (rb'SystemProperties.get',        'SYS_PROP',       'Reads system properties — device fingerprinting'),
]

SUSPICIOUS_LIBS = [
    ('libhide',   'ROOTKIT',   'Native hiding/rootkit library'),
    ('libinject', 'INJECTOR',  'Code injection library'),
    ('libhook',   'HOOKING',   'Function hooking library'),
    ('libdex',    'DEX_MANIP', 'Runtime DEX manipulation library'),
    ('libsu',     'ROOT_SU',   'Root/su access library'),
    ('libroot',   'ROOT_LIB',  'Root access library'),
    ('libxposed', 'XPOSED',    'Xposed framework module — can alter other apps'),
    ('libfrida',  'FRIDA',     'Frida dynamic instrumentation — analysis/bypass tool'),
]

def _entropy(data):
    if not data: return 0.0
    counts = [0]*256
    for b in data: counts[b] += 1
    total = len(data)
    return -sum((c/total)*math.log2(c/total) for c in counts if c > 0)

def _sha256(data): return hashlib.sha256(data).hexdigest()
def _md5(data):    return hashlib.md5(data).hexdigest()

def analyze_apk(apk_bytes, filename='app.apk'):
    results = {
        'file_type': 'APK',
        'filename': filename,
        'file_size_bytes': len(apk_bytes),
        'file_size_kb':   round(len(apk_bytes)/1024, 2),
        'file_size_mb':   round(len(apk_bytes)/(1024*1024), 4),
        'sha256': _sha256(apk_bytes),
        'md5':    _md5(apk_bytes),
        'entropy': round(_entropy(apk_bytes[:8192]), 4),
        'threats': [], 'bugs': [], 'trash': [],
        'permissions': [],
        'dangerous_permissions': [],
        'apk_info': {},
        'native_libs': [],
        'anomaly_score': 0.0,
    }
    score = 0.0

    # Validate ZIP magic
    if apk_bytes[:2] != b'PK':
        results['bugs'].append('NOT_APK_FORMAT: File does not start with ZIP magic bytes — not a valid APK.')
        results['anomaly_score'] = 1.0
        return results

    try:
        zf = zipfile.ZipFile(io.BytesIO(apk_bytes))
    except zipfile.BadZipFile as e:
        results['bugs'].append(f'BAD_ZIP_STRUCTURE: Cannot open APK — {e}. File may be corrupted or truncated.')
        results['anomaly_score'] = 0.9
        return results

    names = zf.namelist()
    results['apk_info']['file_count'] = len(names)

    # Mandatory structure
    if 'AndroidManifest.xml' not in names:
        results['bugs'].append('MISSING_MANIFEST: AndroidManifest.xml not found — invalid APK structure.')
        score += 0.5
    if not any(n.endswith('.dex') for n in names):
        results['bugs'].append('NO_DEX_FILE: No .dex bytecode file found — APK may be incomplete or obfuscated.')
        score += 0.4
    if 'META-INF/MANIFEST.MF' not in names:
        results['bugs'].append('MISSING_META_INF: META-INF/MANIFEST.MF not found — APK may be unsigned or tampered.')
        score += 0.3

    # Signature
    sig_files = [n for n in names if n.startswith('META-INF/') and (n.endswith('.RSA') or n.endswith('.DSA') or n.endswith('.EC'))]
    if not sig_files:
        results['threats'].append('UNSIGNED_APK: No APK signature found — unsigned APKs can be freely tampered with.')
        score += 0.5
    else:
        results['apk_info']['signature_files'] = sig_files

    # File count anomalies
    if len(names) > 5000:
        results['trash'].append(f'EXCESSIVE_FILES: {len(names)} files in APK — unusually high. May indicate asset inflation.')
        score += 0.15
    elif len(names) < 5:
        results['bugs'].append(f'TOO_FEW_FILES: Only {len(names)} files — likely incomplete.')
        score += 0.2

    # Parse manifest permissions (binary XML regex)
    try:
        manifest_bytes = zf.read('AndroidManifest.xml')
        perm_pattern   = re.compile(rb'android\.permission\.[A-Z_]+')
        found_perms    = sorted(set(p.decode('utf-8', errors='ignore') for p in perm_pattern.findall(manifest_bytes)))
        results['permissions'] = found_perms
        results['apk_info']['total_permissions'] = len(found_perms)

        for perm in found_perms:
            if perm in DANGEROUS_PERMISSIONS:
                level, desc = DANGEROUS_PERMISSIONS[perm]
                results['dangerous_permissions'].append({'permission': perm, 'level': level, 'description': desc})
                if level == 'CRITICAL':
                    results['threats'].append(f'CRITICAL_PERMISSION: {perm} — {desc}')
                    score += 0.5
                elif level == 'HIGH':
                    results['threats'].append(f'HIGH_RISK_PERMISSION: {perm} — {desc}')
                    score += 0.2
                elif level == 'MEDIUM':
                    results['bugs'].append(f'MEDIUM_RISK_PERMISSION: {perm} — {desc}')
                    score += 0.08

        # Package name
        pkg = re.search(rb'package[\x00-\x1F]+([a-z][a-z0-9._]+)', manifest_bytes, re.IGNORECASE)
        if pkg:
            results['apk_info']['package_name'] = pkg.group(1).decode('utf-8', errors='ignore')

        if b'debuggable' in manifest_bytes:
            results['threats'].append('DEBUGGABLE_FLAG: android:debuggable is set — never ship debug APKs.')
            score += 0.3

        if b'allowBackup' in manifest_bytes:
            results['bugs'].append('ALLOW_BACKUP: android:allowBackup may be enabled — data extractable via ADB backup.')
            score += 0.15

        if b'cleartextTrafficPermitted' in manifest_bytes:
            results['threats'].append('CLEARTEXT_TRAFFIC: Cleartext HTTP traffic may be permitted — MITM risk.')
            score += 0.2

    except Exception as e:
        results['bugs'].append(f'MANIFEST_PARSE_ERROR: {e}')
        score += 0.2

    # DEX scan
    dex_files = [n for n in names if n.endswith('.dex')]
    results['apk_info']['dex_count'] = len(dex_files)
    if len(dex_files) > 5:
        results['threats'].append(f'MANY_DEX_FILES: {len(dex_files)} DEX shards — may indicate obfuscation or dynamic class loading.')
        score += 0.2

    found_codes = set()
    for dex_name in dex_files[:3]:
        try:
            dex_data = zf.read(dex_name)
            for pattern, code, description in SUSPICIOUS_STRINGS:
                if code not in found_codes and re.search(pattern, dex_data):
                    found_codes.add(code)
                    if code in ('ROOT_PATH','CHMOD_777','SSL_BYPASS','HOSTNAME_SKIP','JS_BRIDGE','SHELL_EXEC'):
                        results['threats'].append(f'{code}: {description} [in {dex_name}]')
                        score += 0.25
                    elif code in ('DEX_LOAD','DEVICE_ID','MAC_ADDR','IMSI','SIM_ID','PROCESS_BUILD'):
                        results['threats'].append(f'{code}: {description} [in {dex_name}]')
                        score += 0.15
                    else:
                        results['bugs'].append(f'{code}: {description} [in {dex_name}]')
                        score += 0.05
        except Exception as e:
            results['bugs'].append(f'DEX_READ_ERROR: {dex_name} — {e}')

    # Native libs
    lib_files = [n for n in names if '/lib/' in n and n.endswith('.so')]
    results['native_libs'] = lib_files
    results['apk_info']['native_lib_count'] = len(lib_files)
    for lib_path in lib_files:
        lib_name = lib_path.split('/')[-1].lower()
        for prefix, code, desc in SUSPICIOUS_LIBS:
            if lib_name.startswith(prefix):
                results['threats'].append(f'SUSPICIOUS_LIB: {code} — {desc} ({lib_path})')
                score += 0.4

    # Dropper assets
    asset_files = [n for n in names if n.startswith('assets/')]
    results['apk_info']['asset_count'] = len(asset_files)
    for asset in asset_files:
        ext = asset.lower().split('.')[-1]
        if ext in ('apk','dex','jar','exe','sh','elf'):
            results['threats'].append(f'DROPPER_ASSET: Executable file ({ext}) hidden in assets/ — {asset}')
            score += 0.6
        elif ext in ('py','js','lua','rb'):
            results['bugs'].append(f'SCRIPT_IN_ASSETS: Script ({ext}) embedded in assets — {asset}')
            score += 0.1

    # High entropy non-media files
    high_ent = 0
    media_exts = {'.png','.jpg','.jpeg','.gif','.mp3','.mp4','.ogg','.webp','.ttf','.otf','.woff'}
    for name in names[:100]:
        try:
            if not any(name.endswith(x) for x in media_exts):
                data = zf.read(name)
                if len(data) > 512 and _entropy(data) > 7.8:
                    high_ent += 1
        except Exception: pass
    if high_ent > 10:
        results['threats'].append(f'HIGH_ENTROPY_FILES: {high_ent} non-media files with entropy >7.8 — possible encrypted payloads.')
        score += min(0.3, high_ent*0.02)

    # Total uncompressed size
    total_unc = sum(i.file_size for i in zf.infolist() if not i.is_dir())
    results['apk_info']['uncompressed_size_mb'] = round(total_unc/(1024*1024), 2)
    if total_unc > 150*1024*1024:
        results['trash'].append(f'OVERSIZED_APK: Uncompressed size {round(total_unc/(1024*1024),1)} MB — unusually large.')
        score += 0.1

    # Duplicate files
    crc_map = {}
    for info in zf.infolist():
        if not info.is_dir(): crc_map.setdefault(info.CRC, []).append(info.filename)
    dups = sum(1 for v in crc_map.values() if len(v) > 1)
    if dups > 20:
        results['trash'].append(f'DUPLICATE_FILES: {dups} duplicate file groups by CRC — bloat or copy-paste waste.')
        score += 0.05

    # Overall entropy
    if results['entropy'] > 7.9:
        results['threats'].append(f'HIGH_APK_ENTROPY: Overall entropy {results["entropy"]}/8.0 — APK may be packed or obfuscated.')
        score += 0.2

    results['anomaly_score'] = min(round(score, 4), 1.0)
    zf.close()
    return results


# ─────────────────────────────────────────────────────────────────────────────
#  HELPERS
# ─────────────────────────────────────────────────────────────────────────────
def get_file_location_info(filename=None):
    server_dir = os.path.abspath(os.path.dirname(__file__))
    return {
        "server_dir": server_dir,
        "db_path": DB_PATH,
        "virtual_upload_path": os.path.join(server_dir, "uploads", filename or "file"),
        "os_platform": os.name,
        "cwd": os.getcwd(),
    }

def write_text(text_to_write, image_size):
    image_text = Image.new("RGB", image_size)
    font = ImageFont.load_default()
    drawer = ImageDraw.Draw(image_text)
    margin = offset = 10
    for line in textwrap.wrap(text_to_write, width=60):
        drawer.text((margin, offset), line, font=font)
        offset += 12
    return image_text


# ─────────────────────────────────────────────────────────────────────────────
#  AUTH ROUTES
# ─────────────────────────────────────────────────────────────────────────────
@app.route('/register', methods=['POST'])
def register():
    data = request.get_json()
    username = (data.get('username') or '').strip()
    email    = (data.get('email') or '').strip()
    password = data.get('password') or ''
    if not username or not email or not password:
        return jsonify({'error': 'All fields required'}), 400
    try:
        with get_db() as db:
            db.execute('INSERT INTO users (username,email,password_hash,created_at) VALUES (?,?,?,?)',
                       (username, email, hash_password(password), int(time.time())))
            db.commit()
        return jsonify({'message': 'Account created'}), 201
    except sqlite3.IntegrityError:
        return jsonify({'error': 'Username or email already exists'}), 409

@app.route('/login', methods=['POST'])
def login():
    data = request.get_json()
    username = (data.get('username') or '').strip()
    password = data.get('password') or ''
    with get_db() as db:
        user = db.execute('SELECT * FROM users WHERE username=? AND password_hash=?',
                          (username, hash_password(password))).fetchone()
    if not user: return jsonify({'error': 'Invalid username or password'}), 401
    token = secrets.token_hex(32)
    with get_db() as db:
        db.execute('INSERT INTO sessions (token,user_id,created_at) VALUES (?,?,?)',
                   (token, user['id'], int(time.time())))
        db.commit()
    return jsonify({'token': token, 'username': user['username']}), 200

@app.route('/logout', methods=['POST'])
def logout():
    token = request.headers.get('Authorization','').replace('Bearer ','')
    with get_db() as db:
        db.execute('DELETE FROM sessions WHERE token=?', (token,))
        db.commit()
    return jsonify({'message': 'Logged out'}), 200


# ─────────────────────────────────────────────────────────────────────────────
#  HISTORY ROUTES
# ─────────────────────────────────────────────────────────────────────────────
@app.route('/history', methods=['GET'])
def get_history():
    token = request.headers.get('Authorization','').replace('Bearer ','')
    user  = get_user_from_token(token)
    if not user: return jsonify({'error': 'Unauthorized'}), 401
    with get_db() as db:
        rows = db.execute(
            '''SELECT id,operation,thumbnail,created_at,filename,file_path,
                      file_size_bytes,image_width,image_height,image_mode,
                      memory_bytes,threats,bugs,trash,anomaly_score
               FROM history WHERE user_id=? ORDER BY created_at DESC LIMIT 50''',
            (user['id'],)
        ).fetchall()
    items = []
    for r in rows:
        item = dict(r)
        for field in ('threats','bugs','trash'):
            try: item[field] = json.loads(item[field]) if item[field] else []
            except: item[field] = []
        ts = item['created_at']
        dt = time.localtime(ts)
        item['formatted_time'] = time.strftime('%I:%M %p', dt)
        item['formatted_date'] = time.strftime('%d %B %Y', dt)
        item['formatted_year'] = time.strftime('%Y', dt)
        item['formatted_full'] = time.strftime('%A, %d %B %Y at %I:%M %p', dt)
        item['unix_timestamp'] = ts
        items.append(item)
    return jsonify(items), 200

@app.route('/history/<int:hid>', methods=['DELETE'])
def delete_history(hid):
    token = request.headers.get('Authorization','').replace('Bearer ','')
    user  = get_user_from_token(token)
    if not user: return jsonify({'error': 'Unauthorized'}), 401
    with get_db() as db:
        db.execute('DELETE FROM history WHERE id=? AND user_id=?', (hid, user['id']))
        db.commit()
    return jsonify({'message': 'Deleted'}), 200


# ─────────────────────────────────────────────────────────────────────────────
#  IMAGE ROUTES
# ─────────────────────────────────────────────────────────────────────────────
@app.route('/')
def home(): return jsonify({'status': 'StegDog server running'})

@app.route('/analyze', methods=['POST'])
def analyze_only():
    try:
        data     = request.get_json()
        imgdata  = base64.b64decode(data['img'])
        filename = data.get('filename','image.png')
        analysis = analyze_image(imgdata, filename)
        analysis['file_location'] = get_file_location_info(filename)
        return jsonify(analysis), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500

def _save_history(user, operation, thumb, filename, file_loc, imgdata, analysis):
    if not user: return
    with get_db() as db:
        db.execute(
            '''INSERT INTO history
               (user_id,operation,thumbnail,created_at,filename,file_path,
                file_size_bytes,image_width,image_height,image_mode,
                memory_bytes,threats,bugs,trash,anomaly_score)
               VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
            (
                user['id'], operation, thumb, int(time.time()),
                filename, file_loc.get('virtual_upload_path',''),
                len(imgdata),
                analysis.get('file_info',{}).get('width',0),
                analysis.get('file_info',{}).get('height',0),
                analysis.get('file_info',{}).get('mode',''),
                analysis.get('memory',{}).get('decoded_bytes',0),
                json.dumps(analysis.get('threats',[])),
                json.dumps(analysis.get('bugs',[])),
                json.dumps(analysis.get('trash',[])),
                analysis.get('anomaly_score',0.0),
            )
        )
        db.commit()

@app.route('/encode', methods=['POST'])
def encode_image():
    try:
        token    = request.headers.get('Authorization','').replace('Bearer ','')
        user     = get_user_from_token(token)
        data     = request.get_json()
        imgdata  = base64.b64decode(data['img'])
        text     = data.get('text','')
        filename = data.get('filename','encoded_image.png')

        analysis = analyze_image(imgdata, filename)
        file_loc = get_file_location_info(filename)

        template = Image.open(io.BytesIO(imgdata)).convert("RGB")
        r, g, b  = template.split()
        x_size, y_size = template.size
        bw = write_text(text, template.size).convert('1')

        enc = Image.new("RGB", (x_size, y_size))
        pix = enc.load()
        for i in range(x_size):
            for j in range(y_size):
                rb = bin(r.getpixel((i,j)))
                bit = '1' if bin(bw.getpixel((i,j)))[-1] == '1' else '0'
                pix[i,j] = (int(rb[:-1]+bit, 2), g.getpixel((i,j)), b.getpixel((i,j)))

        buf = io.BytesIO()
        enc.save(buf, format='PNG')
        result_bytes = buf.getvalue()
        result = base64.b64encode(result_bytes).decode()

        _save_history(user, 'encode', make_thumbnail(result_bytes), filename, file_loc, imgdata, analysis)
        return jsonify({'image': result, 'analysis': {**analysis, 'file_location': file_loc}}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500

@app.route('/decode', methods=['POST'])
def decode_image():
    try:
        token    = request.headers.get('Authorization','').replace('Bearer ','')
        user     = get_user_from_token(token)
        data     = request.get_json()
        imgdata  = base64.b64decode(data['img'])
        filename = data.get('filename','decode_input.png')

        analysis = analyze_image(imgdata, filename)
        file_loc = get_file_location_info(filename)

        enc = Image.open(io.BytesIO(imgdata)).convert("RGB")
        red = enc.split()[0]
        x_size, y_size = enc.size
        dec = Image.new("RGB", (x_size, y_size))
        pix = dec.load()
        for i in range(x_size):
            for j in range(y_size):
                pix[i,j] = (0,0,0) if bin(red.getpixel((i,j)))[-1]=='1' else (255,255,255)

        buf = io.BytesIO()
        dec.save(buf, format='PNG')
        result_bytes = buf.getvalue()
        result = base64.b64encode(result_bytes).decode()

        _save_history(user, 'decode', make_thumbnail(result_bytes), filename, file_loc, imgdata, analysis)
        return jsonify({'image': result, 'analysis': {**analysis, 'file_location': file_loc}}), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


# ─────────────────────────────────────────────────────────────────────────────
#  APK SCAN ROUTE  (NEW)
# ─────────────────────────────────────────────────────────────────────────────
@app.route('/scan_apk', methods=['POST'])
def scan_apk():
    """
    Accepts Base64-encoded APK bytes + filename.
    Returns full APK threat/bug/trash analysis.
    """
    try:
        token = request.headers.get('Authorization','').replace('Bearer ','')
        user  = get_user_from_token(token)
        if not user:
            return jsonify({'error': 'Unauthorized'}), 401

        data     = request.get_json()
        apk_b64  = data.get('apk','')
        filename = data.get('filename','app.apk')

        if not apk_b64:
            return jsonify({'error': 'No APK data provided'}), 400

        apk_bytes = base64.b64decode(apk_b64)

        # Size guard — 200 MB max
        if len(apk_bytes) > 200 * 1024 * 1024:
            return jsonify({'error': 'APK too large (max 200 MB)'}), 413

        results  = analyze_apk(apk_bytes, filename)
        file_loc = get_file_location_info(filename)
        results['file_location'] = file_loc

        # Save to history as 'apk_scan'
        with get_db() as db:
            db.execute(
                '''INSERT INTO history
                   (user_id,operation,thumbnail,created_at,filename,file_path,
                    file_size_bytes,image_width,image_height,image_mode,
                    memory_bytes,threats,bugs,trash,anomaly_score)
                   VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
                (
                    user['id'], 'apk_scan', None, int(time.time()),
                    filename, file_loc.get('virtual_upload_path',''),
                    len(apk_bytes), 0, 0, 'APK', 0,
                    json.dumps(results['threats']),
                    json.dumps(results['bugs']),
                    json.dumps(results['trash']),
                    results['anomaly_score'],
                )
            )
            db.commit()

        return jsonify(results), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500


if __name__ == '__main__':
    print("Starting StegDog Server on http://127.0.0.1:5000")
    app.run(debug=True, host='0.0.0.0', port=5000)
