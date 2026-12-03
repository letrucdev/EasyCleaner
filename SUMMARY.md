# MacSweep — Tổng hợp tính năng và công việc đã làm

MacSweep là ứng dụng SwiftUI cho macOS 14+ dùng để dọn dẹp và tối ưu máy Mac. Nó tái dựng 4 tính năng **Cleanup, Performance, Applications, Space Lens** dựa trên kết quả phân tích ngược CleanMyMac 5 (bản Mac App Store).

- Thư mục dự án: `~/MacSweep`
- Kế hoạch và phân tích gốc: [`PLAN.md`](PLAN.md)

---

## 1. Những gì đã làm

### 1.1 Phân tích CleanMyMac 5 bằng REA
- **Mục tiêu**: `/Applications/CleanMyMac_5_MAS.app`. Chỉ phân tích 4 tính năng được yêu cầu.
- **Công cụ**:
  - REA + Hopper: `analyze_swift_types`, `search_procedures`, `batch_decompile` trên `JunkCleanupModule`, `SystemJunkScanning`, `PerformanceService`.
  - `nm` + `swift-demangle` để liệt kê Swift type của từng framework.
  - Chuỗi trong binary (đường dẫn quét, lệnh hệ thống).
  - `en.lproj/Localizable.strings` của từng module (tên nhóm, mô tả, luồng màn hình).
- **Kết luận chính**:
  - Mỗi tính năng gồm bộ ba framework: `XxxModule` (UI/luồng), `XxxScanning` (tác vụ quét), `XxxService` (thực thi).
  - Luồng màn hình chung: **Intro → Scan → Results → Cleanup → Complete**.
  - Decompile cho thấy `FlushDNSCacheTaskRunner` và `ReindexSpotlightTaskRunner` chạy qua privileged helper (XPC). `ThinLocalSnapshotsTaskRunner` dùng `CMVolumeThinner` + `CMExecutor`. Thông tin RAM lấy qua `host_statistics64`.
  - Space Lens bỏ qua `/System/Volumes/Data` và `/private/var/vm`, dùng `lstat`, nhận biết file iCloud, và hiển thị dạng bong bóng có nhóm "Other items".

### 1.2 Lập kế hoạch
Ghi trong `PLAN.md`: bảng ánh xạ từ cơ chế gốc sang cách làm của MacSweep, cấu trúc mã nguồn, và các phần cố ý không làm.

### 1.3 Xây dựng ứng dụng
- Swift Package (`Package.swift`) cộng script `build_app.sh` để đóng gói thành `.app` có chữ ký ad-hoc. Máy chỉ có Command Line Tools, không có Xcode.
- Đã viết một harness CLI biên dịch trực tiếp từ mã nguồn để kiểm tra logic quét trên máy thật (kết quả ở mục 4).

### 1.4 Các lần sửa sau phản hồi
| Vấn đề | Cách xử lý |
|---|---|
| SDK macOS 27 biến `@State` thành macro, plugin chỉ có trong Xcode, nên build lỗi | Ban đầu dùng typealias `ViewState`. Sau đó bỏ hẳn, chuyển state sang `ObservableObject` (`AppRouter`, `PermissionsModel`, `reviewGroupID`) |
| Không bấm được item nào | Nghi vấn: wrapper `State` dùng ngoài macro không còn cập nhật được view trên macOS 27. Đã loại bỏ hoàn toàn, **cần người dùng xác nhận lại** |
| Muốn các mục nằm trên thanh điều hướng | Bỏ tab segmented, đưa mọi mục con lên sidebar, kèm số lượng hoặc dung lượng |
| Leftovers nhận nhầm `warp.log.old.0` | Siết bộ lọc bundle ID: nhãn đầu 2–4 chữ cái, không có nhãn toàn số |
| Leftovers có thể là dữ liệu của công cụ CLI (`org.swift.swiftpm`) | Leftovers không còn được chọn sẵn |
| `count(_:)` thay đổi state trong lúc render | Viết lại thành hàm thuần `apps(matching:)` |

---

## 2. Tính năng của MacSweep

### Thanh điều hướng (sidebar)
```
Cleanup        Junk Cleanup · System Junk · Mail Attachments · Trash Bins · AI Clutter
Performance    Maintenance Tasks · Login Items · Background Items
Applications   Uninstaller · Updater · Leftovers · Installers
Files          Space Lens
```
Sau khi quét, mỗi mục hiện dung lượng hoặc số lượng tìm được.

