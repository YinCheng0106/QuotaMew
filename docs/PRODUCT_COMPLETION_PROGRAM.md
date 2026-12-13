# QuotaMew — Road to Production 1.0

> 此處保留原計畫的結果與當時限制。後續實際 Codex、分支保存、資源量測與送審狀態見[beta.2 整合報告](BETA_2_INTEGRATION_REPORT.md)。

2026-12-13 工程紀錄。目標為提高下一版候選品質，沒有發布、合併或部署。公開狀態以 GitHub Releases 為準，實作狀態以本分支為準。

## 相依順序與驗收方式

|工作|依賴與驗收|
|---|---|
|A 既有功能|先固定本機與遠端基準，重驗 Claude M4、Codex Activity 與原生介面。|
|B 架構可靠性|從 A 的失敗路徑查核輸入、關閉、取消與通知的生命週期。|
|C 新能力|依官方契約和安裝版 schema 決定歷史、節奏、預測、其他來源的界線。|
|D 資源|以 A 的基準對照 B，固定測試負載，區分使用者 App 與合成執行環境。|
|E 隱私與安全|在 B、C 的讀取、執行與保存邊界做負向測試，先於打包。|
|F 品質|各子系統跑針對性測試，整合後重建並跑全套，另外記錄手動關卡。|
|G 散布|以已發布版本為不可變基準，核對網站、manifest、helper 及升級，沒有對外寫入。|
|H 獨立審查|以 main 為基底再次審查差異，對確認問題重測後才決定推薦範圍。|

## 起始狀態

