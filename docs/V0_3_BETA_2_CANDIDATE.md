# QuotaMew v0.3.0-beta.2 Preview 散布候選紀錄

> Beta.2 已發布，詳見[發布紀錄](RELEASE_MANIFEST.md#beta2-發布紀錄)。以下保留封裝前的決策與證據。

2026-12-13（台灣） · App 0.3.0（7） · arm64 · 候選階段

維護者核准本次[未公證預覽版例外](RELEASE_MANIFEST.md)，無須購買會員資格，不使用 Apple Development 身分公開簽署。預定透過 GitHub Releases 提供 `QuotaMew-v0.3.0-beta.2.dmg`。散布與網站同步仍待另行核准。請使用[雙語發行說明](V0_3_BETA_2_RELEASE_NOTES.md)。

已重新核對 main、CI、九筆 GitHub 發行與 12 個資產，無草稿、Actions 產物或同名 tag。既有發行目錄為 1–6，Xcode 封存為 1、1、2，已安裝版本為 5，執行中為 6。可查範圍內僅下方的內部 ZIP 使用開發編號 7，未曾作散布候選。選用 7，由封裝程序以獨立的 `dist/.quotamew-build-7.sha256` 保留。一旦存在即不得覆用，跨機狀態無法從本機推定。

從本次發行分支的乾淨提交建置，產品程式碼及 Xcode 專案須與合併基準一致。下方 ZIP 含除錯權限與編譯路徑，不得拿來封裝。最終 SHA、DMG 與 manifest 雜湊、校驗檔和驗收結果記在本機 `dist/`，不提交二進位檔或 live manifest。

### 仍需獨立驗收

- 以乾淨、隔離環境下載同一 SHA-256 的檔案，保留隔離屬性，核對 Gatekeeper 提示、使用者逐件核准流程與首次啟動。若出現損壞或惡意軟體警告即停止。不得更動系統保護設定。
- 分別從已安裝的 Stable 5 和 Preview 6 升級至 7。檢查偏好、導覽、活動同意、通知權限與去重、登入項目、選單列顯示、內嵌 helper 完整性與未自動安裝。不得啟用 Claude。簽章改變後不保證原系統授權沿用。
- 保留[合併前人工驗收](BETA_2_INTEGRATION_REPORT.md)及下方合成測試的證據範圍。它們無法取代實際安裝、macOS 14 執行或長時間效能檢查。

---

## 歷史紀錄 · 內部 ZIP

以下記載散布決策變更前的內部驗收，包括當時的政策及草稿。新候選以本文開頭及連結的發行程序為準。

2026-12-13（台灣） · 未發布 · 僅限內部功能驗收

**QUOTAMEW BETA.2 INTERNAL CANDIDATE READY — DISTRIBUTION GATES REMAIN**

## 來源與發行紀錄

- [App PR #2](https://github.com/YinCheng0106/QuotaMew/pull/2) 已合併。建置前後工作樹乾淨，本機 main、origin/main、遠端 main 均為 `287c54ccd1f1a4c5724ebb5fd13b94693c91730f`。最終 PR head `9eebe0a90441361904b3d54a70d3ddfe02dd0e5c` 與合併提交共用 tree `16dd857ecb5f4da6e14242da7d2809c997cc7310`。自人工驗收基準 `5208519` 僅變更整合與交接文件。本文件於建置後新增。
- [main push CI 49072808767](https://github.com/YinCheng0106/QuotaMew/actions/runs/49072808767) 成功。沿用[整合報告第 8 節](BETA_2_INTEGRATION_REPORT.md)的人工驗收及[交接紀錄](PRODUCT_HANDOFF.md)，其中 Draft 狀態為合併前紀錄。
- 網站 main 為 `6ddc9d632f10010dd157a5c700afe6d7c0553428`。兩庫的 `refs/checkpoints/beta-2/pre-integration` 仍分別指向 App `5f6de03fc41b459b830ad5b2c508ab282e5b71e0` 與網站 `307c976728564fb440ade813594d20e797fa1d37`。
- 本機與遠端 9 個 tag 物件和解參照提交一致。GitHub 有 9 筆已發布版本、0 草稿、12 個資產，最後異動於 2026-10-04 UTC。以下三個 digest 與整合紀錄相符。較早資產依 GitHub 中繼資料查核，未重新下載或逐一比對獨立歷史副本。

|版本|Build|GitHub 資產 SHA-256|
|---|---:|---|
|[Stable v0.2.0](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.2.0) 與 RC.2 共用 DMG|5|`6e4e11d5fb033943a38ed418415d2886771d9138a38efdddf808c29de8e66230`|
|[Preview v0.3.0-beta.1](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.3.0-beta.1) DMG|6|`93ed9d7e5bce679eea8930110a49ddbd5d786095ba23c87ee194bdf67fd2b924`|
|同版 manifest|6|`e034a26912a27eb51fe199b27a9f640118a334505734de40d544090716aefd7d`|

網站 stable 與 preview 快照、發行工具基準、本機 release 目錄的 1–6 和可見 Xcode 封存（2）一致。GitHub Actions 無保留產物。本機開發目錄、QA 證據、桌面、下載與 Xcode 封存範圍未見同號散布候選或保留檔。**7 在已查紀錄中可用，未保留或消耗**。無跨機全域保證。若其他發行機已使用或保留 7，停止封裝，改提高於所有已用及保留值的最小可用編號，最高為 7 時才是 8。

## 本機驗收包

在 Apple Silicon、macOS 27.2.1、Xcode 27.2 (27B52) 上，沿用 [verify-local.sh](../scripts/verify-local.sh) 的 Release 步驟，使用全新隔離 DerivedData 與單次手動 ad hoc 設定執行 clean build。未覆寫版本、團隊全域設定或原始碼。以 ditto 保留 App 目錄封存，解壓後逐檔比對，ZIP CRC、兩份產品的 [inspect_bundle](../script/release_manifest.py)、App deep strict 和 helper strict 驗證均通過。

|項目|結果|SHA-256|
|---|---|---|
|私有 ZIP|`QuotaMew-v0.3.0-beta.2-287c54c-arm64-INTERNAL-ADHOC.zip`|`9d762a5dd87cf63f0ca40f2cc90ce6d3e13f21ca06ac20293d1bf6fef4848a31`|
|Contents/MacOS/QuotaMew|`dev.quotapulse.app`，0.3.0 (7)，LSUIElement 開啟|`177214be2b78a937b52e4a98170b8dbb038baca879143e63789e165f29139a86`|
|Contents/Helpers/ClaudeQuotaBridge|`dev.quotapulse.claude-bridge`，內嵌命令列工具|`b985bc3071abfe18a228e28e3a12227f893bc6bad257c4c1fa690f7c68016c8b`|

兩個執行檔均為 arm64 單一架構、權限 0700、Mach-O 最低 macOS 14.0，簽章旗標均含 adhoc 與 runtime。此包未公證，僅供擁有者在隔離環境驗收。**勿在現用帳號直接啟動**。正式 bundle ID 與已安裝 build 5、執行中的 build 6 相同。未安裝、啟動或執行 helper，未變更正式偏好、登入時啟動、通知授權、提供者登入或 Claude 設定。

## 升級證據

兩個歷史 tag 與 main 的共用設定鍵、去重項目編解碼及 UserDefaults 通知儲存實作相符。另以本次 Release 來源清單排除 App 入口，編譯獨立 Swift 探針。使用隨機 UserDefaults suite、合成資料與替身通知中心，結束時移除測試 domain。每組重建設定並執行兩輪啟動時的同步通知狀態清理。

|來源|測試組合|結果|
|---|---|---|
|v0.2.0 (5)|Remaining／Claude pin、Used／Codex pin|2/2 通過。缺少 Account Activity 同意鍵時維持關閉。|
|v0.3.0-beta.1 (6)|同兩組，Activity 分別為關閉與開啟|2/2 通過。保留布林同意值。|

四組均保留提供者開關、顯示模式、固定提供者、完成導覽與版本、通知總開關及五個提醒選項。合成 v1 去重資料使用與舊版相同的儲存實作寫入。Codex 已提醒門檻保留，Claude 舊提醒依能力限制清除。未連接系統通知中心。此結果僅涵蓋資料相容性，無法證明實際覆蓋升級、簽章信任延續、系統權限、登入項目或通知送達。

## 公開散布前

1. 唯讀盤點發現有效 Apple Development 身分符合專案團隊，未實簽測試。未找到有效 Developer ID Application，公開簽署團隊授權與可用公證設定未確認。需另行確認團隊與設定、核准使用簽署身分，並在保留編號前重查跨機帳本。
2. 另獲准建立散布候選後，依[發行規則](RELEASE_MANIFEST.md)重建，先簽 helper 再簽 App，逐架構驗證團隊、Hardened Runtime、可信時間戳及無除錯權限。取得上傳與公證授權後才送驗，確認 Accepted 及 staple。另行核准 DMG 與 manifest，驗證最終位元組、校驗碼與網站契約。不得公開本 ZIP。
3. 在乾淨環境以實際隔離下載驗證 Gatekeeper、首次啟動及兩條安裝升級路徑，包含 helper、偏好、通知與登入項目。Intel 需另備對應架構，macOS 14 執行與長時間 Release 資源用量仍待實測。[既有短測](BETA_2_INTEGRATION_REPORT.md)初始閒置 RSS 超過 50 MB 目標。尚未驗證自然切換帳號或 Claude 訂閱實機。
4. 最終驗收後另取 tag、上傳、發布及網站同步授權。本次未執行上述操作。

## English release notes · Unpublished draft

**QuotaMew v0.3.0-beta.2 · Internal candidate**

- Codex handles interrupted connections and stale quota data more reliably. QuotaMew still recognizes compatible legacy and standalone runtimes. The bundled runtime path may change with ChatGPT updates.
- Opt-in Account Activity now includes Activity Insights. See averages, peak days and comparisons with the previous period when coverage allows. Missing days stay distinct from zero. Insights use the current in-memory snapshot and do not estimate billing.
- QuotaMew cleans up child processes on disconnect and shutdown. Reminders recheck eligibility before delivery, including after provider changes. Time and numeric inputs receive stricter checks, and diagnostics limit sensitive details.
- Provider controls reflect available capabilities. Claude Code remains **Experimental / Unverified**. Its optional helper requires manual setup and limits stored snapshot fields. Live subscription validation is pending and Claude notifications stay disabled.

This internal build is arm64 only, ad hoc signed and unnotarized. It targets macOS 14 or later. Intel hardware, macOS 14 runtime behavior, installed upgrades and extended Release resource use remain unverified. Public distribution is closed.

## 繁體中文發行說明 · 未發布草稿

**QuotaMew v0.3.0-beta.2 · 內部候選版**

- 改善 Codex 連線中斷與配額資料過期時的處理，保留相容的舊版與獨立執行環境支援。ChatGPT 更新仍可能改變內附程式的位置。
- 啟用「帳號活動」後，可在「活動洞察」查看平均值、用量最高的日期，以及資料足夠時的前期比較。缺少回報的日期與零用量分開顯示。洞察只使用記憶體中的當前快照，不推算費用。
- 改善斷線與退出時的子程序回收。發送提醒前會再次檢查提供者狀態與提醒資格。加強時間與數值驗證，並減少診斷資訊中的敏感細節。
- 介面依提供者支援的功能顯示控制項。Claude Code 仍為**實驗性／尚未驗證**，選用的輔助程式需手動設定，快照僅儲存限定欄位。訂閱帳號尚待實測，Claude 通知維持停用。

此內部版本僅含 arm64，採 ad hoc 簽署，未經公證。最低部署目標為 macOS 14。Intel 硬體、macOS 14 實際執行、已安裝版本升級及長時間 Release 資源用量尚待驗證。暫不公開散布。
