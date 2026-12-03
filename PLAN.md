# MacSweep — kế hoạch tái dựng từ phân tích CleanMyMac 5 (MAS)

## 1. Kết quả phân tích (REA + inventory bundle)

Mục tiêu: `/Applications/CleanMyMac_5_MAS.app`. Các nguồn bằng chứng:
REA/Hopper trên `JunkCleanupModule`, `SystemJunkScanning`, `PerformanceService`
(analyze_swift_types, search_procedures, batch_decompile), cùng symbol table (`nm` +
`swift-demangle`), chuỗi nhị phân và `en.lproj/Localizable.strings` của từng module.

Kiến trúc gốc: mỗi tính năng là cặp framework `XxxModule` (UI/flow: Intro → Scan →
Results → Cleanup → Complete) + `XxxScanning` (scan task factory) + `XxxService`
(task runner). Dữ liệu là cây node (`NodesCore`), xoá qua `CleaningCore`
(`MoveToTrashFileRemover`, `PrivilegedFileRemover`) và privileged helper XPC.

### Cleanup (`JunkCleanupModule`, `SystemJunkScanning`, `TrashJunkScanning`)
4 category (strings `intro_category_*`):
- **System Junk**: User Cache Files, System Cache Files, User Log Files, System Log
  Files, Xcode Junk (DerivedData, iOS Device Logs, CoreSimulator caches), Broken
  Preferences, Broken Login Items, Language Files, Universal Binaries, Document
  Versions, iOS Device Backups, Deleted Users.
- **Mail Attachments**: `Mail Downloads`.
- **Trash Bins**: `~/.Trash`, `/Volumes/*/.Trashes`, Mail Trashes.
- **AI Clutter**: caches/logs/temp của Claude, Codex, Gemini, Cursor + Local Models
  (Ollama, LM Studio) — có cảnh báo khi xoá model.
- `JunkCleanupAutoSelectableStrategy`: một số nhóm tự chọn, một số không (vd backup iOS
  mới nhất có cảnh báo "Removing Your Latest Backups").

### Performance (`PerformanceScanning`, `PerformanceService`)
- Maintenance Tasks: Free Up RAM, Free Up Purgeable Space, Flush DNS Cache, Reindex
  Spotlight, Run Periodic Scripts, Speed Up Mail (mdimport/Envelope Index), Repair
  Disk Permissions, Thin Time Machine Snapshot.
  - Decompile: `FlushDNSCacheTaskRunner.launch` và `ReindexSpotlightTaskRunner.launch`
    gọi privileged agent; `ThinLocalSnapshotsTaskRunner` dùng `CMVolumeThinner` +
    `CMExecutor`; RAM dùng `host_statistics64`.
- Login Items (`LaunchServicesLoginItemModel`, `LoginItemsRemover`).
- Background Items (`LaunchAgentModel`, `launchAgentsPath`, `launchDaemonsPath`,
  `BackgroundItemsRemover`).

### Applications (`ApplicationsModule*`, `UninstallerScanning`, `UpdaterScanning`)
- Uninstaller: filter All / Unused (>6 tháng) / Selected / Suspicious; Stores (App
  Store, Steam, Setapp, Battle.net, Other); Vendors (Apple, Google, Microsoft, Adobe,
  JetBrains, MacPaw, Other). Related files nhóm theo Binaries, Preferences, Supporting
  Files, Container, Logs, Crashes, Login Items, Plugins, Other…
- Updater: `SparkleAppUpdater` (SUFeedURL/appcast) + `MASAppUpdater`.
- Leftovers: `LeftoversFetcher` — file trong Library của app đã gỡ.
- Installers: "Unused DMG Files".

### Space Lens (`SpaceLensScanning`, `SpaceLensUI`)
- Quét cây thư mục (`SpaceLensFileSystemEntity`), dùng `lstat`, bỏ qua
  `/System/Volumes/Data`, `/private/var/vm`; nhận biết file iCloud (cloudLocal/cloudEvicted).
- UI bong bóng (`BubbleUIConfig`, "Other items"), danh sách bên cạnh, lịch sử điều
  hướng, chỉ báo dung lượng (Used / Purgeable / Free / Selected), màn Review trước khi xoá.

## 2. Thiết kế MacSweep (SwiftUI, macOS 14+)

| Gốc | MacSweep | Ghi chú |
|---|---|---|
| Privileged helper XPC | `osascript … with administrator privileges` | 1 lần nhập mật khẩu cho một lượt chạy |
| MoveToTrashFileRemover | `NSWorkspace.recycle` + `FileManager.trashItem` | luôn vào Thùng rác, có thể khôi phục |
| Knowledge base ignore lists | danh sách loại trừ tĩnh | |
| Updater tự cài bản mới | chỉ phát hiện + mở App Store / mở app | không tự tải installer |
| Language Files, Universal Binaries | **không làm** | sửa bundle phá chữ ký code |
| Document Versions, Mail Trash | **không làm** | cần root / parse dữ liệu Mail |

Cấu trúc mã:
```
Sources/MacSweep/
  App/          MacSweepApp, ContentView (sidebar 4 module)
  Core/         Utilities (size, shell, trash, permission), Components (UI dùng chung)
  Cleanup/      CleanupRules, CleanupViewModel, CleanupView
  Performance/  MaintenanceTasks, LaunchItems, LoginItems, MemoryStats, ViewModel, View
  Applications/ AppScanner, RelatedFiles, Leftovers, UpdateChecker, ViewModel, View
  SpaceLens/    FileNode+Scanner, BubbleLayout, ViewModel, View
```

## 3. Build
```
./build_app.sh          # tạo build/MacSweep.app (ad-hoc signed)
open build/MacSweep.app
```
Nên cấp Full Disk Access cho MacSweep để quét Mail, backup iOS, container.