- 使用唯一原工作樹 `feat/claude-provider-foundation`，起點 `d58fc5ce50a75643cafc0e9a6ade28b1395aa1ca`，無暫存、未提交、stash 或 skip-worktree。遠端同名分支 `1457f6b2e14fd58e75acb74de5858d54d559f3ae`，原有四筆未推提交保留。
- 本機與遠端 main 均為 `924df240b0311bb82c261692beae18204d8b94f7`，已合併 [PR #1](https://github.com/YinCheng0106/QuotaMew/pull/1) 的 `feat/activity-insights-foundation`（`a50ecda19862a5c1d299b0ef261f5d37e0524910`）。GitHub 只剩 main 與 Claude 兩個分支，本機舊 Activity 追蹤參照保留。沒有開啟中的 PR，Actions runs 為 0。
- GitHub 共 9 筆公開發行。[穩定版 v0.2.0](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.2.0) 和 RC.2 指向同一 `3a63921fced7ed7fd68b4ddbc9c5b09e8c97be95`，DMG SHA-256 同為 `6e4e11d5fb033943a38ed418415d2886771d9138a38efdddf808c29de8e66230`。[預覽版 v0.3.0-beta.1](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.3.0-beta.1) 指向 `87485c2e1ac65c90718a091cb2e521d8443519b3`，build 6，DMG SHA-256 為 `93ed9d7e5bce679eea8930110a49ddbd5d786095ba23c87ee194bdf67fd2b924`。以上取 GitHub asset digest，未重新發行。網站原工作樹 main 起點 `7f376675dc8720a4b9277ed2b6374d33e3f16566`。
- macOS 27.2.1 arm64、Xcode 27.2 (27B52)、Swift 6.4.2，deployment target 14.0。初始 Debug 非平行 XCTest 608 項，601 通過、7 跳過、0 失敗。收集 144 張原生合成畫面及三次 Thread Performance Checker 警告。使用者運行中的舊版與既有發行目錄均保留。

## A、B　既有功能與可靠性

### 選單列與原生視窗

- 左鍵 Dashboard、右鍵原生選單。保留單一 status item、釘選／自動選擇、用量／剩餘比例與 Overview。主要額度優先於 Reserve，釘選來源停用時不暗中替換。錯誤、無資料、過期、更新中和停用分開呈現。Claude 僅有重設時間時不顯示虛構用量，沒有有效觀測時不沿用先前數字。
- Dashboard 348 × 500，卡片區可捲動，刷新、設定與退出保持可達。設定保留一般、提供者、通知三個原生分頁；使用者切換提供者後重新建立診斷，複製前再驗證有效期。首次使用畫面顯示支援狀態、隱私與略過選項。維持 Activity 獨立視窗，手動更新與 ⌘R 共用相同模型。未加入額外常駐控制項。
- M4 使用真實 SwiftUI 元件及合成狀態。兩語系（en、zh-Hant-TW）× 兩外觀 × 348／420／560／760 pt × 10 個狀態（雙視窗、各單一視窗、僅重設、等待、無效、不支援、失效、不可用、停用）共 160 張。另以合成服務與隔離偏好設定產生 12 張 Dashboard、Settings 一般頁與首次使用畫面。抽查英中、明暗、窄版。初版無邊框測試主機令 tab 寬度為負，改用有尺寸的 NSHostingController 待首輪版面完成。擷取只覆蓋內容區，系統工具列、捲動終點及鍵盤焦點需人工確認。Activity 測過 420／560／760 pt、兩語系與外觀的原生尺寸限制、座標軸密度、鍵盤及朗讀文字。這些檢查不能證明實際 VoiceOver 導覽。
- M4 達成離線產品檢查。未自動安裝 bridge、讀寫真實 Claude 設定、啟用 Claude 通知或進行 M2B。啟動、錨定、切換及失效由能力與狀態共同控制。未驗證的真實使用情境見[交接清單](PRODUCT_HANDOFF.md)。

### Codex Account Activity 與 Insights

依 [OpenAI app-server 文件](https://learn.chatgpt.com/docs/app-server)及本機 schema 重查。來源日期以 Gregorian 日運算，使用最新已回報日期為錨點，沒有本機時區換日或強制對齊今天。reported zero 計入分母，missing 不計入，空資料不推算。已回報總和檢查溢位，平均依整數商餘四捨五入，最高日同分選最近且保留同分日數。前後各 7／30 日都完整才比較，零基準、低於 1%、溢位及日期超界分開處理。大數百分比採全寬運算。日資料修訂採整份快照替換，無歷史合併。維持既有涵蓋率及文字替代，不增加分數、費用換算或重複的趨勢圖。

同一連線內靜默換帳號仍可能暫時保留舊畫面。切換後須手動重新整理。停用、連線失效及重連不得帶入舊世代的結果。Activity 只重用健康額度連線，不另開程序。服務拒絕超量排隊、比對回應 ID、序列化 RPC，在重連前等候失效通知與回收。正常健康時保留既有共同連線的代價為一個常駐子程序，真實 app-server 的長時間成本仍未量測。

### 時間、取消與通知

初期加入三個回歸案例，重現七個失敗斷言。現在在第一次暫停前記錄啟用世代，停用後再啟用不能復活舊結果。關閉、取消及重疊刷新均有測試；睡眠中累積的有效需求在喚醒時合併。時鐘倒退超過 5 分鐘、樣本逾 15 分鐘或逾 reset 時移除 Claude 舊數值。時鐘前移 899 秒時重新安排剩餘 1 秒的工作，倒退則限制最長等待，未新增全域 timer。

通知先更新必要的本機重設判定基準。啟動與偏好變動清除不合資格的排程，送出每一筆前後依當時時鐘及延遲重新確認有效性。第一筆暫停 16 分鐘時第二筆不標記為已通知。加入前先記錄以保證至多一次，系統加入失敗可能少一次提醒，無法撤回系統已送達的內容。未改動使用者通知權限。

## C　額度、歷史與新來源

[五項來源、週期條件、保存方案與模型比較](providers/2026-12-revalidation.md)記錄官方來源、安裝版差異、限制與拒絕理由。已實作純函式 QuotaPacing 與只編入測試的 OpenCode Go 解析器。沒有把 rolling window 當成固定週期，沒有啟用節奏 UI、Gemini CLI、OpenCode 線上整合或任何新認證流程。Codex／Claude 均無法證實每筆觀測的帳號連續性，單次工作階段也不建立歷史。12 組模擬的六種模型最差皆相差 60 個百分點，耗盡時間不適合呈現。

## D　效能與資源

測試機為上述 arm64 Mac，期間有其他 Xcode 工作負載。使用隔離的 Release 合成程式入口與正式 Activity window、model、service，沒有使用真實帳號或正式 Codex child。記憶體取程序 RSS、malloc 使用量及 block 計數；CPU 以程序耗時差除以量測秒數。啟動只涵蓋 main 至 didFinishLaunching。單次短樣本可查生命週期問題，不能宣稱穩態上限或效能加速。

|相同流程|首輪 Release|最終 Release|
|---|---:|---:|
|main 至 didFinishLaunching|64.34 ms|84.24 ms|
|空閒 RSS|57,622,528 B|57,704,448 B|
|首次開啟 RSS|107,331,584 B|108,347,392 B|
|重開 100 次時 RSS|120,291,328 B|121,176,064 B|
|關閉穩定後 → 再刷新 100 次 RSS|116,129,792 → 116,129,792 B|117,014,528 → 117,014,528 B|
|同區間 malloc 使用量|12,437,696 → 12,440,960 B|12,414,000 → 12,417,264 B|
|啟動後約兩秒空閒 CPU|0.046%|0.064%|

- 最終執行總長 14.63 秒，視窗開啟約 2 秒 CPU 1.10%，關閉後首段約 2.1 秒 1.05%，再等約 2.1 秒 0.052%。對應 interrupt wakeups 為 69、143、1，idle wakeups 都為 0。FD 維持 3，child 0，執行緒 7 → 15，100 次刷新後仍為 15。觀測到 malloc block 數 51,351 → 51,357，無法據此認定有洩漏。最終版另追蹤第 101 個視窗和內容控制器，關閉後 weak 參照全部釋放。101 次來源讀取中，重開視窗造成 0 次額外讀取。RSS 未回到啟動值，**未達 50 MB 目標**。未找到足以支持變更原生視窗或常駐快取的證據。
- Time Profiler 以隔離程序 PID 附加。5,218 列含 7 列無 stack，4,612 筆主執行緒有效樣本中 3,569 筆含 NSWindow、2,707 筆含 layout、2,319 筆含 display，類別可重疊。沒有 NSCondition 或 waitUntilExit frame。此流程沒有 Codex 子程序，不能用於推論真實 RPC 延遲。Allocations 模板附加失敗，沒有採用該 trace。另以 `leaks --noContent --quiet` 檢查新一輪隔離 Release 程序，在最後一個視窗關閉、100 次刷新及 service shutdown 後回報 0 筆、0 bytes。這個時間點不排除仍可達的記憶體或其他流程的洩漏。
- 獨立 Debug 合成 100 次重連。初次 Thread Performance Checker 6 次指向 `ManagedCodexConnection.requestStop` 的 NSCondition.wait。timeout 或取消取得 stop 後，另一個呼叫端在協作執行緒上等待。先改 continuation 與重連前的清除順序，再以獨立序列佇列保證應用程式退出同步等待。中間版與最終版警告都為 0。三輪 4.44／4.11／6.04 秒，最終 FD 6 → 10 → 6、子程序 0 → 1 → 0、執行緒 7 → 9、RSS 86,851,584 → 83,001,344 B。未調高 QoS。這是可重現的回應風險，只有結束 App 時保留同步等待；未量化 actor 排隊延遲、跨日洩漏與真實服務成本。
- **量測事故**　早期 xctrace --launch 經系統解析到已安裝的正式 App，意外額外啟動兩個實例，其中一個有 Codex 子程序，可能觸發一般刷新。未檢查其內容，無法排除正常服務通訊或本機狀態變動。已依本次測試專用參數識別並停止這兩個實例，確認相關子程序已結束，保留原先執行中的舊版。丟棄這次量測。修正後檢查獨立 bundle ID、入口標記，直接以絕對路徑建立子程序，確認程式回報 PID 等於持有的 child PID 後才 attach。這次事故不列為真實來源驗收。

## E　安全與隱私

- 重新檢查 Codex 可執行檔的 bundle 名稱、識別碼、祖先權限與 canonical package 邊界，保留版本相容備援。直接啟動程序，不解析認證檔與互動輸出，不把回應插入命令。來源失敗只回傳分類。Codex bucket 數與 ID 有限額；超界數字、非有限日期、Double 與 Int64 邊界及不可信已保存基準均有回歸測試。拒絕無效資料優先於呈現誤導數值。
- Claude helper 固定解析上限、UTF-8、精確長度、權限、硬連結與 inode，使用目錄描述符、原子替換與世代複驗。在命令檔與快照相同的兩種參數順序均能重現覆寫，修正後退出 64，沒有輸出，原檔不變。既有 renderer 是使用者明示信任的程式，可讀完整原始事件；命令以獨立 pipe 提供，避免出現在 argv。測過輸出阻塞、斷管、取消、逾時與還原檔案旗標。2 秒／64 KiB 的有界輸出適用於 pipe，不能保證作業系統磁碟寫入不阻塞。
- 真實服務測試一律要求當次環境旗標與 Debug 身分，移除可殘留的偏好設定開關。XCTest host 採獨立 suite 與假通知服務。合成敏感字串只用於驗證輸出白名單。沒有新增 App 網路客戶端、雲端服務、工作階段掃描或用量資料庫。使用者本來信任的供應商程序、系統服務及 renderer 的外部行為不在此保證內。

## F、G　整合驗證及發行邊界

|項目|結果與範圍|
|---|---|
|Debug 與 Release|同一開發分支 macOS arm64 分別 clean build 通過，兩者使用 ad hoc、0.3.0 (7)。實際 app／helper 均可執行，架構及 minos 14.0 相符，識別碼正確，strict codesign 通過。Release 兩個 CodeDirectory 均有 runtime。未使用 AppIntents，Xcode 提示略過該 metadata。|
|Debug XCTest|初次整合 632 項中 2 項失敗、7 跳過。設定測試使用 2033 年的固定日期，修正成以單一當次時間為基準的 mock。加入原生畫面測試後三輪全套均 633 項，626 通過、7 跳過、0 失敗。保留逐項統計的最後一輪約 25 秒，逐名對照 Xcode 列舉的 52 個 suite。負寬度測試視窗警告與 Thread Performance Checker 均為 0。|
|預期跳過|Codex 額度、Activity adapter／service／model／window、系統通知共 6 項真實 opt-in 未執行。另 1 項合成重連壓測在專用程序獨立通過，不併入 626。|
|發行工具|Python 共 28 項通過，含實際網站解析器、非單調 build、歷史雜湊、bundle、簽章合成反例、摘要、並行寫入、掛載清理、測試清單缺漏。使用不含真正 app 的合成目錄另實測 UDZO 建立、verify、唯讀 attach、應用程式捷徑、detach 與檔案狀態不變。沒有建立本版候選。|
|網站|既有工作樹 main 先 fast-forward 到已合併的 [網站 PR #1](https://github.com/YinCheng0106/QuotaMew-docs/pull/1) `830e8e7a964255da142a1bbc749e002ddb5ddf8e`。本機 `codex/release-snapshot-integrity` 的 types:check、lint、166 項測試通過。無權杖 `release:sync --check` 核對 stable、preview 都未變動。[公開首頁](https://quotamew.yincheng.app/) 回傳 200 並包含兩個版本。未部署。|

以 [GitHub Releases](https://docs.github.com/en/rest/releases/releases) 資產大小與 SHA-256 驗證 manifest 位元組，拒絕同 tag 改寫、同次同步中的 build 衝突、低 build 的舊 preview。App 工具保留已發布的 beta.1 特例，其餘候選需較高版本與 build，私有 staging、獨佔寫入、以 build 及 digest 保留編號。不同機器或清掉 dist 後仍需人工核對發行帳冊。manifest 不覆寫不同內容，驗證使用相同 canonical bytes。手動離線比較 [SemVer](https://semver.org/)、預覽選擇、build、OS 和散布簽章。無網路更新或自動安裝。Apple Development 只限測試，本機未找到 Developer ID Application 身分，未進行公證或上傳。詳細見[發行與復原](RELEASE_MANIFEST.md)。

[本機重驗流程](RUNTIME_TESTING.md)採不平行的 Xcode 測試、逐名核對測試結果及明確啟用網站交叉檢查。此次分段執行 clean build、全套測試，再以 `scripts/verify-local.sh --check-existing` 重驗現有結果。既有產物模式無法獨立證實來源 SHA。最後在 `ee20f65b73ed7089e2fabc201acbc440b2b12a43` 另以全新暫存目錄執行完整 `bash scripts/verify-local.sh`，包含網站 parser，結束碼 0。暫存產品、trace、畫面和詳細輸出於記錄統計後移除。

## H　獨立維護者複查

分別審閱 main 到開發分支的 Claude／M4、Codex／Activity／通知，以及 App／網站發行工具差異。獨立審查採唯讀，主線以可重現的失敗或明確程式路徑確認，再修改和複驗。

|分級|確認項目與處置|
|---|---|
|CRITICAL|未發現已確認項目。|
|HIGH|1. 終止通知可能略過正在回收的子程序。以先關 stdout、忽略 TERM 的子程序重現失敗，原子註冊、保留 retiring 與同步 join 後通過。2. 持久偏好可啟動真實檢查，改為六個單次旗標及 Debug 身分硬限制。3. 相異 tag 可重用新 build，改為獨佔保留、網站跨批次與同批次比較。三項已修正，跨機發行仍需帳冊。|
|MEDIUM|命令檔被快照覆寫、改時後 UI 未即時失效、診斷混用舊狀態、逐筆通知過期與啟動偏好遺漏、最後視窗未納入檢查、manifest 覆寫、過舊 preview、簽章 ID 與 team 未限制、部分測試被當成全套。均已補正。Developer ID 真實簽章驗收保留。|
|LOW|Debug reader 計數改由讀取工作結束時更新；補上模擬器已知道斷點的限制、錯誤型別與舊版文件說明。不新增推測性資料層、預測 UI 或改變 QoS。|

## 產品決策

|狀態|內容|
|---|---|
|A 已實作且可重現|刷新與取消、時間與通知判定、輸入限制、Activity 投影與失效、Claude 離線 helper／M4、純節奏計算、離線發行與測試工具。|
|B 需人工驗收|實際選單與 Settings 工具列、鍵盤焦點、VoiceOver、睡眠喚醒、通知送達、升級、長時間資源。|
|C 實驗性|Claude Code 保持 Experimental / Unverified。OpenCode 只是測試內契約探針，沒有 App 支援。|
|D 已研究而延後或拒絕|額度歷史、節奏 UI、burn rate／runway、Gemini 與 OpenCode 線上介面、重複的 Activity 洞察、自動更新。|
|E 外部條件|合格 Claude 環境與明示授權、真實 Codex／系統通知測試授權、Developer ID 與公證、Intel 及 macOS 14 實機、遠端整合授權。|

建議下一步為既有 Codex 額度、通知可靠性與已推出的 opt-in Activity 修正之內部候選。Insights 經人工介面驗收再考慮預覽。Claude 未通過 M2B，不能提升支援層級、安裝或宣稱通知可用。此分支含未通過發行驗收的功能，不能整支直接向大眾散布。保持現有 stable 與 preview，暫不發布 1.0。參閱[提交與交接清單](PRODUCT_HANDOFF.md)。
