# 2026-12-13 來源契約與額度分析決策

官方文件與安裝版 schema 是介面證據。以下未登入、未啟動詢問用的模型工作階段、未讀取認證檔。真實方案、執行中帳號與資料可得性須分開驗收。

## 來源決策

|來源與證據|資料範圍、穩定性、生命週期|認證、資源、隱私與決策|
|---|---|---|
|[Codex 額度](https://learn.chatgpt.com/docs/app-server) `account/rateLimits/read`|文件明列以 `limitId` 為鍵的 `rateLimitsByLimitId` 與舊 `rateLimits`。主要、次要視窗不固定，`usedPercent`、`windowDurationMins` 和 Unix 秒 `resetsAt` 各有不同意義。沒有可獨立驗證的固定起點。|Codex 處理登入。QuotaMew 只透過本機 stdio，限量解析、單一請求管線、可重用健康 subprocess，失敗回收。優先精確 codex bucket，舊模型識別只用於相容性，不從未知名稱推測方案或合併不同額度。|
|[Codex Account Activity](https://learn.chatgpt.com/docs/app-server) `account/usage/read`|帳號來源的每日 token，`dailyUsageBuckets` 可缺，日期依 `startDate`。摘要不代替缺日，來源可改寫。非本機工作階段總計，不能推得費用、生產力或剩餘額度。|另行啟用，只使用既有健康連線。按需讀取，記憶體整份替換，失聯、停用或連線世代改變即失效，不保留回應或日期歷程。相同程序內靜默切換帳號無法證明連續。|
|[Claude status line](https://code.claude.com/docs/en/statusline)、[變更紀錄](https://code.claude.com/docs/en/changelog)|事件的 `rate_limits.five_hour`、`seven_day` 可缺，`used_percentage` 0–100 與 `resets_at` 秒分別處理。事件時間只代表本機收到資料，不保證上游更新。忽略 `spend_limit` 和非額度欄位。|Claude 自管登入，事件觸發一次 helper，使用者明示的既有 renderer 可收到原始 stdin。僅寫入白名單快照，拒絕不安全目錄與無效版本，15 分鐘及 reset 界線。上游內容具私密性，禁止自動設定、錄製、通知。維持 Experimental / Unverified。|
|[Gemini CLI commands](https://geminicli.com/docs/reference/commands/#stats) 與 [headless](https://geminicli.com/docs/cli/headless/)|互動的 /stats 提供方案或模型統計；headless 工作輸出的 token 等統計缺少可依賴的無提示詞訂閱額度契約。依[官方公告](https://docs.cloud.google.com/gemini/docs/release-notes)及[方案異動](https://docs.cloud.google.com/gemini/docs/codeassist/sunset?hl=en)重驗適用產品。|本機 PATH 未見。保留 CLI 認證邊界，避免解析終端機、啟動付費模型工作或讀取設定。未找到能安全低成本查詢的穩定介面，暫不建立 adapter。|
|[OpenCode Go](https://opencode.ai/docs/console/go/#usage)、[CLI](https://opencode.ai/docs/cli/commands/#stats)、[local API](https://opencode.ai/docs/build/api#usage)|Go 的 `/inference/go/v1/usage` 回傳 rolling、weekly、monthly 三表，整數百分比、ISO 重設時間、ok 或 rate-limited。CLI 工作階段統計與本機 experimental limits 的 envelope、毫秒及範圍不同。|Go 需要 Bearer 及網路，401／403 無法表示零。啟動本機伺服器會增加生命週期與工作區資料風險。只在測試 target 建置 16 KiB 離線探針，接受文件範例的 UTC 毫秒格式子集，拒絕缺表、過期或未知狀態。無 ProviderID、無登入、無網路及 App 入口。|

安裝的 Codex 0.177.1 在隔離 HOME 以 `app-server generate-json-schema` 的一般與 experimental 輸出均包含上述兩個方法。一般版 GetAccountRateLimitsResponse 另有選填 accountId、ordinaryUsageAllowed 等資料，GetAccountTokenUsageResponse 未提供可對應的身分。捨棄額外欄位，不採集識別碼。ChatGPT.app 的 codex-cli（layoutVersion 1）包裝程式連至 CodexCLI.app。封裝位置屬觀測，沒有穩定 API 保證。PATH 的 Claude npm 版本資料為 1.0.43，低於專案 2.1.80 門檻，無法據此判斷其他安裝或訂閱。OpenCode 在 PATH 可見，未調用真實來源。

## 觀測、歷史與刪除

- 原始觀測是來源當次回報的比例與重設時間，正規化只保留可辨識視窗、有效數字及本地接收時間。剩餘比例、差值與估計屬衍生量。缺值、離線、睡眠、無資料日一律保留缺口，不補零、不插值。
- 單視窗單週期的記憶體環形緩衝可設每 15 分鐘至多一筆、差至少 1 個百分點、同格取最後一次有效觀測，保留最多 96 筆。沒有變動仍無法區分閒置及來源延遲。遇到 reset、校正、來源或帳號中斷須結束區段。即使同一程序也可能換帳號，無法辨認的混用會使「本次工作階段」趨勢誤導。否決新增環形緩衝。
- 多週期以 32 天為候選保留上限。原子 JSON 需整檔重寫，SQLite 易限制查詢但還有 journal、備份、刪除與 schema 遷移。兩者都欠缺必要的可靠身分隔離，故沒有新增保存、設定或分析事件。未來若契約改變，須預設關閉、明示啟用、可立即清除及停用時取消寫入並刪除舊資料，另驗證換帳號、重置及刪除復原。現有通知去重、重設判定基準及 Claude 最新快照不能充當歷史。
- Activity 已有最近 7／30 個來源日的涵蓋率、僅已回報日平均、最高日及完整前期比較。再加移動平均、分布或趨勢圖會在缺日與來源修訂時擴大不確定性，不增設。

## 節奏與耗用推估

`QuotaPacing` 只接受已建立的半開週期、相符的正秒數長度、該筆觀測時間及有效比例。43% 時間與 68% 已用相差 +25 個百分點，不能推論應線性消耗、固定 token 預算或提前用罄。Codex 與 Claude 都不從 reset 減去名義時長反推起點。Go rolling 首次使用前的 reset 可能是現在加五小時，monthly 依帳務週期，僅 weekly 可在 UTC 週一邊界相符時離線驗證。沒有合格的正式來源，UI 不顯示。

執行 `python3 -B script/simulate_runway.py`。12 組合成反例包含穩定、稀疏、閒置、爆量及延續、其他裝置、百分比修正、手動重設、睡眠、跨週期及未知帳號。留出下一個 15 分鐘的值，預測限於 0–100。誤差單位為百分點。

|模型|涵蓋|平均絕對誤差|最差|
|---|---:|---:|---:|
|末兩筆|12/12|17.30|60|
|近期首尾斜率|12/12|18.40|60|
|所有成對斜率中位數|12/12|18.74|60|
|較新樣本線性加權|12/12|18.37|60|
|末段偏離中位數逾 5 即改用末段|12/12|18.40|60|
|至少四段正斜率、範圍不超過 2 且已知連續|2/12|30.00|60|

最後一列額外知道模擬情境的斷點，實際來源未必能辨識。各列涵蓋率不同，這批反例不代表母體精度排名。相同 10、15、20、25、30 觀測，下一筆可為 35 或 95，短期變化已無法可靠判定，遑論除以接近零的斜率計算耗盡時間。結論為資料不足，不引入預測服務或使用者可見 ETA。
