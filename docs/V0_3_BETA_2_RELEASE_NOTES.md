# QuotaMew v0.3.0-beta.2 · Preview

## English

**Preview software for Apple silicon only (arm64).** App 0.3.0, build 7. The deployment target is macOS 14.0 or later. Runtime testing on macOS 14 and extended Release profiling remain open. This image has no Intel executable.

### Before installing

The app and its embedded helper have ad hoc signatures for local integrity checks. They carry no verified publisher identity. The DMG is unsigned. This Preview has no Apple Development or Developer ID signature, Apple notarization, stapled ticket or Apple approval. macOS may block it. If you need a verified publisher, skip this Preview.

1. Use only the project's [GitHub Releases](https://github.com/YinCheng0106/QuotaMew/releases). Check the SHA-256 of `QuotaMew-v0.3.0-beta.2.dmg` against the release digest. A match checks the file contents. It cannot authenticate the publisher.
2. Quit any running copy first. Open the DMG, drag QuotaMew to Applications, eject the image and open the installed app. Upgrades from builds 5 and 6 and retention of macOS permissions still need installed testing.
3. If macOS cannot verify the developer, proceed only if you trust the source and verified the file. After trying to open the app, use **System Settings → Privacy & Security → Open Anyway** for this app if offered, then confirm **Open**. Stop if the checksum differs, macOS reports damage or malware, or your administrator disallows it. See [Apple's instructions](https://support.apple.com/en-us/102445).

### Changes since beta.1

- **Codex quota** waits for successful initialization, handles dropped connections and marks unavailable windows clearly. Discovery retains compatible standalone and legacy runtimes. ChatGPT updates can change the bundled runtime path.
- **Account Activity** stays opt-in. It shares the Codex connection, clears invalidated data and keeps only the current snapshot in memory. Refresh with ⌘R after switching accounts.
- **Activity Insights** shows averages and peak days, with previous-period comparisons when coverage allows. Missing days stay distinct from reported zeros. Token counts do not establish billing.
- **Reliability and reminders** improve child-process cleanup on disconnect and quit, limit refresh delays after clock changes and recheck reminder eligibility before delivery.
- **Privacy and interface** updates limit sensitive diagnostics, validate numbers and timestamps, and clarify missing values, keyboard focus and disabled provider controls in the native interface.
- **Claude Code remains Experimental / Unverified.** The bundled helper requires manual setup. QuotaMew does not install it or change your status line. Snapshots retain only quota windows, version metadata and capture time. Live subscription validation is pending and Claude notifications remain disabled.

## 繁體中文（台灣）

**這是僅供 Apple 晶片 Mac 使用的預覽版（arm64）。** App 版本 0.3.0，組建編號 7。最低部署目標為 macOS 14.0。尚未在 macOS 14 上實測，也未完成長時間 Release 效能分析。此映像檔不含 Intel 執行檔。

### 安裝前請先確認

App 與內嵌輔助程式採 ad hoc 簽署，可在本機檢查完整性，無法驗證發布者身分。DMG 本身未簽署。此預覽版未使用 Apple Development 或 Developer ID 憑證，未經 Apple 公證或核准，也沒有隨附公證票證。macOS 可能阻擋開啟。若你需要已驗證的發布者身分，請略過此版。

1. 請只從專案的 [GitHub Releases](https://github.com/YinCheng0106/QuotaMew/releases) 取得檔案，將 `QuotaMew-v0.3.0-beta.2.dmg` 的 SHA-256 與發行頁上的值比對。相符只代表檔案內容一致，無法證明發布者身分。
2. 先結束正在執行的舊版，再打開 DMG，將 QuotaMew 拖入「應用程式」，退出磁碟映像檔，從「應用程式」開啟。從組建 5 或 6 覆蓋升級及系統權限是否保留，仍待實際安裝驗證。
3. 若 macOS 無法驗證開發者，只有在信任來源且已核對檔案時才考慮繼續。嘗試開啟後，若「系統設定」→「隱私權與安全性」提供此 App 的「強制打開」，可自行選用，再確認「打開」。若校驗碼不符、系統警告檔案已損壞或含惡意軟體，或管理員禁止安裝，請停止。詳見 [Apple 說明](https://support.apple.com/zh-tw/102445)。

### 相較 beta.1 的變更

- **Codex 額度**在初始化成功後才查詢，改善斷線處理與額度缺值顯示。保留相容的獨立及舊版執行環境支援。ChatGPT 更新仍可能改變內附程式的位置。
- **帳號活動**仍須主動啟用，與額度查詢共用 Codex 連線，清除失效資料，僅在記憶體中保留目前快照。切換帳號後請按 ⌘R 重新整理。
- **活動洞察**顯示平均值與用量最高的日期，資料涵蓋足夠時可與前期比較。未回報與回報零用量分開顯示。Token 用量不能直接換算帳單。
- **程序與提醒**改善斷線及結束 App 時的子程序回收，限制時鐘調整造成的更新延遲，送出提醒前再次確認是否符合條件。
- **隱私與介面**減少診斷資訊中的敏感細節，加強數值與時間驗證，改善原生介面的缺值呈現、鍵盤焦點與提供者控制項停用說明。
- **Claude Code 仍為實驗性／尚未驗證（Experimental / Unverified）。** 內嵌輔助程式須手動設定，QuotaMew 不會自動安裝或改寫狀態列。快照只保留額度視窗、必要版本資訊及擷取時間。真實訂閱帳號尚待驗證，Claude 通知維持停用。
