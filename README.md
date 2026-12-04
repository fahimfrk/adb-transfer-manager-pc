<div align="center">

# 📱💻 ADB Transfer Manager PC

**A fast, clean, cross-platform dual-pane file manager for transferring files between your PC and Android devices over ADB.**

[![Flutter](https://img.shields.io/badge/Flutter-Desktop-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Android](https://img.shields.io/badge/Android-ADB-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://developer.android.com/tools/adb)
[![Platform](https://img.shields.io/badge/OS-Linux%20%7C%20Windows%20%7C%20macOS-555555?style=for-the-badge)]()

</div>

---

## ✨ Features

* **Dual-Pane Side-by-Side Explorer:** Browse your local PC storage on the left and your Android internal storage (`/sdcard`) on the right simultaneously.
* **Multi-Device Support:** Automatically detects all connected USB and Wireless ADB devices, showing live authorization status (`device`, `unauthorized`, `offline`) in a top-bar selector.
* **Two-Way File & Folder Transfers:**
  * **Send to Phone (`adb push`):** Copy local PC files or folders straight into your active Android folder.
  * **Receive to PC (`adb pull`):** Download files or folders from your Android device directly onto your PC.
* **Live Progress & Speed Telemetry:** Features a dynamic linear progress bar displaying completion percentage (`%`), transferred megabytes (`MB`), and self-calibrating transfer speed (`MB/s`).
* **Cross-Platform Smart Navigation:** Automatically opens your home directory on Linux/macOS (`HOME`) and Windows (`USERPROFILE`), handles Android `/sdcard` symlink traversal, and supports filenames containing spaces.

---

## 🛠️ Prerequisites

Before building or running the app, make sure you have:

1. **Flutter SDK** (with desktop support enabled for Linux, Windows, or macOS)
2. **Android Debug Bridge (`adb`)** installed and added to your system `PATH`

Check that `adb` is installed by running:
```bash
adb version
