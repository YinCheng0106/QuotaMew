# QuotaMew 接手清單 · 2026-12-13

> **後續整合**　原始結果已固定在兩個儲存庫各自的 `refs/checkpoints/beta-2/pre-integration`。從 App `review/beta-2-integration` 和網站 `review/release-snapshot-integrity` 接續。五項 Codex 唯讀測試已在隔離 Debug 身分執行。下一步及仍需授權的關卡見[beta.2 整合報告](BETA_2_INTEGRATION_REPORT.md)。下列分支與待辦是原計畫結束時的紀錄。

先讀[工程紀錄](PRODUCT_COMPLETION_PROGRAM.md)與[來源決策](providers/2026-12-revalidation.md)。保持現有 stable v0.2.0 (5) 和 preview v0.3.0-beta.1 (6)。開發版 0.3.0 (7) 未封裝、未發布。僅建議在真實驗收後準備以 Codex 可靠性為主的內部候選，暫不發布 1.0。

## 位置與整合

- App 原工作樹 `feat/claude-provider-foundation`，實作及驗證腳本截至 `ee20f65b73ed7089e2fabc201acbc440b2b12a43`，後續為報告。遠端同名分支 `1457f6b2e14fd58e75acb74de5858d54d559f3ae`。原本未推的四筆如下。
  - `36fbe90b057be1a9184c41f80477f87332d9b313` M3
  - `235e542f8fa44ffcbd178d0ffdf4ffc6f5d773f3` M2B／M3 紀錄
  - `9c760365c4b40ba96225a6d7e604a5cd3bdc106c` M4
  - `d58fc5ce50a75643cafc0e9a6ade28b1395aa1ca` 本輪起點
- App main `924df240b0311bb82c261692beae18204d8b94f7` 已合併 [PR #1](https://github.com/YinCheng0106/QuotaMew/pull/1)。網站 main `830e8e7a964255da142a1bbc749e002ddb5ddf8e` 已合併[網站 PR #1](https://github.com/YinCheng0106/QuotaMew-docs/pull/1)。兩邊均無開啟的 PR。本輪沒有推送或新增 PR，尚無對應 URL。App Actions 0 runs。網站最近三次 [47898399014](https://github.com/YinCheng0106/QuotaMew-docs/actions/runs/47898399014)、[46490584839](https://github.com/YinCheng0106/QuotaMew-docs/actions/runs/46490584839)、[45233267010](https://github.com/YinCheng0106/QuotaMew-docs/actions/runs/45233267010) 都是遠端 main 成功，未涵蓋本機變更。
- 網站原工作樹 `codex/release-snapshot-integrity`，提交 `78a5ca441b22ce64bc75983f57cafb133753b69f` 與 `307c976728564fb440ade813594d20e797fa1d37`。禁止推送 codex/ 分支。經授權後再選用非 codex/ 的一般分支送審，勿部署。
- 重新檢查 `git status -sb`、`git ls-remote --heads origin` 和 `git log --oneline main..HEAD`。保留舊分支與本機產物。需另取得對外推送、開 PR 授權。建議 Draft 分別審查原 Claude 基礎與 UI、程序／刷新／通知、分析研究、散布工具、網站。現有歷史是線性提交，含跨項目修改，拆分前應逐筆核對依賴，勿直接 cherry-pick 整串到 main。無自動合併。

## 送審定位

|範圍|定位用提交|主要驗收|
|---|---|---|
|Claude／M4|原有 M3、M4 加 `5505694563f970b04b0ffaa463b3097519fef73f`、`c0c570273045c1425f89bcbf55d1a577dffca1a5`、`749bb131281b184a54de0863091574350cdae30c`|私有命令檔、原生畫面與狀態時間。維持實驗性限制。|
|程序與可靠性|`bc95d871e66a7d4a38653b74492db24f7cad8b3b`、`4ec82f078c0308ed96ccd8309e52b91e717b311f`、`5e3db4f1ee5700d23d185c10809f284b850eb28f`|連線失效、終止回收、提醒有效性。|
|分析|`3f5bd8d629407dd89ba1ad15b3c6f8b0c3cf248c`|只含純計算、模擬與測試內探針。|
|散布及驗證|`923dd7ca3f008ac8d619326ac27615d1d3fddaf9`、`95d49a2705f174e05b7142c6f5d4e15e5fa59349`、`083a425d0ac9a42acb450b4f2c411fbb1bb0dbc4`|檢查候選、檔案排重、完整測試與網站契約。|

## Claude M2B 最短路徑

1. 須另有明示授權及已登入、可取得訂閱額度的相容 Claude Code。核對實際執行版本、[官方狀態列契約](https://code.claude.com/docs/en/statusline)與有效設定來源。不是以 PATH、安裝版本或合成樣本推定方案。受管理、被覆蓋或信任狀態未知就停止。
2. 另確認是否允許調整該環境的 statusLine。僅在可復原的測試設定先預覽差異，保留原欄位的確切值或不存在狀態。沒有自動安裝程式。明示確認原有命令可接收完整 stdin、接受 `/bin/sh /dev/fd/3` 的 `$0` 和 FD 3、2 秒與 64 KiB 上限。拒絕同檔及不安全權限。
3. 由使用者正常操作觸發事件。只記錄通過與否及版本，對照官方顯示的各視窗比例、僅重設、缺欄、時間單位、過期、停用與重新啟用。核對既有 renderer 顯示和退出行為、快照只有白名單欄位、未產生 Claude 通知。不得保留原始事件、帳號、命令、工作區或真實畫面。
4. 比對目前設定仍與已套用內容一致才復原，遇到衝突停止。驗證原狀態列恢復，僅清除此次獲准建立的資料。記下可重現結論及差異。未完成前維持 Experimental / Unverified，通過後仍須獨立評估支援層級與通知資格。

## 其他關卡

- 以 `QUOTAMEW_WEBSITE_REPO="$PWD/../quotapulse-docs" bash scripts/verify-local.sh` 重驗。既有證據為 626 passed、7 opt-in skipped、0 failed，另有 100 次合成重連、28 項 Python、166 項網站、172 張合成內容畫面。使用 [Runtime Testing](RUNTIME_TESTING.md) 重建，不依賴暫存目錄。
- 經授權才分開執行 Codex 額度、Activity 四層與真實通知。測同連線換帳號後手動刷新、來源修訂、離線、睡眠喚醒及通知實際送達。舊正式 App 曾因工具解析被意外另開，詳見工程紀錄。剖析僅可附加已驗證的隔離 PID。
- 人工驗收需可操作的 Mac。核對左右鍵選單、釘選、窄版捲動、設定三分頁、首次使用鍵盤焦點、⌘R、VoiceOver 順序與日期缺口。另測 macOS 14、Intel 與長時間 Release。隔離流程空閒 RSS 高於 50 MB。Allocations attach 失敗，勿用短測或零洩漏摘要替代長測。
- [發行程序](RELEASE_MANIFEST.md)列出身分、編號、失敗復原與套件驗證。需授權的 Developer ID、團隊與公證設定，並另取得上傳、發布與部署許可。不得覆蓋舊 tag、asset 或重用已保留的 build。完成 Developer ID 簽署、下載隔離與實際升級驗收前維持公開散布關閉。
- 不重做已否決的歷史、runway、推測週期或 Gemini 探測。僅在出現可驗證帳號與週期連續性，或正式免提示詞契約時重開研究。
