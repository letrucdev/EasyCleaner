# EasyCleaner

[![Build & Release](https://github.com/letrucdev/EasyCleaner/actions/workflows/release.yml/badge.svg)](https://github.com/letrucdev/EasyCleaner/actions/workflows/release.yml)
[![Latest Release](https://img.shields.io/github/v/release/letrucdev/EasyCleaner)](https://github.com/letrucdev/EasyCleaner/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-blue)
![Universal Binary](https://img.shields.io/badge/Arch-Apple%20Silicon%20%26%20Intel-success)

**EasyCleaner** là ứng dụng SwiftUI gọn nhẹ dành cho macOS 14.0+ giúp dọn rác hệ thống, tối ưu hiệu năng, gỡ cài đặt ứng dụng triệt để và trực quan hoá dung lượng ổ đĩa. Mọi thao tác xoá đều đưa file vào **Thùng rác (Trash)** để bạn luôn có thể khôi phục an toàn.

---

## Tính năng chính

### 1. Cleanup
- **System Junk**: User/System Caches, User/System Logs, Xcode Junk (`DerivedData`, `DeviceSupport`, `CoreSimulator`), Broken Preferences, Broken Login Items, iOS Device Backups, Deleted Users.
- **Mail Attachments**: Bản lưu cục bộ đính kèm của Apple Mail.
- **Trash Bins**: Thùng rác người dùng và phân vùng ổ ngoài.
- **AI Clutter**: Caches/logs của Claude, ChatGPT/Codex, Gemini, Cursor và quản lý Local Models (Ollama, LM Studio, Hugging Face) kèm cảnh báo an toàn.

### 2. Performance
- Theo dõi trực tiếp **Memory (RAM)** và **Startup Disk** (Used / Purgeable / Free).
- **Maintenance Tasks**: Free Up RAM, Thin Time Machine Snapshots, Flush DNS Cache, Reindex Spotlight, Run Periodic Scripts, Speed Up Mail, Repair Disk Permissions (gộp 1 lần xin quyền Admin).
- Quản lý **Login Items** và **Background Items** (`LaunchAgents` / `LaunchDaemons`).

### 3. Applications
- **Uninstaller**: Gỡ ứng dụng kèm toàn bộ file liên quan (Preferences, Caches, Application Support, Containers, Logs, Crashes, Login Items...). Hỗ trợ lọc theo Store, Vendor và ứng dụng lâu không mở (>6 tháng).
- **Updater**: Kiểm tra bản cập nhật từ Mac App Store và Sparkle (`SUFeedURL`).
- **Leftovers**: Quét tàn dư trong `~/Library` của các ứng dụng đã xoá trước đó.
- **Installers**: Dọn các bộ cài `.dmg`, `.pkg`, `.mpkg`, `.xip`, `.iso`.

### 4. Space Lens
- Quét cây thư mục tốc độ cao và hiển thị **bản đồ bong bóng (Bubble Map)** tỉ lệ trực tiếp với dung lượng lưu trữ.
- Điều hướng đa cấp kèm xem trước và xác nhận trước khi chuyển vào Thùng rác.

---

## Cài đặt

1. Tải bản mới nhất (`EasyCleaner-<version>.dmg` hoặc `.zip`) tại trang [**Releases**](https://github.com/letrucdev/EasyCleaner/releases/latest).
2. Mở file `.dmg` và kéo **EasyCleaner.app** vào thư mục **Applications**.
3. Nếu bản phát hành dùng chữ ký ad-hoc và bị macOS Gatekeeper chặn lần đầu mở, chạy lệnh sau một lần trong Terminal:
   ```sh
   xattr -cr /Applications/EasyCleaner.app
   ```
4. Khuyến nghị cấp **Full Disk Access** cho `EasyCleaner` trong *System Settings › Privacy & Security › Full Disk Access* để quét đầy đủ Mail attachments, iOS backups và App Containers.

---

## Tự build từ mã nguồn

Yêu cầu: macOS 14+ và Xcode hoặc Command Line Tools (Swift 5.9+).

```sh
# Build gói ứng dụng Universal (build/EasyCleaner.app)
./build_app.sh

# Đóng gói đầy đủ .dmg, .zip và SHA256SUMS.txt trong thư mục build/
./make_dmg.sh
```

---

## CI/CD & Tự động phát hành (GitHub Actions)

Mỗi khi push thay đổi mã nguồn lên nhánh `main`:
- Workflow [`.github/workflows/release.yml`](.github/workflows/release.yml) tự động tăng phiên bản patch (`v1.0.0` → `v1.0.1` → `v1.0.2`...), biên dịch Universal Binary (`arm64` + `x86_64`), đóng gói `.dmg` + `.zip` + `SHA256SUMS.txt` và phát hành **GitHub Release**.
- Để nhảy lên nhánh phiên bản lớn hơn (ví dụ `1.1.0` hoặc `2.0.0`), cập nhật số phiên bản trong file [`VERSION`](VERSION) rồi push, hoặc bấm **Run workflow** trong tab Actions và nhập version mong muốn.

### Tuỳ chọn ký Apple Developer ID & Notarization
Mặc định workflow tự ký ad-hoc mà không cần cấu hình gì thêm. Nếu có chứng chỉ **Developer ID Application**, bạn chỉ cần thêm các **Repository Secrets** sau để tự động kích hoạt ký chuẩn và Notarize với Apple:

| Secret | Mô tả |
|---|---|
| `APPLE_CERTIFICATE_BASE64` | Nội dung file chứng chỉ `.p12` mã hoá base64 (`base64 -i cert.p12 \| pbcopy`) |
| `APPLE_CERTIFICATE_PASSWORD` | Mật khẩu giải mã file `.p12` |
| `APPLE_SIGN_IDENTITY` | *(Tuỳ chọn)* Chuỗi `Developer ID Application: Name (TEAMID)` — tự nhận diện nếu để trống |
| `APPLE_ID` | Email Apple ID dùng để Notarize |
| `APPLE_TEAM_ID` | Mã Apple Developer Team ID |
| `APPLE_APP_PASSWORD` | App-Specific Password tạo tại `appleid.apple.com` |
