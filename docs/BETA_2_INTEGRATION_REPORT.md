# QuotaMew v0.3.0-beta.2 本機整合與候選驗收

2026-12-13（Asia/Taipei）　**QUOTAMEW BETA.2 INTEGRATION COMPLETE — MANUAL OR EXTERNAL GATES REMAIN**

**決策**　可送內部程式碼審查。建議下一次預覽使用 `v0.3.0-beta.2`，App 版本 `0.3.0`、build `7`。目前沒有新的 DMG、manifest、tag、PR 或部署。公開散布仍關閉。

## 1　來源與保存

|儲存庫|起始分支與完整 HEAD|main 與遠端狀態|送審分支|
|---|---|---|---|
|[App](https://github.com/YinCheng0106/QuotaMew)|`feat/claude-provider-foundation` · `5f6de03fc41b459b830ad5b2c508ab282e5b71e0`|本機和 origin/main 均為 `924df240b0311bb82c261692beae18204d8b94f7`，origin/feat/claude-provider-foundation 為 `1457f6b2e14fd58e75acb74de5858d54d559f3ae`|本機 `review/beta-2-integration`|
|[網站](https://github.com/YinCheng0106/QuotaMew-docs)|`codex/release-snapshot-integrity` · `307c976728564fb440ade813594d20e797fa1d37`|本機和 origin/main 均為 `830e8e7a964255da142a1bbc749e002ddb5ddf8e`，遠端只有 main|本機 `review/release-snapshot-integrity` · `0ff197bbfd94c187f84990fc6c01068a7eb6313c`|

- 兩邊在建立送審分支以前都以僅能新建的 `git update-ref` 保存 **`refs/checkpoints/beta-2/pre-integration`**，分別指向上表起始 HEAD。可在各儲存庫以 `git rev-parse refs/checkpoints/beta-2/pre-integration` 查核。原始分支、main、既有發行目錄、舊追蹤參照及使用者原先啟動的 beta.1 均保留。兩邊各一個工作樹，起始無暫存或未提交變更、stash、skip-worktree，未切換工作目錄、複製儲存庫或重寫歷史。
- App 的 main 是原始 HEAD 的祖先，兩者之間的歷史為線性。原始差異 102 檔、+6,910 / −613，共 31 筆。前 5 筆已在遠端功能分支，接著是 `36fbe90`、`235e542`、`9c76036`、`d58fc5c` 四筆，再加 22 筆工程計畫提交。`ee20f65b73ed7089e2fabc201acbc440b2b12a43` 到 `5f6de03` 只變更兩份 README、PRODUCT_COMPLETION_PROGRAM 和 PRODUCT_HANDOFF。舊 Activity 分支 `a50ecda` 已經由 [PR #1](https://github.com/YinCheng0106/QuotaMew/pull/1) 合併，遠端同名 head 已不存在。
- 網站 main 是原始 HEAD 的祖先，原兩筆 `78a5ca441b22ce64bc75983f57cafb133753b69f`、`307c976` 均保留。最終 main 以後共 3 筆，8 檔 +238 / −52。未推送 codex/。
- 兩邊均無開放 PR。App 本機、遠端的 9 個 tag 物件與解參照提交一致，GitHub 9 筆公開發行、無草稿。涵蓋 v0.1.0、v0.1.1、v0.2.0-beta.1～3、v0.2.0-rc.1～2、v0.2.0、v0.3.0-beta.1。網站無 tag 或發行。App 原先沒有 GitHub workflow 或 run。

## 2　整合順序與範圍

```text
v0.3.0-beta.1 (87485c2) → Insights 06f8821 + a50ecda → main 924df24
  → A capabilities + passive helper + M3/M4
  → B shared lifecycle ↔ C Codex / Activity and native presentation
  → E helper-aware verification + acceptance fixes → one App review
  D offline functions / test-only parser   [no provider or UI edge]
  F documents the corresponding stages
website main 830e8e7 → 78a5ca4 → 307c976 → 0ff197b   [independent review]
```

|類別|原始分支各提交的主要內容|相依與可拆範圍|
|---|---|---|
|A Claude 基礎與 UI|`f56a4de` 能力與通知、`987dd08` 快照契約、`279a02f` helper、`36fbe90` M3、`9c76036` M4、`5505694` 輸出與命令檔、`9d3d7ac` 缺值顯示、`c0c5702` 同檔防護|M4 同時改 Activity、設定、選單與本地化。後續 B 的啟用世代與通知資格、E 的巢狀簽章都依賴此基礎。不能單獨交付早期 helper。|
|B 共用可靠性|`bc95d87` 暫停前世代、`f244412` 程序與失效、`3bc9a1d` 數值與期限、`749bb13` 診斷與時鐘、`4ec82f0` 同步回收、`a803aac` 改時排程、`5e3db4f` 通知逐筆檢查|程序回收與 Activity 失效共用連線生命週期。倒數、選單、提醒判定共享輸入上限，同時涉及 A 和 C。|
|C 現有產品與 Activity|`9c76036`、`f244412`、`3bc9a1d`、`749bb13` 的 Activity、原生操作、數值和診斷部分|Account Activity 已在 beta.1，Insights 已在 main。這次只送審其整合差異，避免重複套用。|
|D 離線研究|`3f5bd8d` 純 QuotaPacing、模擬、OpenCode Go 測試解析器與研究|技術上可獨立審查。保留原線性歷史，無產品呼叫、認證、儲存、網路或 UI。|
|E 發行與驗收|`0c72a4a`、`5e3d8c4`、`ee20f65` 隔離效能，`d4d283e` 真實測試限制，`923dd7c`、`95d49a2` 版號、封裝與簽章，`bd8d035` 原生畫面，`083a425` 全量測試清單|合成測試可單獨跑。完整閘門依賴 M2A helper、M4 元件、七個 opt-in 與 build 7，主專案檔不能拆散。|
|F 文件|`e8e0152`、`1457f6b`、`235e542`、`d58fc5c`、`9620ef4`、`7e5705c`、`5f6de03`|研究與歷史可單讀，`7e5705c` 包含品牌回歸測試，與 README、CHANGELOG 一起驗。|

**送審切法**　App 保持同一條可逐筆複核的分支。硬拆 A/B/C 會留下尚未加固的 helper、失效或通知路徑。E 和 F 直接驗證同一套產品。網站可獨立合併，只有 manifest 契約需交叉測試。無須協調部署。

**提案內容**　Codex 配額、Account Activity、Activity Insights、原生 UI、程序與通知可靠性、隱私及發行驗證。Claude 保持 Experimental / Unverified，可連同被動 helper 封裝。沒有 App 呼叫安裝或啟動 helper 的路徑。啟用提供者僅允許讀取相容快照。M0、M1、M2A、M3、M4 為離線證據。未讀取真實 Claude 設定、命令或憑證，未寫真實快照、安裝 bridge、啟用通知。M2B 僅在另有合格登入環境及明示授權後依[交接步驟](PRODUCT_HANDOFF.md)驗收。沿用 QuotaPulse 識別碼及資料位置。

**排除**　不提供額度歷史、runway、Usage Pacing UI、Gemini/OpenCode 正式來源、外部 Reset Intelligence、自動更新或 Claude 已驗證支援。[既有研究決策](providers/2026-12-revalidation.md)維持不變。

## 3　獨立審查與修正

按程序與通訊、生命週期與通知、散布與檔案三個方向獨立審查，再逐項比對原始碼和失敗重現。網站另行審查。下表為本機整合追加的修正，未發現仍待解決的重大或高風險缺陷。

|風險與提交|重現證據|修正及複驗|
|---|---|---|
|中 · B `b4fb3b2`|休眠中或通知評估暫停時，注入時鐘倒退一小時，原本 900 秒的刷新延到 4,500 秒。送出第一筆時回退兩分鐘會繼續送第二筆，第一筆也未清理。等待 Claude 清理期間關閉通知，重開可能補報過去重設。|排程與喚醒共用延遲上限。逐筆核對新鮮度、重設與門檻，撤銷失效請求。暫停前保存重設觀察基準，提供者世代獨立失效。四個回歸案例先失敗後通過。|
|高 · B/C `30b2ccd`|子程序關閉 stdin，獨立 FileHandle 寫入以預設 SIGPIPE 處理會退出 141。拒絕初始化之後的模擬成功回應原先仍會被接受。|僅對自己的管線套用 F_SETNOSIGPIPE，失敗改走錯誤處理，獨立測試退出 0。核對初始化 ID 和成功結果，再通知 initialized 和送出 RPC，共用原請求期限。兩項回歸通過。|
|高 · B `30b2ccd`、`0caef78`|忽略 TERM 的測試子程序已消失，超過 45 秒仍卡住，866 份樣本都在 NSConcreteTask 的 waitUntilExit 路徑。只終止經核對的測試主機，該輪不計通過。|專用佇列先 TERM，約 0.5 秒後必要時 KILL，後續至多輪詢 200 次、每次 10 ms。未確認回收前不得重疊啟動，延遲回收時內部的 noResponse 會轉成 launchFailed，其餘提供者可繼續刷新。除錯計數於回收後更新。兩個頑固子程序測試各連過六輪，最後再跑兩例亦通過。未強迫核心延遲回收超過輪詢上限。|
|高 · E `2b15d83`|散布測試修正前六處斷言失敗，涵蓋更高 build 先保留、checksum 與保留紀錄共用 inode、不同架構簽章證據不一致。|目錄不跟隨 symlink，鎖內核對已保留最大 build，獨立 inode 原子建立且不覆寫。逐架構檢查識別碼、Team、首個簽發身分與適用的 hardened runtime、時間戳記。實體簽署仍待驗。|
|中 · E `67a58d4`、`2224945`|真實帳號資料視窗有機會在驗收時顯示，附加工具也需要可證明的目標身分。|真實 Activity 測試禁止顯示視窗，僅檢查狀態。新增受控 EOF、取消、選單與子程序統計。效能工具先核對啟動回報及父子關係，再放行。|
|E/F `4e97a77`、`f6e910a`、`6f56dc4`|缺少公開離線 CI，工程進度與公開版本易混淆，歷史文件含本機路徑。|加入最小工作流程，更新雙語說明、變更紀錄、架構、路線圖、工程交接、執行和散布文件。以相對路徑取代舊個人路徑，原發行紀錄與已公開歷史保留。|

另外複核單一刷新與合併、等待中取消、逾時、關閉時回收，停用後再啟用的世代失效、Activity 整批替換與清除。舊引導狀態、短視窗偏好、舊提醒門檻及去重狀態有遷移測試。Claude 使用限定大小、擁有者、權限、檔案型態和同檔檢查，模擬 renderer 限制輸出與期限，僅容許快照白名單。未把原始回應、私人診斷或現有 renderer 命令放進報告。

## 4　七項選跑驗收

依[本機測試程序](RUNTIME_TESTING.md)逐項選取，一次只設一個 `TEST_RUNNER_<FLAG>=1`，以隔離的 `dev.quotapulse.development.app` Debug 測試主機執行。五個真實案例和一個合成案例的 xcresult 各為 1 通過、0 跳過。真實案例僅使用 [OpenAI App Server](https://learn.chatgpt.com/docs/app-server) stdio 與現有登入狀態，未查閱認證檔、切換帳號、送出模型提示或發動推論。時間為單次測試總長，包含測試流程。

|方法與 FLAG|結果與界限|
|---|---|
|`CodexProviderTests/testLiveCodexProviderWhenExplicitlyEnabled` · `QUOTAPULSE_RUN_LIVE_CODEX_TEST`|通過，最後 5.537 s。定位 ChatGPT 封裝的 runtime，初始化回報 0.177.1，`account/rateLimits/read` 成功。僅 Weekly 可用，5-hour 和 Luna Reserve 均未提供。三個 Single 選項皆吻合，未將缺值填零或替換成別的額度。|
|`CodexTokenActivitySourceTests/testLiveCodexActivityAdapterWhenExplicitlyEnabled` · `QUOTAMEW_RUN_LIVE_ACTIVITY_TEST`|通過，2.347 s。`account/usage/read` 回傳非空資料，`startDate` 是合法來源曆日，排序唯一、數值非負且欄位受限。前後額度可查，共用唯一子程序與讀取器，沒有重連。|
|`ActivityServiceLiveTests/testLiveProductionActivityServiceWhenExplicitlyEnabled` · `QUOTAMEW_RUN_LIVE_ACTIVITY_SERVICE_TEST`|通過，4.717 s。服務與記憶體快照相符，停用清空，共用子程序可繼續查額度，關閉回收。|
|`ActivityModelLiveTests/testLiveProductionActivityModelWhenExplicitlyEnabled` · `QUOTAMEW_RUN_LIVE_ACTIVITY_MODEL_TEST`|通過，2.300 s。啟用本身無讀取。以最新回報日為基準，7/30 天的回報日與缺日加總等於預期天數，投影可重算，停用清除。|
|`ActivityWindowLiveTests/testLiveProductionWindowWhenExplicitlyEnabled` · `QUOTAMEW_RUN_LIVE_ACTIVITY_WINDOW_TEST`|通過，7.968 s。離屏控制器驗證期間、手動刷新、重開、失效和關閉。真實內容不顯示，不作視覺證據。|
|`CodexMultiMethodTransportTests/testBoundedSyntheticReconnectResourcesWhenExplicitlyEnabled` · `QUOTAMEW_RUN_ACTIVITY_RESOURCE_TEST`|通過，最後 11.825 s。100 次均為合成重連，詳見第 6 節。|
|`NotificationServiceTests/testLiveDevelopmentNotificationWhenExplicitlyEnabled` · `QUOTAPULSE_RUN_LIVE_NOTIFICATION_TEST`|**未執行**。沒有可見傳送授權。未變更正式或 Debug 通知權限與偏好。|

四個 Activity 案例使用 `30b2ccd` 的產品程式碼與隨後收錄於 `67a58d4` 的離屏測試調整。後續產品差異只有 `0caef78` 的延遲回收處理。最後在 `6f56dc4` 重建測試主機後複跑額度、合成重連與兩項回收案例。未對實際提供者做壓力測試。

額度案例在請求進入前取消，確認原程序可用，接著關閉自己持有的閒置 stdin，等到舊程序消失，再由新程序恢復查詢。關閉後子程序與讀取器歸零。額度與 Activity 請求分別有 5 s 與 2 s 期限。傳輸中取消、逾時、缺日與明確回報零值的區別、前期涵蓋不足、5-hour 和 Reserve 組合由離線測試補足。無法從這次帳號狀態推論其他額度視窗或靜默換帳號行為。

### 通知

離線檢查涵蓋接近重設門檻、重設完成、過期、權限拒絕與失敗、重啟去重、偏好變更、時鐘跳動、睡眠喚醒及清除待送項目。Claude 通知強制關閉。測試使用注入的時間與通知中心，系統時鐘未動。

唯一待授權的通知操作如下。先依[單次驗收](RUNTIME_TESTING.md)確認全新 Debug 主機，僅於另獲同意可出現權限提示和橫幅後執行。人工核對約五秒後的橫幅，測試在六秒後讀取已送達集合並清理測試項目。請勿在該檢查前自行清除通知。

```sh
TEST_RUNNER_QUOTAPULSE_RUN_LIVE_NOTIFICATION_TEST=1 run_tests test-without-building \
  -only-testing:QuotaMewTests/NotificationServiceTests/testLiveDevelopmentNotificationWhenExplicitlyEnabled
```

## 5　原生產品驗收

既有 beta.1 程序保留，沒有再開正式版本。效能與原生驗收均以絕對執行檔路徑直接啟動，在啟動前核對 bundle、執行檔與專用入口，放行前再比對回報標記、PID、UID、父程序與完整執行檔。沒有透過名稱啟動或附加其他 App。

在 `2224945` 用暫時 Swift VFS overlay 將 Release 測試入口接到真實元件，身分為 `dev.quotapulse.beta2.acceptance`。使用 UUID 偏好、合成額度與 Activity、隔離的登入及通知替身。這是一次性本機驗收，測試入口未納入產品，以下記錄重現條件。未執行正式 App 入口與真實桌面端對端操作。

- 以 SystemStatusItemHandle、StatusItemController 和 DashboardPopoverPresenter 接收只送往本程序按鈕的滑鼠事件。左鍵開啟 Dashboard，右鍵進入原生選單追蹤。首輪過早取樣看到彈窗仍在，改以按下和放開相隔 120 ms、等待收合動畫 1.6 s 複驗，willClose 和 didClose 各一次、彈窗已關閉。無須修改產品。
- 固定 Codex，合成短視窗用盡、Weekly 與 Reserve 可用。Remaining / Used 各跑 Single 三種選項及 Overview，按鈕內容與呈現模型 8/8 一致。固定等待來源的 Claude 時不冒用 Codex。失效、陳舊和不可用狀態另有離線測試。
- Activity 工具列存在，⌘R 將讀取次數由 1 增至 2。英文淺色 Dashboard 348 pt、Settings 500 pt，繁中深色 onboarding 600 pt、30 日 Activity 420 pt 的捲動區域均可到底。既有 160 個 Claude 組合和 12 個原生畫面案例重跑測試，沿用既有矩陣，沒有批次重匯圖片。Activity Insights 的計算與缺值語意另由投影測試確認。
- 字串目錄共 298 個鍵，292 個有繁中譯文且格式參數相符，另 6 個是品牌、佔位符或標點。目錄仍有 8 個 stale 標記，未順手刪除。此處涵蓋結構與操作檢查，未聲稱人工 VoiceOver 通過。

## 6　效能與資源

macOS 27.2.1、Apple Silicon arm64、Xcode 27.2（27B52）。執行 [Release 量測腳本](../scripts/profile-m5-activity.sh) 的隔離入口 `dev.quotapulse.m5.resource-harness`，關閉建置簽署，使用合成來源。cadence 取自 `2224945`，後兩輪採 `0caef78` 之後的程式碼，共用同一次獨立建置。主機同時有其他開發工作。記憶體單位為十進位 MB，CPU 是各短窗平均。

|量測|初始閒置 RSS / CPU / 秒|100 次重開後穩定 RSS|再 100 次合成刷新後 RSS|malloc 在用位元組變化|
|---|---|---|---|---|
|cadence|58.18 / 0.0429% / 2.07|73.29|73.45|12,355,536 → 12,358,800|
|leaks|58.20 / 0.0346% / 2.01|109.38|109.40|12,327,232 → 12,330,496|
|Time Profiler|55.61 / 0.0281% / 2.01|108.84|108.86|12,380,224 → 12,383,488|

- cadence 共 148.37 s，入口至 didFinish 約 298 ms，首次開窗 107.20 MB。含最末次關閉在內的 101 個視窗及內容控制器弱參照均釋放，重開額外讀取 0。三輪合成刷新區間皆增加 3,264 B、6 個 malloc 區塊。無子程序。第一輪 FD 3 → 4，執行緒 8 → 12 → 4。兩次手動刷新相隔約 64 秒，等待區間 CPU 為 0.0125%、0.0409%，刷新後 RSS 27.43、24.46 MB。結束時 24.61 MB，FD 4。此短流程未覆蓋長時間 15 分鐘背景週期。
- 另輪 `leaks --noContent --quiet` 於 teardown 後檢查，回報 0 leaks、0 B，FD 維持 3。Time Profiler 匯出 6,971 筆各 1 ms 的目標程序樣本，主執行緒 6,578 筆，包含反覆開窗，不能當作待機占比。Allocations 指定 PID 附加失敗，無有效配置堆疊，沒有降低保護或改以名稱啟動。
- 既有基準約閒置 57.7 MB、關窗 117 MB、CPU 0.064%。本次初始閒置仍高於 50 MB。RSS 受駐留頁面與框架快取影響。malloc 在用量、弱參照與單次 leaks 僅提供互補證據，未完整量化可達物件圖。這些樣本無法證明長時間零洩漏，未找到需要改動架構的持續成長來源，未為數字做優化。
- 最終 Debug 合成重連 100 次，FD 6 → 10 → 6、子程序 0 → 1 → 0、執行緒 7 → 10 → 10，RSS 86.97 → 75.89 → 76.23 MB，Thread Performance Checker 0 警告。此數據僅適用於 Debug 測試主機。
- 最終真實 Codex 子程序只在確認 UID、父程序和持有的 PID 後讀取程序統計。就緒及閒置三秒後分別為 RSS 87.26 → 74.24 MB、執行緒 36 → 35、FD 43 → 37。先前兩次相同觀測為 82.38 → 76.35、84.30 → 71.14 MB。此為獨立的提供者負載，不能加到合成 App 樣本推算整體記憶體。

重現時分別執行 `bash scripts/profile-m5-activity.sh cadence`、`bash scripts/profile-m5-activity.sh leaks`。對每個 Instruments 模板提供獨立私人空目錄，例如 `bash scripts/profile-m5-activity.sh "Time Profiler" "$TRACE_DIR"`。不保留原始 trace、測試包、私人快照或截圖。

## 7　交付驗證與網站

|項目|證據|
|---|---|
|App 驗收基準|乾淨的 `6f56dc4b6179b6920c9d5fd7795e26b2cd0f2470`，tree `d1befd6868a5ecddbfaf67b4cdfb7495df4826da`，網站 `0ff197b`。先後確認兩邊 HEAD。最終提交只新增本報告，未改程式、測試或建置。|
|本機建置|全新暫存 DerivedData，clean Debug、非平行 XCTest、clean Release。兩個 ad hoc 產品均核對識別碼、macOS 14 部署下限、版本、執行檔、巢狀 ClaudeQuotaBridge 與簽章完整性。沒有使用舊產物推論來源。|
|測試|列舉清單與 xcresult 相符，639 項中 632 通過、7 個明列選跑跳過、0 失敗，未見 Thread Performance Checker 警告。Python 30/30，含網站實作交叉測試。兩庫 main 至 HEAD 的 `git diff --check` 通過。|
|公開 CI|新增 [Verify macOS](../.github/workflows/verify.yml)，main push 和目標為 main 的 PR，使用 [Xcode 27 映像](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)與 27.2。checkout 固定提交，contents 唯讀、不保留憑證、不上傳產物、不執行選跑。設定已本機解析，遠端尚未執行。CI 無網站工作區時明示跳過跨庫項目。|
|網站|Bun 1.4.4，5 個檔案共 170/170 測試通過，types:check 和 lint 通過。兩個公開快照相對 main 沒有任何位元組變更。匿名 GitHub 檢查初遇 403 限額，恢復後 3 次唯讀 GET 驗證成功，Stable、Preview 均無更新。不使用私人環境檔，沒有部署。|

網站原兩筆增加 manifest 長度、雜湊與發行事實驗證，以及單批次的 build 衝突檢查。審查時另以測試重現 53 通過、4 失敗的子集，以及 Stable 熱修 build 7 後 getter 仍顯示 build 6 的合成案例。`0ff197b` 修正跨 Stable 升級的中間 Preview 衝突、舊標籤內容可能被改寫、無變更時的驗證失敗回報及過期 Preview 顯示。複驗包含 SemVer 數字與文字先行版排序、缺少或拒絕 manifest、Stable 不降版、同標籤不可換件、分頁及寫入失敗回復。缺席的舊預覽可保留最後已知快照，`--check` 會報未驗證。保護範圍是現有快照與同步可取得的 GitHub 事實，未建立跨所有機器的歷史帳本。

```sh
# App repository with the existing sibling website checkout.
QUOTAMEW_WEBSITE_REPO="$(cd ../quotapulse-docs && pwd)" bash scripts/verify-local.sh
git diff --check main HEAD
# Website repository, using the existing installed dependencies.
cd ../quotapulse-docs
bun --no-env-file test tests
bun --no-env-file run types:check
bun --no-env-file run lint
git diff --check main HEAD
git diff --exit-code main HEAD -- src/data/releases
# Optional public read-only check.
env -u GH_TOKEN -u GITHUB_TOKEN bun --no-env-file scripts/release-sync.ts --check
```

## 8　版本、散布及剩餘關卡

|通道|查核結果|
|---|---|
|[Stable v0.2.0](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.2.0)|build 5，提交 `3a63921fced7ed7fd68b4ddbc9c5b09e8c97be95`，DMG 2,663,814 B，SHA-256 `6e4e11d5fb033943a38ed418415d2886771d9138a38efdddf808c29de8e66230`。|
|[Preview v0.3.0-beta.1](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.3.0-beta.1)|build 6，提交 `87485c2e1ac65c90718a091cb2e521d8443519b3`，DMG 2,874,282 B，SHA-256 `93ed9d7e5bce679eea8930110a49ddbd5d786095ba23c87ee194bdf67fd2b924`。manifest 374 B、SHA-256 `e034a26912a27eb51fe199b27a9f640118a334505734de40d544090716aefd7d`。|
|本機提案|**v0.3.0-beta.2 / 0.3.0 (7)**。專案 `923dd7c` 已為開發指定 7。Debug、Release 的版本一致。未調整任何版本欄位。|

以上雜湊來自發行資產中繼資料與既有紀錄，此次沒有重新下載並執行舊 DMG。`script/release_manifest.py` 的最後公開 build 為 6。既有本機發行 App 僅見 1 至 6，無 dist 保留紀錄或 beta.2 產物，GitHub 也無草稿。因此 7 在可見範圍內僅供開發，這份建議不會保留 7。封裝前需再核對所有發行機與帳本。若 7 已用於另一產物，即停止並重新決定下一個未使用的遞增 build，禁止覆用。

**公開散布仍未放行。** 沿用[發行驗證規則](RELEASE_MANIFEST.md)。ad hoc 僅供內部功能驗收，Apple Development 仍限受控測試。公開版需另有授權與 Developer ID Application，實際驗證主程式、helper 和 DMG 的身分、完整性及適用的公證與 staple，依 [Apple 公證流程](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)驗收。需核對最終 DMG 雜湊、manifest 與網站契約，再以乾淨環境的實際隔離下載驗證 Gatekeeper、首次啟動與升級。本次沒有匯出金鑰、上傳、送公證、繞過保護或變更任何現有資產。

### 一份人工驗收清單

1. 在專用測試環境核對執行檔、bundle、PID、啟動標記與擁有者。以實體滑鼠驗收左鍵 Dashboard、右鍵選單、釘選、Single / Overview、Remaining / Used、更新與離開。缺少 5-hour 或 Reserve 的來源保持不可用，日後僅在自然具備條件的帳號複驗。
2. 英文和繁中交叉淺色與深色、窄窗與高對比，操作 Settings、引導、Activity、Insights 及等待來源、陳舊、不可用狀態。用鍵盤和真人 VoiceOver 核對焦點進出與返回、朗讀順序、名稱、數值、缺值與停用原因、捲動到底、⌘R、Esc。自動化檢查不代替人工聽讀。
3. 自然休眠喚醒、離線再連線，確認刷新合併、過期內容和程序退出。若使用者自行在 Codex 完成自然帳號切換，回到已啟用的 Activity 手動 ⌘R，核對新結果整批取代舊結果、停用後清除。不要為此測試執行登入或登出。實際橫幅僅依第 4 節單次授權程序。
4. 用合格硬體補 Intel、macOS 14 下限、長時間背景與可附加 Allocations 的專用機驗收。另在已授權的散布環境測試由 stable (5)、preview (6) 升級後的偏好、引導、通知去重與相容識別碼。Claude M2B 不在本版承諾內。

## 9　本機交接與授權後的兩個 Draft PR

App 最終分支 `review/beta-2-integration` 比 main 多 41 筆，105 個差異檔。末筆為僅新增本報告的 `docs(acceptance): record beta 2 integration evidence and remaining gates`，父提交為第 7 節完整驗收基準。以 `git rev-parse refs/heads/review/beta-2-integration` 取得包含本文的提交，避免在文件內嵌入自身雜湊。網站最終提交、原分支與兩份保存參照見第 1 節。兩庫交接時工作樹乾淨，無新增 stash、工作樹、遠端分支或 PR。

已檢查 main 至送審分支的檔名、內容與新增提交。App 命中的六處信箱字串均為測試用保留網域。原已在遠端功能分支的 `e8e0152` 內含舊本機路徑，最終差異已移除，未改寫已公開物件。網站無命中。未發現新增私人提供者資料、設定備份、金鑰、真實 payload、測試產物或原始診斷。送出前仍需核對當下的完整差異與 GitHub 目標。

**以下命令沒有執行。** 只有在另獲遠端推送及建立 PR 的明示授權、重新審閱差異且兩端狀態未變時，才在各自儲存庫根目錄執行相應區塊。任一檢查失敗即停止。只建草稿，不合併或部署。

### App · 一條有相依性的審查分支

```sh
(
  set -eu
  branch=review/beta-2-integration
  test "$(git branch --show-current)" = "$branch"
  test -z "$(git status --porcelain)"
  test "$(git rev-parse HEAD^)" = 6f56dc4b6179b6920c9d5fd7795e26b2cd0f2470
  test "$(git diff --name-only HEAD^ HEAD)" = docs/BETA_2_INTEGRATION_REPORT.md
  test "$(git rev-parse main)" = 924df240b0311bb82c261692beae18204d8b94f7
  test "$(git remote get-url origin)" = https://github.com/YinCheng0106/QuotaMew.git
  refs=$(git ls-remote --heads origin refs/heads/main "refs/heads/$branch")
  test "$refs" = "$(printf '%s\trefs/heads/main' "$(git rev-parse main)")"
  git diff --check main HEAD
  git -c push.followTags=false push -u origin "refs/heads/$branch:refs/heads/$branch"
  gh pr create --repo YinCheng0106/QuotaMew --draft --base main --head "$branch" \
    --title 'fix(app): integrate Codex lifecycle and beta 2 validation' \
    --body 'Review shared provider lifecycle, Account Activity, notification fixes, the passive experimental Claude foundation and local release checks. See docs/BETA_2_INTEGRATION_REPORT.md for evidence and remaining gates. No publication.'
)
```

### 網站 · 獨立審查發行快照完整性

```sh
(
  set -eu
  branch=review/release-snapshot-integrity
  test "$(git branch --show-current)" = "$branch"
  test -z "$(git status --porcelain)"
  test "$(git rev-parse HEAD)" = 0ff197bbfd94c187f84990fc6c01068a7eb6313c
  test "$(git rev-parse main)" = 830e8e7a964255da142a1bbc749e002ddb5ddf8e
  test "$(git remote get-url origin)" = https://github.com/YinCheng0106/QuotaMew-docs.git
  refs=$(git ls-remote --heads origin refs/heads/main "refs/heads/$branch")
  test "$refs" = "$(printf '%s\trefs/heads/main' "$(git rev-parse main)")"
  git diff --check main HEAD
  git diff --exit-code main HEAD -- src/data/releases
  git -c push.followTags=false push -u origin "refs/heads/$branch:refs/heads/$branch"
  gh pr create --repo YinCheng0106/QuotaMew-docs --draft --base main --head "$branch" \
    --title 'fix(releases): preserve release snapshot integrity across promotions' \
    --body 'Review manifest integrity, channel and build progression, and sync failure handling. Published snapshots remain unchanged. No production deployment.'
)
```
