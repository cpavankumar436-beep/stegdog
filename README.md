# The Steg Dog 🐕
Image Steganography App — hide secret messages inside images.

## Requirements
- Python 3.8+
- Flutter SDK (https://flutter.dev/docs/get-started/install)

---

## Quick Start

### Windows
1. Double-click `run_windows.bat`
   - It installs Python deps, starts the server, and launches the app in Chrome.

### Mac / Linux
1. Open terminal in this folder
2. Run: `chmod +x run_mac_linux.sh && ./run_mac_linux.sh`

---

## Manual Start (if scripts don't work)

### Step 1 — Start the Python server
```bash
cd server
pip install -r requirements.txt
python Server.py        # Mac/Linux: python3 Server.py
```
You should see: `Starting Steg Dog Server on http://127.0.0.1:5000`

### Step 2 — Run the Flutter app (in a new terminal)
```bash
flutter pub get
flutter run -d chrome
```

---

## How to Use
1. Click **Gallery** to pick an image
2. **Encode**: Type a secret message → click Encode → save result
3. **Decode**: Pick an encoded image → click Decode → see hidden message

---

## Troubleshooting
| Problem | Fix |
|---|---|
| `flutter: command not found` | Install Flutter from flutter.dev |
| Server connection error | Make sure `Server.py` is running first |
| `pip` not found | Use `pip3` instead |
| Camera not working | Use Gallery (camera needs a real device) |