### 2.1 Cleanup
- **System Junk**:
  - User Cache Files, System Cache Files, User Log Files, System Log Files.
  - Xcode Junk: DerivedData, DeviceSupport, iOS Device Logs, CoreSimulator Caches.
  - Broken Preferences: plist không đọc được.
  - Broken Login Items: LaunchAgent trỏ tới file không còn tồn tại.
  - iOS Device Backups, Deleted Users.
- **Mail Attachments**: Mail Downloads.
- **Trash Bins**: `~/.Trash` và Trash trên ổ ngoài (`/Volumes/*/.Trashes/<uid>`).
- **AI Clutter**:
  - Cache và log của Claude, ChatGPT/Codex, Gemini, Cursor.
  - Local Models: Ollama, LM Studio, Hugging Face. Có cảnh báo trước khi xoá.
- **Tự chọn sẵn**: nhóm an toàn được chọn sẵn. Nhóm rủi ro thì không: system cache/log, backup iOS, deleted users, local models.
- Màn tổng quan có thẻ cho từng category. Chọn category trên sidebar sẽ xem danh sách nhóm và file, có checkbox, có "Reveal in Finder".

### 2.2 Performance
- Thẻ **Memory** (cập nhật mỗi 2 giây) và thẻ **Startup Disk** (Used / Free / Purgeable).
- **Maintenance Tasks**:

  | Task | Lệnh | Quyền |
  |---|---|---|
  | Free Up RAM | `purge` | admin |
  | Thin Time Machine Snapshots | `tmutil thinlocalsnapshots /` | admin |
  | Flush DNS Cache | `dscacheutil -flushcache; killall -HUP mDNSResponder` | admin |
  | Reindex Spotlight | `mdutil -E /` | admin |
  | Run Periodic Scripts | `periodic daily weekly monthly` (chỉ hiện nếu có) | admin |
  | Speed Up Mail | `sqlite3 "Envelope Index" VACUUM` (Mail phải đóng) | user + FDA |
  | Repair Disk Permissions | `diskutil resetUserPermissions / <uid>` | admin |

  Các task admin gộp vào **một lần nhập mật khẩu**. Trạng thái từng task được hiển thị riêng.
- **Login Items**: liệt kê và gỡ qua System Events.
- **Background Items**: LaunchAgents/LaunchDaemons của user và hệ thống, gắn nhãn *Broken* hoặc *Running*. Khi gỡ: `launchctl bootout` rồi chuyển plist vào Thùng rác.

### 2.3 Applications
- **Uninstaller**:
  - Quét `/Applications`, `~/Applications` và thư mục game Steam.
  - Bộ lọc: All, Unused (không mở hơn 6 tháng), Selected; theo Store (App Store, Steam, Setapp, Battle.net, Other); theo Vendor (Apple, Google, Microsoft, Adobe, JetBrains, MacPaw, Other).
  - Có tìm kiếm và sắp xếp (Name / Size / Last Opened).
  - File liên quan được nhóm thành Binaries, Preferences, Supporting Files, Caches, Container, Logs, Crashes, Login Items, Other. Có thể bỏ tick từng file.
  - App đang chạy được yêu cầu thoát trước khi gỡ. MacSweep và app trong `/System` được bảo vệ, không gỡ được.
- **Updater**:
  - App Store: tra cứu iTunes Lookup API.
  - App dùng Sparkle: đọc appcast từ `SUFeedURL`.
  - Nút **Update** mở App Store hoặc mở app để app tự cập nhật.
- **Leftovers**: file trong `~/Library` mang tên dạng bundle ID của app không còn cài. Đối chiếu với danh sách app đã quét và LaunchServices.
- **Installers**: file `.dmg/.pkg/.mpkg/.xip/.iso` trong Downloads, Desktop, Documents.

### 2.4 Space Lens
- Chọn thư mục quét: Home, Macintosh HD hoặc tuỳ chọn. Quét song song, hiển thị số mục đã quét, có nút dừng.
- **Bản đồ bong bóng**:
  - Diện tích bong bóng tỉ lệ với dung lượng, xếp bằng thuật toán circle packing không chồng lấn.
  - Các mục nhỏ gộp vào "Other items".
  - Click để chọn, double-click để mở thư mục, có tooltip.
- **Danh sách** bên cạnh, có thanh tỉ lệ dung lượng.
- Breadcrumb và nút Back/Forward.
- **Thanh dung lượng ổ**: Used / Selected / Purgeable / Free.
- Mục hệ thống thiết yếu không chọn được. Màn **Review Items Before Removal** hiện ra trước khi xoá.

### 2.5 Cơ chế chung
- Mọi thao tác xoá đều **chuyển vào Thùng rác** (`NSWorkspace.recycle`, dự phòng bằng `FileManager.trashItem`), nên có thể khôi phục.
- Banner nhắc cấp **Full Disk Access**, có nút mở System Settings.
- Màn hoàn tất liệt kê các file không xoá được.

---

## 3. Khác biệt so với CleanMyMac (cố ý)
| Gốc | MacSweep | Lý do |
|---|---|---|
| Privileged helper XPC | `osascript … with administrator privileges` | Không cần cài helper |
| Language Files, Universal Binaries | Không làm | Sửa bundle sẽ phá chữ ký code |
| Document Versions, Mail Trash | Không làm | Cần root hoặc phải phân tích dữ liệu Mail |
| Free Up Purgeable Space (task riêng) | Gộp vào Thin Time Machine Snapshots | |
| Updater tự tải và cài | Chỉ phát hiện, rồi mở App Store hoặc mở app | |
| Bộ lọc Suspicious (malware) | Không làm | Cần cơ sở dữ liệu malware |
| Knowledge base loại trừ | Danh sách loại trừ tĩnh | |

---

## 4. Kiểm thử
Harness CLI chạy trên máy thật cho kết quả:
- **Cleanup**:
  - User Cache 3.31 GB (88 mục), System Cache 44.3 MB, User Logs 11.9 MB, System Logs 7 MB.
  - AI Junk 1.3 GB (10 mục).
- **Performance**:
  - 6 launch items, 1 bị hỏng.
  - Đọc được RAM (15.03 / 19.33 GB) và purgeable (12.41 GB).
- **Applications**:
  - 28 app, trong đó 5 từ App Store và 5 dùng Sparkle.
  - Tìm đúng file liên quan (ví dụ DBngin: app, Application Support, Preferences, HTTPStorages).
  - 14 leftovers (gồm file của bản CleanMyMac non-MAS đã gỡ). 2 file installer.
- **Space Lens**: `~/Downloads` 3.56 GB, 8.353 mục, quét khoảng 3 giây. 14 bong bóng, 0 chồng lấn, nằm gọn trong khung.

**Chưa kiểm chứng**:
- Giao diện, chưa được xem tận mắt vì không có quyền Screen Recording/Accessibility.
- Thao tác xoá, các task cần quyền admin, và Login Items qua System Events.
- Bản sửa lỗi "không bấm được": cần người dùng xác nhận.

---

## 5. Build và chạy
```sh
cd ~/MacSweep
./build_app.sh            # swift build -c release + đóng gói build/MacSweep.app
open build/MacSweep.app
```
Nên cấp **Full Disk Access** cho `MacSweep.app` (System Settings › Privacy & Security) để quét được Mail, backup iOS và container.

## 6. Cấu trúc mã nguồn
```
Sources/MacSweep/
  App/           MacSweepApp.swift — Module, Destination, AppRouter, ContentView, Sidebar
  Core/          Utilities.swift (FS, Shell, Remover, Permissions, AtomicCounter)
                 Components.swift (CheckBox, ModuleIntroView, ScanningView, CompletionView, FileRow, …)
  Cleanup/       CleanupRules.swift, CleanupViewModel.swift, CleanupView.swift
  Performance/   MaintenanceTasks.swift, LaunchItems.swift, MemoryStats.swift,
                 PerformanceViewModel.swift, PerformanceView.swift
  Applications/  AppScanner.swift, RelatedFiles.swift, Leftovers.swift, UpdateChecker.swift,
                 ApplicationsViewModel.swift, ApplicationsView.swift
  SpaceLens/     FileNode.swift, BubbleLayout.swift, SpaceLensViewModel.swift, SpaceLensView.swift
```
