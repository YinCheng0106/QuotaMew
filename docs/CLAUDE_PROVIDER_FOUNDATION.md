# Claude Provider Foundation

> 本頁前段為 2026-10-05 的歷史研究。M0、M1、M2A、M3、M4 已以合成資料驗證。M2B、實際設定與 Claude 通知仍未開放。現況見[候選整合報告](BETA_2_INTEGRATION_REPORT.md)。

研究日期：2026-10-05（Asia/Taipei）。本文件是截至此日的來源稽核與後續實作決策，不是 live provider 完成證明。

第 1–17 節保留原研究階段證據；同日後續 M0／M1 實作、行為修正與驗證另記於第 18 節。**M0 COMPLETE；M1 COMPLETE；M2 NOT STARTED**。這不提升 Claude 的 Experimental / Unverified 支援狀態。

**實作分類：B — CLAUDE PROVIDER PARTIALLY IMPLEMENTABLE。**

可開始隔離的訂閱 quota 契約、嚴格 parser、能力與失敗狀態設計。官方 status-line 提供條件式額度資料，但本機未登入、bridge 未安裝，尚無真實欄位交付、服務 freshness 或帳號連續性驗證。不得直接啟用 live retrieval 或重設通知。Claude 的個人訂閱 Account Activity／Activity Insights 沒有找到符合本產品邊界的來源。

**最終狀態：CLAUDE PROVIDER FOUNDATION PARTIAL — IMPLEMENT SAFE CAPABILITIES ONLY**

## 1. 起始基準、範圍與證據用語

| 項目 | 本輪確認 |
| --- | --- |
| Repository | `YinCheng0106/QuotaMew` |
| 起始 branch／worktree | `main`；tracked／untracked 工作樹乾淨 |
| 遠端一致性 | `git fetch origin main` 後，local main = origin/main |
| 實際 main SHA | `924df240b0311bb82c261692beae18204d8b94f7` |
| Activity Insights PR #1 | GitHub 回報 MERGED；merge commit 為上述 SHA；2026-10-05 00:20:45 +08:00 合併 |
| 本輪 branch | `feat/claude-provider-foundation` |
| App metadata 基準 | Debug／Release `MARKETING_VERSION = 0.3.0`、`CURRENT_PROJECT_VERSION = 6` |
| Test target metadata 基準 | `MARKETING_VERSION = 0.1.1`、`CURRENT_PROJECT_VERSION = 1` |
| beta 基準 | `v0.3.0-beta.1^{commit}` = `87485c2e1ac65c90718a091cb2e521d8443519b3` |
| 允許交付 | 研究文件、必要架構文件更新、focused local documentation commit |
| 本輪排除 | Swift／live provider、Claude settings mutation、登入／登出／切帳號、人工 prompt、website、push／merge／tag、版本／build、DMG／manifest／release validation |

本文的「未提供／NOT AVAILABLE」限定為所列來源及已查核版本，不代表 Anthropic 的所有私有介面永遠不存在。

- **PROVEN**：本輪原始碼、唯讀 CLI、schema metadata 或官方契約直接支持。
- **PARTIALLY PROVEN**：部分有證據，但資格、版本、freshness 或 live 行為未成立。
- **UNVERIFIED**：缺少直接證據；不能以 fixture 或既有實作替代。
- **STALE**：舊結論已被目前環境／文件取代。
- **UNSAFE**：違反隱私／安全邊界，或會把未知資料轉成可信產品結論。

## 2. 目前本機 Claude Code 環境

### 2.1 同時存在兩套安裝

| 項目 | npm launcher | Native launcher |
| --- | --- | --- |
| 可執行路徑 | `/usr/local/bin/claude` | `~/.local/bin/claude` |
| 解析後位置 | `/usr/local/lib/node_modules/@anthropic-ai/claude-code/cli.js` | `~/.local/share/claude/versions/2.1.246` |
| 精確版本 | package metadata `@anthropic-ai/claude-code` **1.0.43** | `--version` **2.1.246 (Claude Code)** |
| 可執行性 | symlink target 存在且 executable；實際啟動失敗 | symlink target 存在且 executable；version／help 成功 |
| 本輪 PATH | 優先命中此 launcher | 必須使用明確路徑；未變更 PATH 設定檔 |
| 結果 | `--version`／`--help` exit 1，module initialization TypeError | `--version`、`--help`、auth help exit 0 |

npm package 聲明 Node `>=18.0.0`；本輪執行 Node 為 **v26.5.0**。失敗類別是 undefined prototype TypeError；本輪沒有證明根因，也沒有修改／升級任一安裝。單靠檔案存在不能保證 runtime 可用，單靠 PATH 首個失敗候選也不能判斷 Claude 未安裝。

最初直接 shell probe 意外輸出大量套件錯誤內容。後續全部 process probes 改為先擷取、限時／限量，再輸出白名單結果；沒有把錯誤原文、raw auth JSON 或私人 payload 寫進 repository。此失誤沒有觀察到憑證或對話內容，但不能把一般 shell truncation 當成隱私遮罩。

### 2.2 Broad authentication state

在 `/tmp`、既有 process environment 下，以 native launcher 執行 `auth status --json`；僅為該子程序設定 `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`。沒有傳入 prompt、login、logout 或設定修改。

| 結構／行為 | 結果 |
| --- | --- |
| exit code | 1 |
| JSON | 有效；108 bytes；stderr 無內容 |
| root schema | `loggedIn: bool`、`authMethod: string`、`apiProvider: string`、`analyticsDisabled: bool` |
| broad state | `loggedIn = false`、`authMethod = none` |
| subscription metadata | 未回報 |
| opaque account discriminator | 本次 response 沒有此欄位 |
| 一次觀察的 wall time | 約 418 ms；不是穩定 latency／效能承諾 |

shell 未設定 `CLAUDE_CONFIG_DIR`、`ANTHROPIC_API_KEY`、`ANTHROPIC_AUTH_TOKEN`、`CLAUDE_CODE_OAUTH_TOKEN`、Bedrock／Vertex／Foundry selector 或 `ANTHROPIC_BASE_URL`。只檢查存在性，沒有輸出環境值。user settings 未含 `apiKeyHelper` 或 `env` object，repository 的兩個 settings files 不存在。

這只證明**此 native CLI invocation** 回報未登入；不推論瀏覽器、Claude Desktop、其他 profile／config directory 或其他 process 也未登入。不存在 `.credentials.json` 不能證明未登入，macOS 另有 Keychain 等官方儲存方式 [S03]。

## 3. 現有 QuotaMew Claude 稽核

搜尋 repository 的 tracked／一般未追蹤原始檔、文件、tests、localization、project 與 scripts；排除 `.git` 與 binary distribution。沒有掃描 Claude 私人 history。下表涵蓋所有現有 Claude runtime 路徑及主要繼承假設；release notes 保留當時事實，不改寫成目前功能。

| 範圍／假設 | 原始碼或文件 | 分類與判定 |
| --- | --- | --- |
| Provider 定義與排列 | `Domain/ProviderID.swift` | **PROVEN**：`.codex`／`.claude`；displayName／icon；不代表相同能力 |
| Production adapter 已接入 | `App/AppDependencies.swift` | **PROVEN**：runtime 同時建立 CodexProvider 與 ClaudeProvider；previews 使用 mock |
| Claude live source 已完成 | `Providers/Claude/ClaudeProvider.swift` | **UNVERIFIED**：只有讀取 QuotaMew-owned snapshot，沒有 source writer、CLI query 或 HTTP quota retrieval |
| Local reader 邊界 | `ClaudeSnapshotReader.swift` | **PROVEN**：`usage-v1.json`、16 KiB+1 bounded read、regular-file check、O_NOFOLLOW／O_NONBLOCK／O_CLOEXEC、關閉 handle／cancellation |
| 檔案安全已完整 | 同上 | **PARTIALLY PROVEN**：leaf symlink／FIFO 拒絕；沒有祖先目錄 symlink、owner、mode、writer authenticity／atomic replacement 的完整檢查 |
| Snapshot schema 即官方 JSON | `ClaudeSnapshotDTO.swift` | **UNSAFE**：這是自有 camelCase schemaVersion 1；官方 stdin 使用 snake_case，不能直接把原始 payload 落盤當此檔案 |
| Unknown data 不進 domain | DTO／reader tests | **PROVEN**：typed decoding 不模型化未知欄位；但 reader 仍會暫時載入上限內 bytes，不是原始資料從未被接觸的證明 |
| Optional／independently missing windows | DTO／provider | **PROVEN**：不補 0%；兩個視窗都不可用才 noRateLimits |
| 五小時與七天 duration | `ClaudeProvider.swift` | **PROVEN**：官方命名支持 18,000／604,800 秒；不是從 Codex bucket 推論 [S01][S08] |
| 百分比範圍已嚴格驗證 | provider／`UsageWindow.swift` | **UNSAFE**：僅排除非有限值；140 被接受，再截成 100；現有 test 明確要求此行為，與訂閱 0…100 contract 不符 |
| `remaining = 100 - used` | `UsageWindow.remainingPercentage` | **PARTIALLY PROVEN**：只在真實、有限且 0…100 的 subscription used value 上是安全派生；clamp 不能證明有效性 |
| Reset epoch seconds | provider／test | **PROVEN**：`Date(timeIntervalSince1970:)`；nil 不補造。只有 finite、positive gate，沒有合理範圍／已過期 freshness gate |
| `claudeCodeVersion` 強制支援檢查 | DTO／provider | **UNVERIFIED**：目前解碼但不驗證、不拒絕舊版本 |
| capture 保留而不重新 stamp | provider | **PROVEN**：沿用 document.capturedAt；但沒有可信 upstream fetchedAt／account continuity |
| 重設已過即顯示過期 | `ProviderStateView.swift` | **UNVERIFIED**：目前 stale presentation 只看 capture age；fresh capture 配過去 reset 仍可能 Available |
| bridge capture 就等於服務 fresh | 自有 schema／通知 policy | **UNSAFE**：writer invocation／讀檔成功不證明新服務資料；最新文件有 idle expiry 與舊值修正，仍無通用 upstream acquisition timestamp [S01][S04][S08] |
| 所有 reader failures 都能辨識原因 | reader／`ProviderStatus.swift` | **PARTIALLY PROVEN**：typed reader errors 存在，但 unsupported schema、oversize、malformed、unreadable 最終多數收斂成 refreshFailed |
| `notInstalled`／auth tests 證明真偵測 | `ClaudeProviderTests.swift` | **UNVERIFIED**：只是 fake injected error passthrough；production reader 沒有 installation／auth discovery |
| 實驗性狀態 | Settings／Onboarding／ProviderStateView／Diagnostics | **PROVEN**：Settings Experimental, Unverified；Dashboard Experimental；diagnostics 固定 `.unverified`、runtimeDetected nil |
| Provider 開關、pin、status item | SettingsStore／MenuBarPresentation／StatusItemController | **PROVEN**：Claude default enabled，可停用／固定；5H/W 以精確 duration selection，Reserve 僅 Codex IDs |
| Claude 專用 capability flag | source／scripts／project | **UNVERIFIED**：沒有 explicit ProviderCapabilities；只有 enablement、固定 experimental presentation，沒有新 live bridge feature flag |
| 活動功能共用所有 providers | AppDependencies／SettingsStore／ActivityService | **UNSAFE**：runtime 只註冊 CodexTokenActivitySource；consent／ActivityModel 明確 Codex-only；Claude tests 多為 isolation/unsupported 情境 |
| Claude subprocess 已存在 | `Providers/Claude/` | **UNVERIFIED**：adapter 不啟動 process；既有 process runner／app-server 是 Codex 路徑，不應直接複製為 Claude contract |
| notification source 真實性已驗證 | ResetNotificationPolicy／LocalResetDetector | **PARTIALLY PROVEN**：排除 mock、檢查 age／reset、provider identity、enablement；自有檔案存在不等於官方 delivery／same-account 證明 |
| completed reset 可直接共用 | detector／NotificationService | **UNSAFE**：key 是 provider+window；帳號切換、人工 limit reset／更正可能被當成新週期，沒有 Claude-specific continuity gate |
| 失敗後 cached snapshot 可安全續用 | `AppModel.finishRefresh` | **PARTIALLY PROVEN**：`.failed`／`.disabled` 可保留 cache；不是帳號一致性的證明，Claude auth／contract 失效後不能直接沿用 |
| 本機只有 Claude 1.0.43 | 舊 provider doc／ARCHITECTURE | **STALE**：另有可執行 native 2.1.246；npm 舊版仍存在 |
| status line 僅事件、idle 無變化 | 舊 provider doc | **STALE**：目前文件含 optional refreshInterval 與 reset expiry trigger；timer 不等於新 service query [S01] |
| invalid percentage 不產生 window | 舊 provider doc | **STALE**：實際 finite 超範圍值會保留；文件敘述比 code 保證更強 |
| fixtures 等於 subscription live proof | provider docs／tests | **UNSAFE**：11 個 provider tests + 8 個 reader tests 是 synthetic deterministic coverage；本輪只稽核，未重跑，不證明 subscription delivery |

其他搜尋命中包含 `docs/providers/provider-strategy.md`、產品策略／競品／polish／V0_2_PLAN、RUNTIME_TESTING／PERFORMANCE／RELEASE_CHECKLIST、v0.1／v0.2 release notes、v0.3 beta／daily activity 文件、RESET_INTELLIGENCE 文件與其 Claude audience fixtures。它們沒有增加 runtime Claude quota source；歷史預估或 mock event 不能提升契約等級。

**保留原始碼是本輪 research-only edit scope 的結果，不是核准沿用。** 下一輪應先修正 parser validity／lifecycle，再接來源，不以「既有 tests 通過」延續不安全假設。

## 4. 官方能力矩陣與三種資料領域

| 能力 | 官方契約分類 | scope／QuotaMew 判定 |
| --- | --- | --- |
| Subscription consumed quota | **DOCUMENTED STABLE** | Pro/Max status-line `used_percentage`；條件式欄位，不是 token 數 [S01] |
| Subscription remaining quota | **DOCUMENTED BUT AMBIGUOUS** | machine source 未獨立提供 remaining；有效百分比的 100-used 可安全派生，不能反推 message/token allowance |
| Absolute reset timestamp | **DOCUMENTED STABLE** | `resets_at` Unix epoch seconds [S01] |
| Rolling five-hour／weekly seven-day | **DOCUMENTED STABLE** | 官方命名／plan 時間語意，不能由 Codex 推論 [S01][S09][S10][S15] |
| Session limits | **DOCUMENTED STABLE** | 五小時 subscription「session」是 quota period，並非單一對話生命週期 [S09][S10] |
| Model-specific limits | **DOCUMENTED BUT AMBIGUOUS** | SDK type 有 seven_day_opus／seven_day_sonnet，但不是所有帳號當下都啟用；status-line 未提供這些 aggregate 外的欄位 [S07] |
| 額外月度／feature caps | **DOCUMENTED BUT AMBIGUOUS** | plans 保留調整限制；沒有合格的個人 subscription machine schema，UNKNOWN 資格／數值 [S09][S10] |
| 個人 account-level token activity | **UNKNOWN** | 查核的 passive CLI／status-line 沒有此介面；本輪產品能力 unsupported |
| 個人 daily account token history | **NOT AVAILABLE**（所列來源） | 不在 status-line／auth status contract；不能由 local stats 補成 account activity |
| Local activity／daily/model stats | **DOCUMENTED BUT AMBIGUOUS** | 官方 `/usage` 顯示本機資料；internal stats cache persistence schema 無穩定承諾 [S04] |
| Session/context token counts | **DOCUMENTED STABLE** | status-line／SDK 為 SESSION 或 CONVERSATION，不是帳號日累計 [S01][S07][S17] |
| Request counts | **DOCUMENTED STABLE**（特定版本／範圍） | 新版 prompt cache 統計只覆蓋 main conversation；本機 2.1.246 早於 2.1.251，未 live 驗證 [S01][S08] |
| Auth machine status | **DOCUMENTED STABLE**（操作）／**DOCUMENTED BUT AMBIGUOUS**（完整 JSON schema） | `auth status` JSON 與 0/1 退出約定；不可當作遠端每次請求有效性的保證 [S02] |
| Subscription/account metadata | **DOCUMENTED BUT AMBIGUOUS** | SDK AccountInfo 有 optional subscriptionType／organization／email；本機未登入 response 不包含；不保存識別資料 [S17] |
| API token usage／billing | **DOCUMENTED STABLE** | 組織 Admin API；**API BILLING**，不是 consumer subscription quota [S11] |
| Claude Code 組織 daily analytics | **DOCUMENTED STABLE** | Admin API，多使用者、Claude Code 使用範圍；非個人跨 Claude 產品帳號資料 [S12][S13] |
| Enterprise 跨產品 analytics | **DOCUMENTED STABLE** | 組織授權 API；usage-based／seat-based 的數據涵蓋不同；目前排除 [S13] |
| 可供第三方使用的 subscription HTTP quota API | **UNKNOWN** | 未找到公開、可不碰 Claude 憑證的契約；不能宣稱服務不存在，也不能宣稱可直接用 |

三個領域必須維持：

| 領域 | 可表示的意義 | 絕不能換成 |
| --- | --- | --- |
| A. Consumer subscription limits | account 共享方案額度比例與服務回報 reset；Pro/Max 條件式 | API bill、session token totals、固定 token allowance |
| B. Local client/session/conversation activity | 本機觀察到的 tokens、requests、模型與 session 統計 | 跨裝置／跨 Claude 產品的 ACCOUNT LEVEL 活動 |
| C. Anthropic API usage/billing | API 組織消耗與帳務 | Claude subscription 剩餘／已用額度 |

另有 Enterprise organization analytics 與 gateway spend limits。它們是不同授權與資料 scope，不能偷渡為 A 或一般個人 Account Activity。使用額外付費 credits 也不等於 Codex Reserve [S04][S13][S16]。

## 5. CLI／SDK 契約

### 5.1 本機官方 help

Native 2.1.246 help 列出：`agents`、`auth`、`auto-mode`、`doctor`、`gateway`、`import`、`install`、`mcp`、`plugin|plugins`、`project`、`setup-token`、`ultrareview`、`update|upgrade`。這是命令清單，不是執行授權；本輪只執行 version/help 與 auth status。

支援 `-p/--print`、`--output-format text|json|stream-json`、`--input-format text|stream-json`、`--json-schema`、`--no-session-persistence`。這些是 agent 輸出／結構化回應模式，**不是獨立 subscription quota query**。未看到 `claude usage --json`／`limits`／quota server query subcommand；沒有向未知 command 傳值嘗試，避免 fallback 成 prompt。

`auth status --help`確認 JSON 預設、`--json`／`--text`。最新線上 CLI 文件還列出較新命令／`configDirectory`（>=2.1.268）；不能假設 2.1.246 具有所有最新文件功能 [S02][S08]。

### 5.2 人類 UI 與 SDK 分開評級

- `/usage`、`/cost`、`/stats` 是官方互動指令／aliases；`/status`可看登入／帳號狀態，但都是 **D 級 terminal UI**，不是官方 JSON 查詢；不以`-p /usage`代替受支援的 passive query [S04][S05]。
- SDK RateLimitEvent／RateLimitInfo 是 **A 級文件化事件**：`status`、optional `rate_limit_type`／`utilization`／`resets_at`與 overage。事件隨 agent 活動／狀態變更，未提供獨立 read-current-quota operation；不為取得事件而建立推論工作 [S07]。
- SDK `accountInfo()` 是文件化 metadata 操作；AccountInfo 模型只有 optional email、organization、subscriptionType、tokenSource、apiKeySource，沒有文件化穩定個人 opaque ID。SDK query lifecycle 與是否完全無模型 request 本輪未驗證，且不比 one-shot auth status 更適合本產品 [S17]。
- SDK ModelUsage／ResultMessage usage 是 session/model 數據，不是個人 account daily buckets。已文件化也不能提升 scope [S07][S17]。

## 6. Local state：只查必要 schema／metadata

以下`~`是文件化相對 home 位置，不是匯出的私人 home 路徑。

| Surface | 分類 | 本輪觀察／處理 |
| --- | --- | --- |
| `~/.claude/settings.json` | CONFIGURATION | regular、有效 JSON；statusLine object／command 存在，refreshInterval 未設定；沒有輸出 command／其 script，也沒有修改 |
| Repository `.claude/settings.json`／`settings.local.json` | CONFIGURATION | 兩者不存在 |
| `/Library/Application Support/ClaudeCode/managed-settings.json` | CONFIGURATION | 不存在；沒有據此宣稱所有 MDM／server-managed policy 均不存在 |
| `~/.claude/managed-settings.json` | CONFIGURATION | 不存在；不是完整 managed 來源探索 |
| `~/.claude.json` | CONFIGURATION + AUTH METADATA + ACCOUNT METADATA | 存在；僅 stat，不解碼；不適用 quota [S14] |
| `~/.claude/.credentials.json` | AUTH METADATA | 不存在；未讀 Keychain、未搜尋／複製其他 credential locations |
| `~/.claude/stats-cache.json` | USAGE CACHE（LOCAL CLIENT） | regular、0600、有效 JSON；只記 known root names/types，不輸出值；有 dailyActivity、dailyModelTokens、modelUsage 等，沒有 quota/reset 名稱 root |
| `~/.claude/projects` | SESSION DATA／CONVERSATION DATA | directory 存在；沒有列私人 project/session 檔名、沒有開任何 transcript |
| `~/.claude/history.jsonl` | CONVERSATION DATA | 存在；僅 stat，未讀一行 |
| `~/.claude/debug` | OTHER（敏感 logs） | directory 存在；未列檔名、未讀內容 |
| `~/.claude/usage-data` | OTHER（本機衍生 reports） | 不存在；未執行`/insights` |
| `~/Library/Application Support/QuotaPulse/Providers/Claude/usage-v1.json` | OTHER（QuotaMew-owned snapshot） | 不存在；沒有建立 synthetic 檔案冒充 live data |

stats-cache schema 僅見`version`、`dailyActivity`、`dailyModelTokens`、`modelUsage`、`totalSessions`、`totalMessages`、`firstSessionDate`、`lastComputedDate`、`hourCounts`、`longestSession`的既知 key 與型別。型別與 root 名稱不是內容 scope 的正式保證；官方本機 stats 語意加上私密 derived-cache 性質，使它不適合 subscription quota 或 account activity。

讀取不存在的 credentials 檔、或看到 global state file，都不提升 auth 判定。本輪可靠 broad auth evidence 來自 CLI 自身回報 [S03]。

## 7. Network／service sources 與穩定性

官方 `/usage` 文件明確描述 plan-limit service request、rate limiting 與 60 分鐘 last-known bars [S04]，所以**Claude Code 會向服務取得 quota 狀態是 PROVEN**。但第三方直連該服務的公開 contract、URL、完整 response 與 auth scope 本輪未成立。沒有封包攔截、TLS 代理、debug logs、credential extraction 或 undocumented HTTP request。

| Candidate／穩定級 | Auth 類別／request 生命週期 | Schema／scope／reset／error 與決策 |
| --- | --- | --- |
| status-line `rate_limits`：**A** | Claude Code 管理自己的登入／網路；本機 command 透過 stdin 接收事件，不由 QuotaMew 送模型 request | 官方 snake_case quota fields；條件式 subscription ACCOUNT LEVEL limits；epoch reset；missing／expiry 正常；**唯一優先 quota 候選**，需 opt-in bridge 隔離 |
| QuotaMew-owned v1 snapshot：**B**（自有 contract；官方來源鏈 UNVERIFIED） | 本機 file read，沒有 auth；writer 尚未實作 | camelCase、schemaVersion、capturedAt；不能自證來源或服務新鮮度；missing／malformed／future schema 可辨識；不是獨立 Anthropic 資料來源 |
| `auth status --json`：**B** | Claude CLI 擁有 auth；one-shot、on-demand，不由 App 取得 token | JSON／exit code 約定 A 級，完整版本化 schema 與 remote validity 未完整承諾；僅 broad auth；沒有 quota／reset；schema 需 isolation/tests |
| SDK RateLimitEvent：**A** | 既有 agent session 的狀態事件，可能涉及模型 requests 與額度 | consumption fraction0…1、epoch、五小時／七天／model／overage type；不是 passive getter；本產品不建立 agent 工作 |
| SDK AccountInfo：**A**（型別）／**B**（本產品被動生命週期） | SDK session/control operation；CLI own auth；本輪未執行 | optional auth/account metadata，沒有可靠個人 ID；無 quota；不採用為預設來源 |
| subscription service 直接請求：**UNKNOWN**；若僅 implementation detail 則**C**；需讀 OAuth 則**E** | CLI 正常使用自己 auth；第三方支援方法 UNKNOWN | endpoint path／完整 schema／error body／TTL 本輪 UNKNOWN；不 Reverse-engineer 再宣稱 production-safe |
| `/usage`／`/status`／claude.ai Usage UI：**D** | Claude 終端／網頁自身登入；人類操作 | 人類 bars／時間／可能 cached；不 scrape，僅未來人類比對 |
| stats-cache：**C**；拿來 quota 則**E** | 本機衍生 cache | 無 account completeness；無 subscription reset contract；拒絕 |
| transcripts／history／insights reports／credentials：**E** | 私人內容、憑證或私有 derived state | 不讀、不 copy、不用作 fallback |
| API Usage & Cost：**A**，但本產品排除 | 組織 Admin credential 類別；日期區間／bucket／pagination request | `/v1/organizations/usage_report/messages`與 cost report；API BILLING；不等於 subscription allowance [S11] |
| Claude Code Analytics Admin API：**A**，但本產品排除 | 組織 Admin credentials；按日／cursor | `/v1/organizations/usage_report/claude_code`；date、actor、organization、model tokens／estimated cost；組織 Claude Code 子範圍，不是個人跨 Claude 活動 [S12] |
| Enterprise Analytics API：**A**，但本產品排除 | primary owner 建立 Analytics API key；`read:analytics`；日期 request | `/v1/organizations/analytics/`；跨產品組織 activity；usage-based token/cost，seat-based 只反映 usage credits；日期延遲／400 等另有 contract [S13] |
| Gateway spend_limit：**A**，但本產品排除 | Claude gateway 自身 credential 與 policy；事件／部分附加請求 | used_percentage 可能>100、estimated USD／period optional；不是 subscription quota 或 Reserve [S01][S08] |

政策：A 可作契約基礎；B 需隔離／tests／對來源鏈另外驗證；C 只可明確 Experimental 且需重新批准理由；D 不作核心 monitor；E 拒絕。**文件穩定級不等於 live 驗證，也不等於本產品 scope 合適。**

沒有發現必須採用的「SUPPORTED BUT UNDOCUMENTED」production source。internal endpoint 的存在與欄位不能由第三方工具或網路傳聞補為 PROVEN。

## 8. Quota 與 reset 語意

| Provider-facing limit | 視窗／duration | consumed／remaining | Reset 語意 | 資格／account／model scope | 信心 |
| --- | --- | --- | --- | --- | --- |
| `five_hour` | rolling five-hour；18,000 秒 | used_percentage 為消耗 0…100；remaining 可派生，沒有固定 token denominator | 服務經 CLI 回報 absolute epoch；不能在 client 以首次啟動+5h 重建；精確 rolling 演算法 UNKNOWN | status-line 文件限定 claude.ai Pro/Max；shared subscription pool；非單一 CLI session／非限定目前模型 | 文件 HIGH；本機 live UNKNOWN [S01][S09][S15] |
| `seven_day` | weekly；604,800 秒 | aggregate used percentage；remaining 同上 | plan 文件為 assigned fixed weekly day/time；absolute epoch 優先，不以 local 週一／subscription start 計算 | Pro/Max；跨 models general allowance；不要猜 model 別 sub-bucket | 文件 HIGH；本機 live UNKNOWN [S01][S09][S10] |
| SDK `seven_day_opus`／`seven_day_sonnet` | SDK 命名 weekly；實際資格／細節 UNKNOWN | optional utilization0…1；不可取代 aggregate 或推斷當下可用 | optional resets_at Unix timestamp；無 timestamp 即 UNKNOWN | model-specific 事件；不是每帳號都承諾存在，也不在所選 status-line schema | type HIGH；產品 eligibility UNKNOWN [S07] |
| SDK `overage` | 不屬 included quota；period 細節 UNKNOWN | overage status 等；不作 100-used subscription 值 | optional overage reset；不能沿用 regular notifications | 額外付費 usage，與 included allowance 分開 | 不納入 [S07][S16] |
| Gateway `spend_limit` | period 可為 daily／weekly／monthly；非本產品 subscription bucket | spend 用量可能超過 100%；USD estimate 非 invoice | 文件化 epoch；百分比與 optional 美元額可不同步 | gateway policy 適用對象，不是 consumer shared quota | 文件 HIGH，scope 排除 [S01] |

`five_hour`是官方 Claude 名詞，非 Codex terminology；「rolling」不等於每個 token 逐筆滑出桶的演算法承諾。`seven_day`不假設同樣 rolling；目前 Pro/Max 文件支持固定每週時間。

Epoch 表示 absolute instant；儲存／比較不套用 local timezone，UI 才轉為使用者時區。官方 plan day/time 的 assignment timezone、DST 計算與所有 server weighting 未建立，應 UNKNOWN；不能以 Asia/Taipei 重建 server reset。

Reset countdown 只是回報 timestamp 的顯示派生。**過了 resetAt、視窗消失、百分比下降，都不是 QuotaMew 已觀察到新額度週期的充分證明。** 官方亦有人工 limit reset，不能由新時間／低百分比聲稱預定週期正常結束 [S18]。

官方 changelog 在 2.1.243 修正 idle 過 reset 仍顯示舊百分比，2.1.80 則加入基本欄位 [S08]。Native 2.1.246 高於此修正版，但仍未經 live 驗證；未來首個支援版本應至少滿足已知 idle 修正，再以能力 probe／fixtures 決定，不把版本數字當成功保證。

**通知目前 blocked。** Reset 時間有契約，但缺少可驗證 source freshness／account continuity，且沒有 bridge。先支援「回報的重設時間／樣本倒數」；approaching reminders 需獨立 M5 gate，completed reset detection 更不能先承諾。

## 9. Activity／usage scope

| Source | 明確 scope | 可讀意義 | 是否是 Codex Account Activity analogue |
| --- | --- | --- | --- |
| status-line subscription `rate_limits` | **ACCOUNT LEVEL**（limits） | 共享方案百分比；不是 token 活動 | 否，缺 daily buckets 與 token 契約 |
| context_window／current_usage | **CONVERSATION／SESSION** | 最近 API response／目前 context tokens | 否；非帳號日總量 [S01] |
| SDK usage／ModelUsage | **SESSION** | session/model token components 與 estimate | 否 [S07][S17] |
| `/usage` activity breakdown／stats cache | **LOCAL CLIENT** | 本機歷史 approximate stats；其他裝置與 claude.ai 不含 | 否 [S04] |
| `/insights` | **LOCAL CLIENT／CONVERSATION** | 分析 recent sessions，會用模型 tokens 並產生 report | 否；本輪未執行 [S04] |
| OpenTelemetry tokens／requests | **LOCAL CLIENT／SESSION** | opt-in telemetry，自配置 collector；可能帶 email／prompt 相關 attributes | 否；不新增 telemetry／upload [S19] |
| Usage & Cost Admin API | **API BILLING** | 組織 API token／cost 時間桶 | 否 [S11] |
| Code Analytics Admin API | **ACCOUNT LEVEL（organization/user；僅 Claude Code 產品範圍）** | per-user 日 tokens／metrics；需組織 admin 授權 | 目前否，scope 與 permission 不同 [S12] |
| Enterprise Analytics | **ACCOUNT LEVEL（organization/user；plan-dependent）** | 跨產品組織 activity；token usage 有方案涵蓋限制 | 目前否，另立產品／隱私／credential 決策 [S13] |

只有 ACCOUNT LEVEL 且 scope／授權符合的來源才可進一步評估 analog。組織 admin analytics 不是缺失的個人 consumer getter；不可要求使用者交出 admin key 以讓 Claude「補齊 Codex 功能」。

## 10. Authentication 與帳號生命週期

1. **Installed**：bounded locator 需檢查 native 常見位置、限定 PATH 等候選的 regular/executable/受信任祖先，然後限時`--version`。不啟動 login shell；安全解析 native 版本與 npm metadata 須區分「已安裝但無法啟動」。本輪只有研究 probe，App 未新增 locator。
2. **Auth available**：CLI `auth status`提供 broad 狀態；latest 文件定義 authMethod enum，但版本更新有歷史誤分類修正 [S02][S08]。只有 positive broad state 仍不能證明 subscription eligibility／服務 token 未過期／rate_limits 必出現。
3. **Expiry**：Claude 自身 refresh auth；失敗時模型 request 可能要求登入 [S03]。QuotaMew 不 refresh／copy token，不以過期 snapshot 假裝仍 authenticated；CLI 失敗若無穩定 typed 證據不能硬稱 auth expired。
4. **Account switch**：沒找到此 passive quota 來源提供受支援的 account-change event 或 stable 個人 opaque ID。authMethod／subscriptionType 不變的切換無法可靠偵測，CLI 重新啟動也不證明帳號相同。
5. **Privacy-safe identity**：status-line 沒有 account discriminator，auth probe 未回報，SDK AccountInfo 沒有文件化個人 opaque ID [S17]。organization 不是個人 account ID；email hash／token hash／credential file mtime 不作替代，也不持久化 email、raw response 或任何 auth secret。
6. **Stale implications**：reset／auth／contract 不明時，不保留為「目前帳號」數值或通知 baseline。明確 disable／reconfigure／runtime replacement／negative auth／source unavailable 應清 cache、取消 pending Claude notifications 並 re-baseline；這只處理已知失效，不能宣稱能偵測所有靜默 switch。

若 future 來源仍沒有可信帳號 binding，quota UI 必須明確是「所設定 Claude source 最後回報的樣本」。TTL 只能限制資料年齡，不能解決跨帳號錯置。**不得以 unknown continuity 啟用 completed-reset 通知**；只有新的受支援 continuity contract 或產品接受且驗證的更保守通知政策才能解除此 gate。

## 11. 與現有 abstractions 的 fit／capabilities／failure model

### 11.1 Normalization map

| 概念 | 分類 | Fit 與必要限制 |
| --- | --- | --- |
| UsageProvider | **DIRECT MATCH**（讀已投影 snapshot）／**PROVIDER SPECIFIC**（刷新語意） | `fetchUsage`可讀 file；Refresh 不代表向 Claude 服務 pull 新資料 |
| UsageSnapshot | **DIRECT MATCH** | 實際型別叫`ProviderUsageSnapshot`；只收可證明的 subscription windows |
| usedPercentage | **DIRECT MATCH** | 嚴格 finite 0…100；不沿用 clamp 掩蓋 contract error |
| remainingPercentage／progress | **SAFE DERIVATION** | 合格 used 的補數／比例；不是 token capacity |
| duration／5H／W label | **SAFE DERIVATION** | 只從官方 window ID／語意，非 array order／Codex primary secondary |
| resetAt／countdown | **DIRECT MATCH／SAFE DERIVATION** | epoch 轉 Date／顯示差值；不推論 reset 已發生 |
| capturedAt／freshness | **PROVIDER SPECIFIC** | local observedAt 與 upstream freshness 需不同概念；現有 single timestamp 不足 |
| RefreshCoordinator | **DIRECT MATCH** | coalescing／sequential provider I/O 可重用；不加 Claude poll loop |
| cached failure／notification lifecycle | **PROVIDER SPECIFIC** | account/source ambiguity 需 clear／re-baseline；目前通用 fail 保留 policy 不夠 |
| provider enablement／pin／status item／Settings | **DIRECT MATCH** | consent、support、availability 分開；R／activity 選項不能假裝 Claude 支持 |
| resetCycleIdentifier／stable account identity | **UNAVAILABLE**（選定來源） | 不生造 provider-cycle／account ID |
| Account Activity／Activity Insights | **UNAVAILABLE**（目前個人 subscription 來源） | 不註冊 Claude TokenActivitySource，不用 local session 補資料 |
| reserveBucket | **UNAVAILABLE** | usage credits／gateway spend 不是 Reserve |

### 11.2 Capability 建議：先設計，未實作

需要顯式能力模型，因 quota、活動與通知的證據不同。單純 Bool 無法同時表示「有條件文件化」「未完成 setup」「暫時無資料」。建議拆開：

- `ProviderCapabilities`：support 宣告與來源 scope，例如 supported／conditional／unsupported／unverified。
- runtime availability：installed/auth/source/version/window presence/freshness 的 typed 狀態。
- user consent 與 provider enablement：既有 preferences，不把它們當能力證明。

| Capability | Codex 目前 source wiring | Claude 契約能力 | Claude 本輪 runtime entitlement |
| --- | --- | --- | --- |
| quota | 已有 quota adapter | conditional：Pro/Max status-line | 未就緒（未登入／bridge missing） |
| reset time display | 已有 epoch／countdown | conditional | 未就緒 |
| resetNotifications | 已有本機 policy | conditional；M5 freshness/lifecycle gate 未滿足 | **false** |
| accountActivity | 已有獨立 CodexTokenActivitySource | unsupported：無合格個人 daily source | **false** |
| activityInsights | 已有 pure Insights + UI | unsupported，依賴 accountActivity | **false** |
| reserveBucket | Codex 限定 metadata presentation | unsupported | **false** |
| broad auth diagnostic | 不在本輪重設 Codex contract | conditional one-shot CLI | 可設計、未整合 App |

M0 應只引入必要的 support/availability 表達，不建立空 source/service。先在非即時測試裡固化 shape，再決定 UI。以既有 code 確認 Codex wiring，不以本輪 Claude 研究重宣稱 Codex 所有 live 語意。

### 11.3 可區別的 failure states

| 候選 state | 可可靠區分的證據 | 缺少證據時 |
| --- | --- | --- |
| notInstalled | 受限且完整的候選探索皆 missing | 候選 unreadable 不能當未安裝 |
| notAuthenticated | 所選支援 CLI 有效 JSON loggedIn=false + 合理 exit 1 | arbitrary nonzero 不是未登入；本輪此 state 已觀察 |
| unsupportedVersion | 可解析版本早於所選 feature minimum | parse/startup failure 列 runtimeFailure；未提供版本不猜 |
| unsupportedContract | 已識別 auth/source 模式沒有 subscription 契約，或已知不支援自有 schema | missing rate_limits 可能 first-response／資格／正常 expiry，不足以判斷 |
| temporarilyUnavailable | 已知 source 缺失／過期或 typed transient request/timeout | 無 bridge 需**notConfigured／awaitingSource**，不是暫時網路故障 |
| providerError | 執行失敗／bounded runner 錯誤等已分型 | 固定 safe code，不傳 stderr／provider body |
| contractChanged | 已知曾有效 contract 出現 incompatible schema／core-type 變化 | 不能僅 missing field 就稱 contract changed；分 invalidSnapshot／unsupportedSchema |
| permissionDenied | app-owned file 或 executable 操作明確 EACCES／EPERM | ELOOP／invalid file type／所有 unreadable 不應一概叫 permissionDenied |
| stale／continuityUnknown | 年齡／expiry／來源 generation 無法成立 | 不包裝成 no data／available，且不保留 notification entitlement |

目前 production reader 只精確辨識部分 file errors，尚無完整 runtime／auth states。Broad CLI probe 與 future failure model 的可行性不能寫成 App 已支持。

## 12. Process／resource 與 privacy 決策

| 模型 | CPU／memory／startup／latency | timeout／cancellation／cleanup／concurrency | 建議 |
| --- | --- | --- | --- |
| one-shot CLI | 有 startup 成本；auth status 一次 418ms；未 profile memory/CPU | 固定 argv、stdin closed、bounded stdout/stderr、10s 研究 timeout、kill/reap／close handles；合併同一次 diagnostic | 只適合按需安裝／broad auth 檢查；不增加每輪 quota subprocess |
| persistent Claude process／SDK | 持續 memory／背景工作成本未量測；沒有必要 passive quota getter | task ownership／pipes／cancel／child cleanup 複雜，可能 initialize hooks/MCP | **拒絕本輪方案**；不能照搬 Codex app-server |
| opt-in event bridge + local read | bridge 僅既有 Claude event 啟動；QuotaMew bounded 小檔；idle 無需另一個 Claude process | 原子 replace、permissions、generation fencing；讀取沿用單一 coalesced refresh；不加 global 秒 timer | **優先 future 候選**；手動 composition 優先於 installer |
| direct supported service | 訂閱第三方 supported service 未建立；API admin 涉及額外 credentials | 若未來真有 supported contract 才評估 transport／bounded response／typed errors | 現在拒絕 subscription 直連；不查 OAuth secret |

優先 Reliability > 低資源 > privacy > UX > extensibility；credentials/transcripts 禁區仍是硬限制，不因優先序允許突破。沒有 Release profile，因此不聲稱 idle CPU、RSS、持續 latency 或通知效率達標。

未來 bridge 必須先受限 stdin 大小再 decode；只投影兩個 subscription window 的數值、bridge schema、bounded Claude version、capture time。禁止 raw stdin 落盤，禁止先 dump 再 redact。API/gateway/未知欄位一律不進此 snapshot。

| Threat | 必要防線 |
| --- | --- |
| OAuth/API keys/session cookies | 不讀 Keychain／credential file、不 copy／hash／persist；CLI 自己管理 auth [S06] |
| Session／prompt／repo 洩漏 | 不 scan transcripts／history／debug／insights；bridge 立即 discard cwd、workspace、transcript_path、session/prompt IDs、model/cost/tokens/git/PR 及 unknown fields |
| Raw response／stderr | 在輸出邊界 typed allowlist；不保留 NSError.localizedDescription／stdout/stderr/raw payload；paths 僅安全 source category |
| Snapshot 替換／permissions | 同 UID owner-only 目錄 0700／file 0600，拒絕不可信祖先／leaf symlink／FIFO，atomic temp+rename、bounded regular file；race／concurrent writers 做 deterministic tests |
| 舊資料重播／捕捉時間偽 fresh | 原樣保留 observedAt；不以 mtime／讀取時間更新；future/upstream freshness 未知需明說，expired reset 拒絕 current 資格 |
| 帳號切換 | 不保存 account ID/email；已知 invalidations 清值／notification baseline，未知 continuity 不啟用 completed reset |
| Existing command | 不讀取／執行既有 script 做探測；不自動 wrapper installation；future composition 需 preview／可復原且不能打破原有 stdout |
| Remote upload | 不送 Claude state、usage、paths、workspace／session 資訊到外部；未啟用 OpenTelemetry；官方文件查詢只用公開 generic terms |

存在 statusLine.command 不代表同意讓 QuotaMew 覆寫它。Managed settings／trust／設定優先序要另外確認 [S14]。本輪未安裝 bridge、不讀現有 command 值，不新增 runtime dependency。

## 13. Bounded live 唯讀驗證與未驗證項目

已完成：native version／help／auth help，舊 npm metadata 與啟動錯誤類別，native auth status schema／negative 登入狀態，settings 結構、stats-cache known schema、private 目錄 stat、QuotaMew snapshot 缺失。後續 probes 限 8–12 秒、64–128KiB 輸出，stderr 先遮罩；沒有殘留 research subprocess。

未完成且未冒充：真實 Pro/Max rate_limits／window presence／reset value／account switch／auth expiry／permission failure／quota service 網路行為、bridge composition／atomic writer、UI 比對、notification delivery、Release profile。原因：本機 native CLI 未登入、snapshot 不存在，本輪禁止變更登入／設定／傳 prompt。沒有任何個人 usage percentage/reset timestamp／email／token 寫入文件或 fixture。

解除 live blocker 的具體證據：使用者日後自行正常使用已登入且符合資格的 Claude Code，於明確同意的最小 bridge 產生**只含允許 schema**的樣本；以結構化遮罩驗證 window presence／first-response／expiry／idle 行為。本輪不自動登入、不設排程等待，也不索取私密 payload。

## 14. 未來 deterministic test strategy

目前只有文件改動；下列是推薦新增的測試，不是本輪執行結果。

| Boundary | Synthetic／fake coverage |
| --- | --- |
| 官方 DTO→自有 projection | snake_case→typed fields；no/full/one window；missing/null 獨立；unknowns（內含假的 secret/prompt）不進入輸出；gateway/model/overage 不可混入 |
| Numeric contract | finite 0／fraction／100；negative／>100／NaN／Inf／string／bool／wrong type 拒絕；不能 clamp 後 available |
| Reset／freshness | epoch seconds 而非 milliseconds；nil／invalid／range overflow；past reset、future capture／clock skew；讀同檔不 renew；expiry 不能自動產生 0%或 completed reset |
| Version／schema | below 2.1.80、known idle-fix minimum、unknown future version、missing version；unsupported own schema 先 decode envelope，拒絕 changed payload |
| Filesystem | fake I/O；missing／EACCES／EPERM／symlink leaf/ancestor／FIFO／oversize／partial atomic write／owner/mode／concurrent writers；bounded read／handle close／cancellation |
| Command runner | fake version/help/auth JSON；exit 0/1/mismatch；malformed/oversize/timeout/stderr；no private output；native 與 npm 候選衝突；argv 不經 shell |
| Lifecycle／cache | disable/re-enable／source replacement／negative auth／failure clear／late completion publication fence；未知 same-account 不 eligible；不誤判修正／人工 reset |
| Capabilities／UI | Claude 無 Activity／Insights／Reserve；enablement≠support；窄版、英繁中、VoiceOver 與 keyboard 留獨立 manual acceptance |
| Notification | fake center/store／epoch 有而 freshness 不足也不得送；auth/source 失效清 pending；same window, different source 不能跨 baseline |

Fixtures 全部手寫 synthetic，有清楚 scope/provenance 標註；不從真實 account response「刪幾欄」後 commit。測試不需 real account、network、Keychain、私密 local state 或現有 Claude 設定。

## 15. 實作分類與 staged milestones

選擇且只選擇 **B — CLAUDE PROVIDER PARTIALLY IMPLEMENTABLE**。

| Capability | 可以開始的安全工作 | 不能現在宣稱 |
| --- | --- | --- |
| quota | 官方兩視窗 typed contract、嚴格 projection／parser 測試、availability scope | live 當前帳號 quota 可任意刷新 |
| reset time display | epoch/樣本 expiry 契約與純顯示 | reset 已完成、fixed local clock 推算 |
| reset notifications | 只設計 gates 與 failure tests | production reminders／completed reset 安全 |
| install/auth | isolated locator／fake command runner／safe 診斷設計 | App 已支援 auth 偵測／remote credential validity |
| account activity／daily history | 保持 unsupported／不註冊 source | 由 local stats 取得帳號活動 |
| activity insights／reserve | capability 禁用與隔離測試 | Claude 具備 Codex 對等功能 |

| Milestone | 有界交付與進入條件 | 完成證據 |
| --- | --- | --- |
| **M0 — contracts/capabilities** | 訂閱額度、本機活動與 API billing 分型；support 與 runtime availability 分開；來源 freshness／account unknown 明確表達 | **COMPLETE**：第 18 節；synthetic capability/failure/privacy tests，無 live I/O |
| **M1 — projection/parser hardening** | 官方 snake_case allowlist 投影、嚴格 0…100／reset／version／expired window；糾正現有 clamp 測試及 v1 schema 假設 | **COMPLETE**：第 18 節；deterministic parser/filesystem tests，只有 non-live foundation |
| **M2A — passive bridge core** | M0/M1 完成；只用 synthetic event 驗證 bounded stdin、minimal delivery、composition 與 rollback | **COMPLETE**：第 19 節；不修改 Claude 設定、不安裝或 live activation |
| **M2B — opt-in live acceptance** | 明確 user authorization、有效 settings source／policy、正常 eligible subscription session | **NOT STARTED**：實際 renderer 保留／復原、被動 delivery、idle expiry 與帳號環境證據；仍 Experimental |
| **M3 — provider/lifecycle** | 對 source age／failed/expired/unknown continuity 有明確產品 policy | 源失效 clear、coalescing／cancel／late completion、re-baseline；無 persistent Claude process |
| **M4 — capability UI** | M3 允許顯示的 snapshot 及局限已成立 | setup/version/auth/source/expired 區別；pin 與 5H/W 正確；activity/reserve 不開；獨立 manual UI 驗收 |
| **M5 — notifications** | **blocked**，須可信 source freshness 與足夠 continuity／安全 policy 實證；只有 epoch 不夠 | fake center 測試 + 正常使用中的有界 live acceptance；completed reset 另設更高 gate |
| **M6 — acceptance** | 該能力所有前置 gates 通過 | 支援版本／Pro 與 Max／nil/expiry/idle／settings/trust/composition、resource profile 與 privacy；成功後才修改 Supported status |

本輪未實作 optional foundation code：timestamp provenance、未知 account continuity 與 capability shape 需要先固化產品政策。沒有為了「有程式碼交付」建立空 abstraction 或整套架構。

## 16. 官方來源索引

各來源於 2026-10-05 查核。Docs/help center 是浮動文件，並不保證本機 2.1.246 具有所有較新欄位。S08 固定 changelog commit，其餘記錄訪問日與 section；不把非官方 mirror／社群說法當穩定 contract。

| ID | 直接來源與使用 section |
| --- | --- |
| S01 | [Customize your status line](https://code.claude.com/docs/en/statusline)：Available data、How status lines work、Rate limit usage、Spend limit fields |
| S02 | [CLI reference](https://code.claude.com/docs/en/cli-reference)：CLI commands、auth status、print/input/output flags |
| S03 | [Authentication](https://code.claude.com/docs/en/authentication)：credential management、precedence、expiry、Console/subscription 差異 |
| S04 | [Manage costs effectively](https://code.claude.com/docs/en/costs)：/usage、local plan breakdown、request failure／last-known bars、/insights |
| S05 | [Commands](https://code.claude.com/docs/en/commands)：/usage、/cost、/stats、/status |
| S06 | [Legal and compliance](https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use)：不得蒐集／儲存／轉介 Claude.ai 憑證、第三方不提供自己的 Claude.ai 登入 |
| S07 | [Agent SDK Python reference](https://code.claude.com/docs/en/agent-sdk/python#ratelimitinfo)：RateLimitEvent／RateLimitInfo、ResultMessage |
| S08 | [Official changelog at 2bfb629](https://github.com/anthropics/claude-code/blob/2bfb629dfaff0c8318047a4beb93cf1dc5b58b18/CHANGELOG.md)：2.1.41 auth commands、2.1.80 quota、2.1.243 idle fix、2.1.251 gateway、2.1.268 configDirectory、2.1.284 USD、2.1.286 auth classification fix |
| S09 | [What is the Pro plan?](https://support.claude.com/en/articles/8325606-what-is-the-pro-plan)：session／fixed weekly／額外限制 |
| S10 | [What is the Max plan?](https://support.claude.com/en/articles/11049741-what-is-the-max-plan)：session／fixed assigned weekly |
| S11 | [Usage and Cost API](https://platform.claude.com/docs/en/manage-claude/usage-cost-api)：組織 API usage、credential category、product separation |
| S12 | [Claude Code Analytics API](https://platform.claude.com/docs/en/manage-claude/claude-code-analytics-api)：daily aggregation／actors／組織 admin scope |
| S13 | [Analytics APIs](https://platform.claude.com/docs/en/manage-claude/analytics-api)：Admin vs Enterprise Analytics、primary owner key、plan/data freshness 限制 |
| S14 | [Settings files and precedence](https://code.claude.com/docs/en/settings)：settings locations、CLAUDE_CONFIG_DIR、.claude.json、managed/trust |
| S15 | [Claude pricing](https://claude.com/pricing)：rolling five-hour session、跨 web/desktop/mobile/Code 共享 pool |
| S16 | [Manage usage credits for paid Claude plans](https://support.claude.com/en/articles/12429409-manage-usage-credits-for-paid-claude-plans)：included allowance 與 paid credits 分開 |
| S17 | [Agent SDK TypeScript reference — AccountInfo](https://code.claude.com/docs/en/agent-sdk/typescript#accountinfo)：accountInfo／optional metadata／ModelUsage；web reader 失敗後從官方 HTML 直接唯讀查核，未執行 SDK |
| S18 | [What is a limit reset?](https://support.claude.com/en/articles/17007452-what-is-a-limit-reset)：人工 limit reset 與 regular weekly schedule 分開 |
| S19 | [Monitoring](https://code.claude.com/docs/en/monitoring-usage#security-and-privacy)：opt-in OTel／email／prompt attributes 風險 |

## 17. 本輪交付與 validation

- 新增本文件；更新 `ARCHITECTURE.md` 的 Claude 研究結論；舊 `docs/providers/claude-code.md` 加 historical／superseded note。
- Swift、tests、project metadata、README status、ROADMAP milestone、website、beta／release files 均不改。
- 文件檢查：`git diff --check`；另外確認變更檔案清單、App/test version 欄位與 beta ref 維持 baseline。沒有 source/test code，因此不跑 XCTest／Debug build／release validation。
- 建立單一 focused local documentation commit，不 push。實際 commit SHA 與最後 git state 由本輪最終報告回填到聊天；不把文件內自我引用當 commit 證據。
- 下一步：只執行 M0／M1 non-live contract 與 parser 工作；真實 source 需 M2 被動 delivery gate，通知需 M5 額外 gate。個人 Account Activity／Insights／Reserve 維持 unsupported。

## 18. M0／M1 實作紀錄（2026-10-05）

### 18.1 Preflight 與窄幅修正

- Branch：`feat/claude-provider-foundation`；起始 `e8e01526551a8e58d9c8c88039dd62cb57066ae1`，工作樹乾淨，包含 `docs(claude): establish provider foundation contract`。
- `git fetch origin` 後 `origin/main`／merge-base 都是 `924df240b0311bb82c261692beae18204d8b94f7`（Activity Insights merge）；沒有意外前進、不 rebase、不 push。
- 編輯前重新稽核 ClaudeProvider、reader、自有 DTO、ProviderID／UsageWindow／ProviderStatus、AppDependencies、SettingsStore、UsageService／AppModel 與三個通知層。確認有限但越界百分比會經 shared display clamp；reset 只有 finite/positive gate；未驗證版本；capture-age stale 不涵蓋 fresh capture + expired reset；reader 未拒絕祖先 symlink／file owner/mode；notification lifecycle 未阻擋 manual Claude samples。
- 窄幅修改限純契約／projection、reader、Claude provider normalization、shared snapshot 的預設不改 Codex 的 validity metadata、必要的 cache／notification gates，以及 synthetic tests。沒有 Settings／Dashboard redesign。

### 18.2 能力與 runtime／consent

`ProviderCapabilities` 為純 domain API，集中 provider policy。支援、runtime evidence 與 consent 不是同一個 Bool：

| 型別 | 含義 |
| --- | --- |
| ProviderCapabilitySupport | supported／conditional／unsupported／unverified；產品契約能否支持 |
| ProviderRuntimeAvailability | available／unknown／unavailable(reason)；當前證據，不能由支援或開關推導 |
| ProviderCapabilityEnablement | providerEnabled 與 featureEnabled；沿用現有 settings consent，不加新持久化 |
| ProviderCapabilityAssessment | 只有 supported/conditional + runtime available + 兩個 enablement 全成立才 isUsable |

| Dimension | Codex | Claude |
| --- | --- | --- |
| quota | supported，保留既有行為 | conditional |
| resetTimeDisplay | supported | conditional |
| resetNotifications | supported | unsupported；M5 hard gate |
| accountActivity | supported | unsupported |
| activityInsights | supported | unsupported |
| reserveBucket | supported；既有 informational policy 不變 | unsupported |
| broadAuthDiagnostic | unverified；不新增 Codex auth semantics | conditional；只提供 non-live abstraction |

最小 unavailable reasons 為 notInstalled、notAuthenticated、awaitingSource、unsupportedVersion、unsupportedSchema、invalidData、permissionDenied、providerError、stale、continuityUnknown。沒有 live request evidence，因此不增設 speculative network／temporarilyUnavailable／contractChanged 判斷。既有 ProviderStatus/UI 文案仍沿用 sanitized generic failure；新契約提供 typed reason 供未來 UI query。

### 18.3 官方輸入 → validated contract → 自有 v1 snapshot

`ClaudeStatusLineParser` 的 private `ClaudeStatusLineInput` 只解碼 `rate_limits` → `five_hour`／`seven_day` → `used_percentage`／`resets_at`。16 KiB 上限，missing/null 的兩視窗獨立保留，unknown/private fields 不模型化、不保存 raw input。缺少 rate_limits 表示沒有回報，不推論 unsupportedContract／auth／network。

`ClaudeQuotaValidation` 產出 `ClaudeValidatedQuotaSample`／`ClaudeValidatedQuotaWindow`，再由 `snapshotDocument()` 明確投影為 QuotaMew-owned camelCase `ClaudeUsageSnapshotDocument`。沒有 filesystem writer。Subscription quota 與 local activity／Anthropic API billing 不共用欄位；gateway spend、paid credits、overage 不投影為 Reserve。

**選擇 A：安全硬化 schemaVersion 1**。`capturedAt` 原樣轉為 observedAt，已知語意不需新增 upstream timestamp。v1 optional version 仍可 decode，但缺少／畸形版本無法通過 current-use gate；不為 backward compatibility 放寬此條件。Known schema 先驗證 envelope；future schema 在 payload decode 前拒絕，future Claude executable version 則另依資料契約驗證，兩者不同。

- Percentage：finite 且 0...100；0／fraction／100 有效，negative／>100／NaN／Inf／string／bool／其他 type 拒絕。任一已提供 core field 無效即拒絕整份 sample，不悄悄丟欄位或 clamp 後 available。
- Reset：Unix epoch seconds，產品保守範圍 2000-01-01...2100-01-01；此寬範圍不是方案 reset duration，足以排除當代 milliseconds-shaped 值／overflow／不可用 Date。Missing reset 仍可顯示有效百分比；reset-only 不補 percentage；invalid reset 拒絕。
- `ClaudeResetObservation` 區分 missing、reported(Date)、expired(Date)。過去或恰等於 now 的 reset 保留原值；不 set used=0、不 advance、不宣稱新 cycle。
- 同一 sample 若任一已回報視窗 reset 到期，或 observedAt 年齡 >15 分鐘，normalized `UsageSampleValidity.stale` → UsageService `.stale`。整份 conservative stale gate 保留各視窗資料，避免把其中一個 expired window 包裝成 available；未來 M4 可另規劃每視窗 presentation。
- `ClaudeSampleProvenance` 只有實際本機 observedAt；沒有 sourceFetchedAt／mtime freshness。未來觀察時間 >5 分鐘 skew 拒絕，重讀同檔不 renew。unexpired 只表示本機樣本通過 age/expiry gates，**不證明上游服務 fresh**。
- Version：missing／malformed → unverifiedVersion；<2.1.80 → unsupportedVersion；2.1.80...2.1.242 → quotaFieldsOnly；2.1.243...2.1.246 → idleExpiryFix；較新 → future 並允許同樣 schema validation。Strict numeric semver、bounded length、canonical output；必要 gate 不等於 runtime success。

### 18.4 Failure、diagnostic 與 privacy

Reader missing → snapshotNotFound／awaitingSource／既有 notConfigured；EACCES/EPERM → permissionDenied；unsupported own schema → unsupportedSchema；wrong type／malformed bytes → invalidSnapshot；numeric/reset/observation invalid → typed ClaudeContractError；未知 I/O／runner failure → 固定 providerError，不洩漏 path／stderr／NSError body。

`ClaudeAuthDiagnosticRunning`／`ClaudeAuthDiagnosticRequest` 定義固定 executable candidate + `["auth", "status", "--json"]`、stdout 16 KiB、stderr 4 KiB、10s timeout、closed stdin。`ClaudeAuthDiagnostic` 注入 runner 並遮罩未知錯誤、保留 typed timeout／cancellation；`ClaudeAuthStatusParser` 只 decode loggedIn Bool，loggedIn=true + exit 0／false + exit 1 才形成 broad auth state。任意 nonzero／錯誤 JSON 不等於未登入；authenticated 不等於 subscription quota available。

**沒有 production auth runner**。OS timeout enforcement／terminate/reap／pipe cleanup 是未來 runner 的明文契約，不以 fake tests 冒充 process implementation。本輪沒有執行 Claude CLI，也不在 quota refresh 呼叫 auth。

`ClaudeInstallationProbing` + `ClaudeInstallationLocator` 只接受外部提供的最多 8 個 executable candidates，順序偏好 usable native，失敗再考慮 npm。所有候選 missing 才 notInstalled；unusable 不當作 notInstalled／notAuthenticated；mixed ambiguous failures 安全 fallback providerError；future version 可通過。沒有 production inventory、arbitrary filesystem scan、login shell 或 PATH mutation。

所有 parser/error paths 只輸出 typed allowlist；synthetic credentials/email/prompt/workspace/transcript/session fields 從 normalized sample/document／diagnostic state／descriptions 中消失。Known field 含 fake secret 而 decode failure、malformed version、unknown runner stderr-like NSError 均不向外傳 raw string；foundation code 無 raw logging。

### 18.5 Filesystem、continuity 與 hard gates

- Reader 用 pinned descriptor openat 走每層目錄、O_NOFOLLOW 拒絕祖先/leaf symlink；O_NONBLOCK + fstat regular file 排除 FIFO；同 effective UID、拒絕 group/other writable。Read 16 KiB+1，讀前後 size/mtime/metadata 不一致拒絕；所有 owned handle defer close，cancellation 保留。
- Atomic rename race 測試讀取已 pinned 舊 inode，下一次讀新 inode，沒有混合／freshness renew。Partial/malformed snapshot 拒絕。Owner mismatch 用 synthetic stat 測試，不需 chown；EACCES/EPERM 用 injectable fake opener + errno classifier，不假裝真實 OS 權限故障已實測。
- 現有 v1 允許同 UID 且非 group/other writable 的 0644；M2 bridge writer 應實作 owner-only 0700 directories／0600 file、atomic writes。此 reader 不宣稱防範同 UID malicious writer／完整 writer authenticity，亦不為既有 file chmod。
- Account continuity 固定 unknown；沒有 account ID、email/token hash、credential access。Claude disable／invalid/source failure 清 AppModel cached sample；Codex cache 行為不變。M3 完整 source-generation/account lifecycle 尚未開始。
- `ResetNotificationPolicy` + `LocalResetDetector` capability gate 排除 Claude，清其 baseline/dedup；`NotificationService` 排除 eligibility 並取消舊 Claude pending requests。有效百分比+future reset、甚至人工 new-cycle-like transition，都不能取得通知資格。
- Runtime Activity 仍只有 CodexTokenActivitySource；Settings consent 查 capability；Claude Account Activity／Insights unsupported、無 stats-cache fallback。Reserve unsupported，沒模型化 gateway/credits/spend。

### 18.6 驗證與交付

新增 ProviderCapabilitiesTests、ClaudeQuotaContractTests、ClaudeDiagnosticContractTests；擴充 ClaudeProviderTests／ClaudeSnapshotReaderTests、AppModelTests、NotificationServiceTests／LocalResetDetectorTests。移除既有 Claude 140→100 available expectation，將人工 Claude 通知／跨 snapshot reset entitlement expectations 改為拒絕；Codex DTO mapping 與 shared defensive presentation clamp 不改，避免新增 Codex semantics。

| 驗證 | 實際結果 |
| --- | --- |
| Targeted XCTest | 最後一輪 131 tests：130 passed、0 failed、1 expected live-notification opt-in skip |
| Full deterministic XCTest | 518 tests：511 passed、0 failed、7 expected opt-in skips；xcresult summary 驗證非零 executed count |
| Full skips | ActivityServiceLive、ActivityModelLive、CodexTokenActivitySource live、NotificationService live delivery、CodexProvider live、ActivityWindowLive、bounded synthetic reconnect resource opt-in |
| Runtime warnings | Full xcresult 有 2 筆 user-initiated 等待 utility QoS priority-inversion warnings；未視為功能失敗或無警告證明，未擴大修改 Codex transport／效能範圍 |
| Clean Debug build | 獨立 derived data、clean build、exit 0；quiet build log 無 warning/error |
| Clean Release build | 獨立 derived data、clean build、exit 0；quiet build log 無 warning/error；非簽章／公證／distribution／resource profile 證明 |
| git diff --check | passed |
| Localization | 無 String Catalog／localization 變更，不新增 user-facing 文案 |
| Documentation | 本文件 + ARCHITECTURE.md；public README status／ROADMAP 不改 |
| Metadata／beta | App 0.3.0 / build 6、test target 0.1.1 / build 1 保持不變；v0.3.0-beta.1 commit 仍 87485c2e1ac65c90718a091cb2e521d8443519b3 |
| Live boundaries | 無 Claude quota CLI/network、bridge install/write、settings mutation、credential/transcript read、登入／登出／prompt；沒有改 website／beta release files |

第一輪 targeted 的 9 個 reader failures 來自 Foundation 暫存 URL 導向 `/var` symlink；fixture 改為明確 `/private/tmp`，保留 production 祖先 symlink gate，後續重跑通過。最後結果來自 `/tmp/quotamew-claude-m01-targeted-final.xcresult` 與 `/tmp/quotamew-claude-m01-full.xcresult`；這些為本機暫存驗證產物，不含 live Claude payload，不 commit。

Local commits 分為能力/安全 policy 與 quota/parser/reader foundation 兩個 coherent units；不 push。實際 SHAs 與 final clean status 記於聊天交付，避免文件自我引用 commit。**CLAUDE M0/M1 COMPLETE — READY FOR PASSIVE BRIDGE DESIGN**。

M2 建議只開始 passive bridge design：人工 previewable/reversible composition、bounded stdin allowlist、owner-only atomic writer、觀察時間與上游 freshness 限制、source generation fencing；先驗證正常符合資格的訂閱 session 被動交付，再評估 M3／M4。通知仍須獨立 M5 證據，個人 Activity／Insights／Reserve 維持 unsupported。

## 19. M2A — Passive bridge core（2026-10-05）

本節為 M0／M1 後續的 **synthetic/non-live** 實作紀錄，優先於上方歷史段落的 M2 尚未開始敘述。M0 COMPLETE、M1 COMPLETE、M2A COMPLETE；M2B NOT STARTED、M3+ NOT STARTED。App 仍 **Experimental / Unverified**。

### 19.1 Preflight 與 delivery decision

- 起始 branch `feat/claude-provider-foundation`，HEAD `987dd080b8087a07c1ac1deb36fc4e7f16ee0d9d`，working tree clean。
- `origin/main` `924df240b0311bb82c261692beae18204d8b94f7`；`origin/main...HEAD` 為 0 left／3 right；log 有 `e8e0152`、`f56a4de`、`987dd08`。沒有 fetch/rebase/push，也未假定 checkpoint 已在 remote。
- Current project 使用 Xcode filesystem-synchronized App／hosted XCTest targets、Swift 6、complete concurrency、macOS 14 minimum；本輪 toolchain 為 Xcode 27.0。選 **A：小型 Swift command-line helper target**，App 以 dependency + CodeSignOnCopy 內嵌 `Contents/Helpers/ClaudeQuotaBridge`。

| 方案 | 決策與理由 |
| --- | --- |
| A — Swift helper target | 採用。Parser／domain source 共用、獨立 scheme、App build 自動攜帶 helper；能對 executable 與 embedded product 分別驗證 |
| B — opaque embedded executable | 封裝結果仍為 embedded executable，但不採外部 prebuilt blob；source／signing 與 project 同步維護 |
| C — script around App binary | 不採用。無需啟動 SwiftUI App 或增加 early-launch dispatch；也避免 shell JSON parser |
| D — package／其他機制 | 現有 project 已支援 tool target，無需增加 package/module／runtime dependency |

Helper 與 App 共用 `ClaudeQuotaContract`、`ClaudeStatusLineInput`、`ClaudeSnapshotDTO`、reader／writer／bridge composition，以及必要的 pure ProviderID／capability types。`CLAUDE_BRIDGE` 只排除 App-specific error-to-status conformances；validation 不分叉。Setup preview 留在 App module，沒有 installer/UI。Debug／Release product 各自內嵌 tool；development derived-data path 不能當作 future installed path。未來選 stable App bundle path，App upgrades 原子更新 App 與 helper，搬移／刪除 App 時 setup 必須辨識失效並 rollback，不能靜默重寫 command。Developer ID／hardened-runtime／notarization 需對整個 bundle 另行驗證，本輪不是 distribution proof。**沒有安裝 helper**。

### 19.2 Input／privacy／snapshot contract

官方 [status-line](https://code.claude.com/docs/en/statusline) 定義 `version`、conditional `rate_limits` 與兩視窗欄位。本輪重新唯讀查核官方文件，未執行 Claude。

| 邊界 | 實作 policy |
| --- | --- |
| stdin transport | 64 KiB strict bound，monotonic 2-second deadline，nonblocking descriptor + poll，讀到 EOF 才交付；不使用 readToEnd |
| capture parser | 沿用 M1 16 KiB bound；invalid UTF-8／malformed JSON／wrong known types 形成固定 error，無 raw input echo |
| headroom | 完整官方事件有 workspace／context／prompt-cache 等未知 metadata；16…64 KiB 可不 capture 但完整轉送 renderer。64 KiB 是保守產品 bound，不是官方最大大小保證 |
| allowlist | `version`；`rate_limits.five_hour/seven_day.used_percentage/resets_at`。只有 canonical version、validated windows 與 local observedAt 進 projection |
| discard | cwd、workspace／git／repo、transcript、session／prompt、model／conversation、cost、tokens、email／account／credential／unknown nested fields；不序列化、不留 logs |
| output | 同一 M1 camelCase `ClaudeUsageSnapshotDocument` schemaVersion 1；`capturedAt` ISO8601、`claudeCodeVersion`、`rateLimits.fiveHour/sevenDay`。不新增第二種 quota format、不保存 raw rate_limits object |
| default location | 既有 `~/Library/Application Support/QuotaPulse/Providers/Claude/usage-v1.json`，helper 明確 `--snapshot-file` 可供 synthetic/dev fixture；不是 settings/provider input 可控制的 path |

原始 bytes 只短暫保存在單次 invocation 記憶體，供 downstream byte-identical stdin forwarding；QuotaMew projection 不保存它。Synthetic tests 以假 email/token/transcript/cwd/prompt/session/nested secret 驗證 output top-level keys 與不洩漏 errors。No-downstream mode 不輸出任何 renderer text；是否 user-facing 留待 M2B。

### 19.3 Observation／generation／invalid event

- **observedAt** 是收到完整 event 且 quota/version validation 成功後取的本機時間；不取 mtime、不取 upstream fetchedAt，不是 quota cycle start 或 login time。v1 ISO8601 儲存精度為秒；generation 可區分同秒內 replacement。
- 重複同一 quota event 是新的本機 observation，可前進 observedAt，不證明 Anthropic 重新查詢上游、不代表 account continuity／reset completion。
- Generation 選最小的 **atomic inode replacement marker**：reader 同一 pinned descriptor 的 device／inode／ctime。每次成功 delivery 換 inode，重讀同檔不換 generation。它只在目前 source lifecycle 中使用，不寫入 v1、不建立 permanent identifier，不拿來證明帳號／cycle；M3 lifecycle wiring 尚未開始。Filesystem marker 不是對抗同 UID 惡意 actor 的 authenticity protocol。
- `rate_limits` missing/null、兩視窗都 missing/null 或無有效 quota/reset fields → `noRateLimits`，**選 B：不 replace 舊檔**。Last snapshot 保持原 observedAt 並按既有 >15-minute age／expired reset stale；不讓無 quota event 將舊 limits 變新。Gateway spend-only 亦不 capture。
- 單一視窗有效時寫只含該視窗的 snapshot，另一窗不補 0、不沿用舊窗。Expired reset 是有效歷史報告，保留實際 percentage/reset 並由 M1 標 stale，不推算重設。
- Malformed／invalid quota／version／write failure → 固定 typed result，舊檔完整保留、不刷新 observedAt；不新增 competing invalidation marker。這保留 M1 unknown account continuity 的限制，不能判定即時帳號切換；讀取時不把 last-known sample 包裝為 upstream fresh。
- M1 version gates 完整沿用：missing／malformed → unverifiedVersion；<2.1.80 → unsupportedVersion；已知可支援版本／future version 均仍須相同完整 schema/field validation。版本不是 authentication／live success 證據。

### 19.4 Atomic writer／path security

`ClaudeSnapshotWriter` 從 `/` descriptor openat 逐層走訪，O_DIRECTORY／O_NOFOLLOW／CLOEXEC；不先 string-check 再 unrelated open。Ancestor 必須 root／same effective UID，拒絕 group/other writable；root-owned sticky temporary ancestors 支援 synthetic fixtures。Missing directories mkdirat 0700，最終 provider directory same UID／0700；既有 mode 不安全則拒絕，不擅自 chmod。Leaf fstatat AT_SYMLINK_NOFOLLOW 檢查 regular、same UID、0600、single hard link；拒絕 symlink、FIFO、directory、hardlink、其他 owner/mode。

Final-directory nonblocking flock 避免 cooperating concurrent writers 重疊；busy 回安全 write failure。Unique exclusive same-directory temp file 0600 → complete checked write loop → fsync file → cancellation + leaf revalidation → renameat atomic replacement → fsync parent。Owned descriptors 全 defer close；每個 precommit failure／cooperative cancellation cleanup temp；final 不 truncate。Parent fsync 在 rename 後失敗時結果為 writeFailed，但已 committed 的 final 仍完整，只是 durability 未確認；不聲稱 rollback。

Synthetic tests 覆蓋 pinned old inode/new inode、temp cleanup/no-partial-final、leaf symlink 在 commit 前插入、ancestor rename 後不 redirect 至替代目錄、permissions／synthetic wrong owner、FIFO/hardlink、8 concurrent writers（成功或 busy）、cooperative cancellation。目錄被同 UID 搬移時會寫到已 pinned 目錄，不能宣稱 requested path 永遠存在。Same UID malicious process、SIGKILL／power loss、network filesystem semantics 不在本輪證據；OS kill -9 無法執行 defer cleanup，可能留下 owner-only temp，但不產生 partially truncated final。UUID 只用 temporary basename，不是帳號或 source identity。

### 19.5 Existing renderer composition／trust／exit behavior

**不執行、不讀取、不記錄使用者真實 renderer command。** 本輪只用 caller-provided synthetic `/bin/cat`、printf／exit／sleep 等測試。

2026-12 更新。既有 renderer 命令為使用者信任的 opaque reference。helper 完整驗證 0700 私有目錄內的 0600 單一連結命令檔，配合 posix_spawn 以匿名 pipe 把命令送往固定 `/bin/sh /dev/fd/3`。原始事件走獨立 stdin，不放入 shell syntax 或 argv。舊版 `sh -c` 的 `$0` 和描述符環境可能不同，M2B 須另驗證。

stdout pump 逐 chunk 原樣送出；不加 debug text，capture silent。stderr 丟到 `/dev/null`，不回傳 renderer/private error body。Invocation resource bound 為 renderer 2 秒／stdout 64 KiB；timeout／oversize 可已有 partial renderer output，但分類與退出碼固定。M2B 必須驗證現有 renderer 在 bounds 內；不宣稱任何任意 command 都相容。超過 64 KiB stdin 或未在 2 秒內 EOF，無完整 event 可轉送，因此不啟動 renderer；capture 16 KiB overflow 的完整 bounded event則仍可成功 render。

| Capture | Downstream | stdout／snapshot／exit |
| --- | --- | --- |
| 成功 | 成功 | exact renderer stdout；保留新 snapshot；exit 0 |
| invalid/no quota/write failed | 成功 | exact renderer stdout；既有 snapshot不 renew；exit 0 |
| 成功 | exit nonzero／signal | renderer 已輸出 bytes 保留；新 snapshot 保留；exit downstream code／128+signal |
| 任意 | launch failed／timeout／output bound／I/O／cancel | 已輸出 bytes 保留；127／124／125／125／130；無 raw diagnostic |
| captured／noRateLimits | 無 downstream | 無 stdout；exit 0 |
| unverified／unsupported version | 無 downstream | 無 stdout；exit 2 |
| invalid input/quota／oversize／timeout | 無 downstream | 無 stdout；exit 3 |
| write failure／cancel | 無 downstream | 無 stdout；exit 4／130 |

Internal `ClaudeBridgeCaptureResult`、`ClaudeBridgeDownstreamResult`、`ClaudeBridgeExecutionResult` 僅含 enum／generation／exit status，沒有 raw JSON、private path、stderr 或 credentials。CLI configuration error 為 64。Downstream 專屬 process group 在 exit/timeout/cancel 清除、direct child reap，所有 pipes close；simultaneous read/write 避免 renderer 先 stdout 再 stdin 的 deadlock。沒有 bridge HTTP/auth client、persistent Claude process、general status-line rendering、timer/background polling 或 transcript I/O。

### 19.6 Preview／rollback／managed settings

`ClaudeBridgeSetupPreview` 處理 supplied synthetic settings bytes，保留 existing statusLine extra keys／original command，產生 quote 過的 helper/ref path，只改 `statusLine.command`；原先 absent 則明列 `statusLine.type` + `statusLine.command`。Has-existing-renderer 與 proposed integration 可顯示，但 private original command 不進 reports/logs。本輪沒有 settings reader/writer 或 backup persistence。

Synthetic `rollback(currentSettings:)` 只在 current 與 installed proposal 完全相同時返回 original bytes，測試證明原格式/newlines 逐 byte 還原。Conflict 則拒絕，不覆蓋 user 後續修改。Future M2B 不應持久化整份 settings：最小 durable backup 為 exact original statusLine value／absent marker、原 opaque command、installed statusLine reference，owner-only 0700/0600，不可 commit/log/upload，rollback 後移除 reference。Original command 可能包含 private paths/inline secrets，因此這項 future local storage 必須在 preview 中明示，且需要 explicit user authorization。其他 settings key 應保持當時值，不用舊全檔 backup 猜測還原；衝突需明確處理。

官方 [settings precedence](https://code.claude.com/docs/en/settings#settings-precedence)：managed > CLI > project-local > shared-project > user。官方 [statusLine settings reference](https://code.claude.com/docs/en/settings-reference#statusline)（本輪從官方 Markdown bounded read 查核）允許 Any file；`allowManagedHooksOnly`，或 outside-managed `disableAllHooks`，會限制只執行 managed statusLine。`ClaudeStatusLineSettingsEvidence` 以 supplied effective source、完整 sources/trust evidence 與這兩項 policy 判定：

| State | 未來 user-level setup policy |
| --- | --- |
| editable | source user／absent，sources/trust 完整、兩個 restriction 明確 false；可提出 preview，仍須 user opt-in |
| shadowed | effective source project-local／shared-project／CLI；不假稱 user-level edit 會生效 |
| managed | effective managed source 或上述 execution restrictions；不提出繞過政策的 activation |
| unknown | effective source、trust／config-directory／settings inventory 或 policy 不完整；不推論 editable |

沒有檢查實際 managed/project/user 設定，也沒有取得 private command。`CLAUDE_CONFIG_DIR`、settings sources/trust 實際生效與 managed policy需 M2B 授權後確認；不能僅找到 user settings 檔就聲稱它是 active source。

### 19.7 Validation／scope／M2B gate

新增 `ClaudePassiveBridgeTests`，所有 quota與 command fixtures 合成；helper integration tests 使用 `--snapshot-file` 指向 ephemeral `/private/tmp/quotamew-m2a-*`，不寫 personal default snapshot。App normal build 會攜帶 helper但 runtime 不要求已配置；沒有 AppDependencies/launch auto-setup、background probe、polling 或 capability expansion。

Validation counts／paths 在 final run 完成後記錄於下表；不把 build/test pass 當 live account、notification、manual UI、notarization 或 production performance 證據。

| Validation | Result |
| --- | --- |
| Bridge tests | **38 passed／0 failed／0 skipped**，包含於 final scoped Claude run；最初獨立 bridge run 的 32 tests 也通過，之後新增 6 cases 由 final scoped/full runs 驗證 |
| All Claude/foundation tests | **83 passed／0 failed／0 skipped**；`/private/tmp/quotamew-m2a-claude-verified.xcresult`，包含 M0 capability、M1 parser/reader/diagnostic/provider 與 M2A bridge |
| Full deterministic XCTest | **556 tests：549 passed／0 failed／7 expected opt-in skips**；`/private/tmp/quotamew-m2a-full-verified.xcresult`，summary 確認非零 executed count；2 筆 QoS priority-inversion runtime warnings，如實保留，不擴大修改 transport |
| Full skips | ActivityServiceLive、ActivityModelLive、CodexProvider live、CodexTokenActivitySource live、ActivityWindowLive、NotificationService live delivery、bounded synthetic reconnect resources |
| Clean Debug／Release App builds | 各自獨立 derived data、clean build **exit 0**；quiet logs 無 compiler warning/error；不是 production signing/notarization/performance acceptance |
| Explicit helper Debug／Release builds | `ClaudeQuotaBridge` scheme 各自 clean build **exit 0**，quiet logs 無 compiler warning/error；hosted XCTest 執行實際 bundled helper，tool target 不另建重複 test target |
| Helper synthetic execution | Debug／Release embedded helper 各 **7 CLI scenarios passed**：capture/privacy/mode、malformed、unsupported version、transport oversize、exact cat composition、capture oversize 仍 render、不安全 command mode；全部明確 temp snapshot override |
| Signature verification | built Debug／Release App 與 Release embedded helper 的 `codesign --verify --strict` 通過；只有本機 build signature 結構檢查，不等同 Developer ID、公證或 public artifact 驗證 |
| git diff --check | **passed**；explicit staging 後另執行 cached check |

Clean App logs／derived data 為 `/private/tmp/quotamew-m2a-clean-debug*`、`/private/tmp/quotamew-m2a-clean-release*`；helper 為 `/private/tmp/quotamew-m2a-helper-debug*`／`helper-release*`。XCTest-instrumented helper 產生的 `default.profraw` 已辨識為 LLVM coverage artifact，移出 checkout 至 `/private/tmp/quotamew-m2a-test-helper.profraw`，不 commit。測試產物不包含 live Claude payload。

無 localization changes；文件變更僅本文件與 ARCHITECTURE.md。App 0.3.0/build 6、test metadata、beta.1 peeled commit `87485c2e1ac65c90718a091cb2e521d8443519b3` 不變。無 website/release artifact edits。Claude settings（home 與 repo）、登入/登出／帳號、credentials／transcripts/history、Claude prompts、undocumented quota HTTP endpoints 全未觸及。無 real/private quota snapshot；notifications 仍 M5 gated，Account Activity／Insights／Reserve unsupported。

**M2B core gate ready**：deterministic boundary/composition/rollback/privacy 與 App/helper builds 都須通過下表 final results。M2B 仍需獨立 user authorization；本輪不啟用、不代替 authorization。下一階段尚需：

1. 授權後確認 effective settings source／config-directory／trust／managed restrictions，提出 exact keys／helper path／owner-only reference storage／rollback preview；不要輸出 private command。
2. 在正常 eligible authenticated Pro/Max session 被動收到官方 event；不發測試 prompt、不查 credentials、不要求為測試換帳號。需驗證安裝版本/schema／conditional fields；未登入或不符合資格時如實等待。
3. 既有 renderer 的實際 bytes/output/exit/environment/cwd compatibility、2 秒／64 KiB bounds、helper bundle搬移／upgrade behavior；只保留 sanitized evidence。
4. 經 user-approved reversible setup 驗證 original statusLine exact rollback、conflict handling、reference cleanup；不以刪除 statusLine 取代還原。
5. 個人 snapshot安全 metadata、passive observedAt、duplicate event／missing／idle expiry／failure behavior與 App reader interoperability。不能由 generation 推論 account/reset continuity；M3/M4 仍需分開驗收。
6. Production resource profiling與 Developer ID/notarization 為另外的 gates；M5 notifications 與 Activity/Insights/Reserve 不由 M2B 自動授權或開啟。

## 20. M3 — Provider／source lifecycle（2026-10-05）

本節為目前 checkpoint，優先於前文歷史階段的「M2B／M3 not started」。所有 lifecycle evidence 都使用 synthetic deterministic sources，不啟用 real bridge。

### 20.1 Preflight 與 M2B deferred state

| 項目 | 記錄 |
| --- | --- |
| Starting branch | `feat/claude-provider-foundation` |
| Exact starting SHA | `1457f6b2e14fd58e75acb74de5858d54d559f3ae` |
| Working tree | 開始時 clean |
| Remote | `git fetch origin` 後 local branch = remote branch，均為 starting SHA |
| M0／M1／M2A commits | `e8e0152`、`f56a4de`、`987dd08`、`279a02f`、`1457f6b` 在本分支歷史中 |
| origin/main | `924df240b0311bb82c261692beae18204d8b94f7`，本次 fetch 未前進；未 rebase |
| M2A | COMPLETE |
| M2B technical preview | COMPLETE（本輪接受已提供的 checkpoint；不要求保留 detailed preview artifact） |
| M2B live acceptance | DEFERRED / ENVIRONMENT BLOCKED：authenticated eligible Claude session 尚不可用，缺少正常 session 自然交付官方 status-line rate_limits 的 live evidence |

M2B **不是 failed**，不代表 bridge failure、provider failure 或 unsupported contract。不得要求為測試購買、登入或建立 Claude session。Detailed preview report 屬於 ephemeral `.build` evidence，不 commit、不成為 permanent project state；本節不複製 private command、settings bytes、preimage／postimage fingerprints、private helper artifacts 或帳號細節。

### 20.2 最小模型與 publication policy

M3 不另造一整套 source enum；沿用 `ProviderCapabilities` 的支援契約、`ProviderRuntimeAvailability` 的 typed reasons，新增至 normalized `ProviderState` 的 runtime availability 與既有 optional snapshot 分開表達。Support conditional ≠ source exists ≠ fresh published data；runtime available 只代表本次可用 source observation，不是所有 capabilities 自動可用。

| Source／lifecycle event | Status／runtime | Current snapshot |
| --- | --- | --- |
| Enabled，首次無檔／bridge 未產生 snapshot | notConfigured／awaitingSource | nil；不猜 auth／network／零額度，不啟動 setup |
| Valid five-hour only／seven-day only／both | available／available | 只包含 validated windows；missing window 不補 0、不沿用舊窗 |
| Both windows absent／empty | usageUnavailable／awaitingSource | nil；保持 M1/M2 conservative no-quota policy |
| CapturedAt age >15m | stale／stale | nil；adapter 歷史樣本不進 current publication |
| 任一 reported resetAt <= now | stale／stale | 整份 nil；包含一窗 expired、另一窗 otherwise valid |
| Malformed／oversized／invalid values | refreshFailed／invalidData | nil；不把 corruption 分類成 network outage |
| Unsupported schema／Claude version | refreshFailed／unsupportedSchema 或 unsupportedVersion | nil |
| Missing／malformed version | refreshFailed／unknown | nil；不假稱 upstream unsupported |
| EACCES／EPERM | refreshFailed／permissionDenied | nil；暫時存取問題可由後續有效 read 恢復 |
| 其他不可讀／未知 I/O | refreshFailed／providerError | nil；不猜移除或 logout |
| 曾存在的檔案／bridge directory 移除（ENOENT） | notConfigured／sourceUnavailable | nil；與 initial awaitingSource 區分 |
| Pinned source 與 current path generation 不同 | refreshFailed／sourceUnavailable | nil；下一輪重新驗證最新來源 |
| Provider disabled | disabled | nil；不刪 disk snapshot 或使用者設定 |
| Re-enabled | loading，重新 bounded read | 不信任前次 in-memory quota |

Stale 選 **B：清除目前額度呈現**，不是 silent last-known fallback。`capturedAt` 保持 local observedAt，exact 15-minute boundary 依 M1 為仍可用，>15-minute stale；reading same file／changing mtime 不刷新年齡。Invalid replacement A→B 清除 A；B 不 renew A freshness。Helper 收到 missing／invalid event 不寫 replacement 的 M2A policy 沒變：若 disk A 仍存在，reader 只依 A 原 capture/reset 驗證，無從推斷未寫入的上游事件或帳號切換。

### 20.3 Generation、disable／re-enable、continuity

- `ClaudeProvider` 是 actor；每次 fetch 取得 bounded process-local read sequence。較晚的 read 已開始後，舊 completion（success 或 error）一律不能覆蓋它。這處理直接重疊的 adapter calls，不取代 application refresh coalescing。
- `readObservation()` 帶 M2A device／inode／ctime marker；同次 fetch 發布前 `currentGeneration()` 透過 no-follow bounded metadata open 再檢查 current path。Reader 也比較 read 前後 size／mtime／ctime，拒絕 in-place mutation。所有 handles 以 defer 關閉；沒有 watcher、persistent descriptor 或 background source task。
- Marker 只比 equality，不用 inode 數值猜時間排序；不序列化，不作 account／reset-cycle identity，不 renew observedAt。不帶 filesystem marker 的 document-only fixture仍由 fetch sequence／AppModel guard 保護。
- AppModel 已有整輪 `refreshGeneration` 與 provider enablement `providerLifecycleGenerations`，因此不新增 provider-specific enable/disable counter。停用增加既有 generation、立即清 publication，late refresh 不得 republish；重新啟用先清 in-memory values，由既有單一 follow-up refresh 重讀驗證。
- 全部 provider 停用時取消共用 scheduled work；仍有其他 provider 時保留既有 application refresh。已開始的 bounded read 可收尾，晚到結果丟棄。Claude adapter 不擁有 child process、timer、watcher、長期 Task 或 cache。
- Account continuity 永遠 unknown；absence／replacement 不證明 logout、switch 或 same account。沒有 persistent same-account baseline、cross-source cycle claim、completed-reset inference。
- Reset timestamp 是 display data；到期不設 used=0、不建立下一期、不 advance resetAt、不宣稱 reset completed。必須有 future valid source observation 才能提供新 quota。

### 20.4 Cache、schedule、startup、notification／UI gates

Claude 沿用 M0 `retainsUnavailableQuotaSample == false` 並強化 stale/current publication：awaiting、malformed、unsupported、permission denied、missing、disable 與 stale 都清 current quota；loading 不借用前次 Claude snapshot。Codex failure／disabled／loading cache policy 未變。AppModel 在 completion time 再檢查 expiry，避免 sample 在其他 provider work 期間過期。

Manual／background application refresh 只讀 latest passive file；RefreshCoordinator 仍共用一個 task、UsageService 仍 sequential。既有 application schedule 以 normal interval 與 Claude capture/reset expiry 的較早 deadline 排程，沒有新增獨立 timer／polling loop。Stale／no source 不會安裝 bridge或建立新 freshness；正常 application background refresh 仍依既有 cadence。Visible pure projections 同樣依 now 清除已過期 Claude數值；無法即時偵測最後檢查之後的外部 file replacement，會在下一次 application refresh 檢查。Shared sleeper tolerance／sleep-wake 不構成精準秒級 expiry delivery。

Startup enabled + missing／fresh／stale／invalid 各走同一 read contract；disabled + source exists／missing 完全不讀。Malformed→valid、stale→valid、missing→valid、permissionDenied→valid 與 disabled→enabled→valid 可不重啟恢復。沒有 Claude settings scanner/writer、auth call 或 real bridge activation。

Notification support 在 M5 前仍 unsupported。啟動、provider transition／source evaluation 會清除 gated Claude reminder dedup與 completed-reset baseline；沿用 provider-scoped cleanup 移除 pending approaching／completed requests，destructive point 重新查目前 capability/enablement。即使 fresh values + future reset，也不建立新 request或請求 notification permission。Account Activity／Insights／Reserve 仍 unsupported，沒有 local stats、API analytics 或 placeholder zeros。

M4 visual redesign 尚未開始。唯一 correctness adjustment 是既有 Claude stale presentation 不再顯示數值，以既有 Stale／Usage may be out of date／Usage data unavailable／Experimental localized keys 呈現；選單列與 windows projection 也不呈現 expired quota。沒有 layout、localization catalog、version/build、website 或 release changes。本輪不宣稱 light/dark／keyboard／VoiceOver 的人工 UI acceptance。

### 20.5 Validation 與 live evidence 邊界

新增 deterministic `ClaudeSourceLifecycleTests`，涵蓋 initial／partial windows、age/reset stale／same read、replacement／removal／recovery、controlled late async completion、disable／re-enable、startup、coalescing、generation/account separation、notification capability與 render-time expiry。Reader 新增 descriptor-close tests；NotificationService 新增 gated Claude pending／baseline清除與 fresh quota 不通知 tests。所有來源為 supplied DTO或 generic project-owned ephemeral test file；沒有私人 paths/payload/settings evidence。

| Final validation | Result |
| --- | --- |
| Focused lifecycle／reader／Claude notification safety | **60 passed／0 failed／0 skipped** |
| Final source-generation lifecycle | **38 passed／0 failed／0 skipped**；舊 success／failure race fixtures 明確攜帶 typed file-generation marker |
| All Claude／capability foundation | **123 passed／0 failed／0 skipped**；包含於下列 scoped run，full result tree 亦確認全部 class counts |
| Scoped Claude + AppModel／refresh／notification／presentation | **234 tests：233 passed／0 failed／1 expected live-notification skip** |
| Full deterministic XCTest | **599 tests：592 passed／0 failed／7 expected opt-in skips**；xcresult summary 確認非零 executed count |
| Full expected skips | ActivityServiceLive、ActivityModelLive、ActivityWindowLive、CodexProvider live、CodexTokenActivitySource live、NotificationService live delivery、bounded synthetic reconnect resource probe |
| Runtime warnings | 最終 current-source full run **2 QoS priority-inversion warnings**；較早 full run 為 3 筆，focused/scoped 無 runtime warning。不為靜音修改 QoS |
| Clean Debug／Release | 各使用獨立 derived data，clean build **exit 0**，無 compiler error；各有一筆 AppIntents metadata extraction skipped（無 AppIntents.framework dependency）build-tool warning，與 QoS 分開記錄 |
| git diff --check | **passed** |
| Test additions | **43 new tests**：38 source lifecycle、2 reader resource、3 notification safety；既有 expired-source assertion 更新為 current snapshot cleared |
| Localization／metadata | localization catalogs、Xcode project、version/build 均無 diff；沒有 M4 layout redesign |

Final xcresults 與 clean-build logs 使用 generic project-owned ephemeral M3 test categories，皆在 repository 外，不 commit。第一輪新測試編譯曾因捕捉 XCTest `self` 進 Sendable clock closure 被拒絕；改為 capture immutable Date，最終 runs 如上全數通過。沒有把測試 fixture或 cancellation checks 當 production performance／manual UI proof。

**M0 COMPLETE／M1 COMPLETE／M2A COMPLETE／M2B LIVE ACCEPTANCE DEFERRED／M3 COMPLETE（synthetic）**。Synthetic pass 不更新 M2B live acceptance。未來正常 eligible authenticated session 的 passive delivery、actual renderer compatibility、user-authorized reversible setup／rollback仍屬 M2B，production performance／signing／notarization亦為獨立 gates。M3 不要求這些 live evidence 才能驗證本機 lifecycle。

下一步 M4 可根據 typed runtime／capability／publication 三層狀態規劃 capability UI；保留 Experimental／Unverified、source waiting/stale/unavailable 與 unknown continuity 邊界，不將 UI 工作授權解讀成 bridge activation／notifications／Activity 開放。

**CLAUDE M3 COMPLETE — READY FOR CAPABILITY UI**。

## 21. M4 — Capability-driven UI（2026-10-15）

### 21.1 Preflight 與授權例外

- 分支 `feat/claude-provider-foundation`，起始工作目錄乾淨，HEAD `235e542f8fa44ffcbd178d0ffdf4ffc6f5d773f3`。
- Fetch 後 origin/main `924df240b0311bb82c261692beae18204d8b94f7`；本機相對 main ahead 7／behind 0。
- Remote feature `1457f6b2e14fd58e75acb74de5858d54d559f3ae`；本機 ahead 2／behind 0，差異為預期的 `36fbe90`、`235e542`。使用者明確核准以目前本機 HEAD 繼續、不推送，作為 remote-equality preflight 例外。不 rebase、不改 branch／version／build。
- M0／M1／M2A／M3 implementation 已確認；M2B live acceptance 仍 DEFERRED / ENVIRONMENT BLOCKED。這是開發驗證限制，不是產品 authentication warning。

### 21.2 UI surface audit 與 conditional 分類

| Surface | M4 決策 |
| --- | --- |
| Dashboard／ProviderStateView | typed runtime reason → 安全產品文案；provider enabled 不代表已取得額度；停用沿用 Dashboard 隱藏、Settings 可重新啟用 |
| Provider card／accessibility | Claude header 固定 Experimental / Unverified；支援標籤可換行，狀態以文字與圖示表達，不只依顏色；Claude 使用中性狀態色 |
| Settings Providers | 開關、conditional source 說明、目前狀態與 unsupported features 說明分開；無 setup installer 或假控制項 |
| Onboarding | Claude 使用相同 runtime presentation，避免 stale → Configured 被理解為目前 quota 可用；通知適用範圍由 capability 產生 |
| Status item／provider pin | 明確 pin 不 fallback；fresh partial window 保持各自身份；無值用 `—`，沒有 0／100% 或假倒數 |
| Menu-bar quota Settings | capability 決定 Reserve option；不支援的既有 Reserve preference 不被偷偷覆寫，提供文字與明確改選動作 |
| Right-click／window route | 現有 Account Activity 是全 App 的 Codex 入口，與 quota pin 獨立；menu 建立與 window show 都檢查 activity provider capability |
| Account Activity Settings | 只有 capability 支援的 activity model 才提供 consent section；無 Claude Activity placeholders；現有 store 仍拒絕 Claude enablement |
| Commands | 無獨立 SwiftUI Commands／Claude launch route；現有 Activity refresh Command-R 僅在已支援的視窗中，保留原行為 |
| Insights | 需要 accountActivity 和 activityInsights 兩種支援；Codex query／period semantics 不改 |
| Reserve | contract gate 加入辨識與 menu-bar projection；不新增 Claude credit／overage 類型 |
| Notifications | 保留全域偏好與 Codex 排程，依能力明示適用 provider；Claude 既有 scheduling gate 不改、不新增 provider preference |
| Diagnostics | 顯示 Claude verification label 與目前安全 quota 狀態；不新增 path、command、fingerprint、payload、settings 或 auth 欄位；copy report 原 allowlist 不擴張 |

Conditional 分類：

- **A branding**：ProviderID display name／icon、Claude verification label 與個別 Settings row 身份保留；verification 文案集中於 `ProviderInterfacePresentation`，不由 available 推論 Verified。
- **B provider semantics**：Codex runtime-not-detected／runtime-launch copy、Codex regular/reserve alias identity、Claude M3 expiry／source lifecycle／account continuity保留，不廣泛 refactor。
- **C capability logic**：reserve visibility 原 `.codex` guard 改用 reserveBucket；新增 Account Activity／Insights／notifications／resetTimeDisplay／quota visibility gate，來源一律為 M0 capabilities。原 Claude stale branch 使用既有 retainsUnavailableQuotaSample policy；Claude notConfigured 特例由 typed source presentation 取代。
- **D compatibility**：SettingsStore 的各 provider persisted keys、ActivityService 的 Codex setter、NotificationService 的舊 Claude pending/baseline cleanup、onboarding 的既有 Codex diagnostic adapter 保留。它們不是 UI feature table。

### 21.3 Support／runtime／enablement

`ProviderCapabilities.offers` 只回覆 supported／conditional contract 的介面資格，不考慮來源或 consent。`ProviderCapabilityAssessment.isUsable` 仍另外要求 runtime available 與 provider／feature enablement。UI 沒有把三者合併為 Connected。

Settings 開關只控制既有 provider enablement；下方說明來源必須相容且最新，啟用不會自動設定來源。Experimental / Unverified 在 fresh、stale、awaiting、invalid、unavailable、disabled 都保留。正常 Dashboard 不重複朗讀 unsupported features 清單；該說明僅在 Settings details。

### 21.4 Claude product states 與本地化

| Runtime／enablement | English | 臺灣繁中 | Quota publication |
| --- | --- | --- | --- |
| disabled | Provider disabled | 提供者已停用 | Dashboard 隱藏；Settings 保留支援說明 |
| awaitingSource | Awaiting quota source | 等待額度來源 | 無數值；說明尚未收到相容本機來源，App 尚無來源設定功能 |
| fresh valid | Usage available | 可取得使用量 | 只顯示實際存在的 5-hour／Weekly window；synthetic used 42／18，remaining 58／82 |
| stale | Quota data is out of date | 額度資料已過期 | 隱藏先前數值，等待最新額度 |
| unsupportedVersion／unsupportedSchema | Quota source needs an update | 額度來源需要更新 | 版本／格式不支援，不露出內部 schema 名稱 |
| invalidData | Quota source could not be read | 無法讀取額度來源 | 等待有效資料，不顯示舊值 |
| sourceUnavailable／permissionDenied 等 | Quota source unavailable | 額度來源無法使用 | 目前無法讀取，不顯示舊值；無 ENOENT／EACCES 等內部資訊 |

登入文案僅對 typed `.notAuthenticated` runtime evidence，沒有由 M2B deferred 推論。支援文案為「額度顯示需要相容且最新的本機來源。啟用提供者不會自動設定來源。」unsupported 說明為「目前尚不支援帳號活動、活動洞察、Reserve 與額度重設通知。」通知頁依能力產生「額度重設通知適用於：Codex」。完整新增字串 EN／zh-Hant 對應由 parity test 驗證。

**不提供 Set Up 按鈕**：沒有可交付的啟用流程時，資訊說明比 disabled 假動作清楚。無設定讀寫、statusLine composition activation、rollback artifact、private renderer invocation、Claude auth request 或 real snapshot。

### 21.5 Deterministic fixtures、accessibility 與 synthetic review

DEBUG `ClaudeInterfaceFixture` 有 awaiting、five-hour only、seven-day only、both、stale、invalid、unsupported、unavailable、disabled 共 9 種，僅供 preview/tests；不接入 production assembly。新增測試涵蓋 feature visibility、assessment 維度、menu-bar pin／partial windows／Reserve gate、unsupported window launch、Insights gate、Settings enablement與安全本地化 accessibility descriptions。

合成 native view matrix 包含 EN／zh-Hant-TW × light／dark × 348／420／560／760 pt。348 是額外檢查，涵蓋原 Dashboard 348 pt 的窄幅；原 Settings 500 pt、onboarding 600 pt 最小尺寸不增加。矩陣包含真正 provider card、Settings toggle 與共用 capability details；這是內容與換行檢查，不宣稱整個原生 Settings／onboarding 視窗每個控制項的人工操作已驗收。

初版 `ImageRenderer` 無法繪製原生 progress control；第二版超高 NSWindow cache 有裁切，因此兩批不當作 final visual evidence。最終逐狀態建立一般高度的 NSHostingView／NSWindow，擷取 native bitmap；不以 renderer artifact 改寫 production UI。

VoiceOver 的完整文字狀態與語系由 deterministic semantics tests 檢查；**實際 VoiceOver 逐項導覽、焦點與朗讀仍需人工驗收**。本輪不啟動 VoiceOver 改動使用者系統狀態；也不宣稱 real Claude live UI acceptance。

### 21.6 Validation／交付邊界

Final gate results 在本節後續驗證表記錄。所有 XCTest 使用 fake／synthetic sources；原有 live checks 維持 opt-in。local commits 不推送；不改 Claude settings／credentials／renderer、不啟用 Claude notifications、不新增 Activity／Insights／Reserve，不變更 version／build。

| Final gate | 結果 |
| --- | --- |
| Targeted capability／runtime／accessibility／localization | **20 passed／0 failed／0 skipped**；`/private/tmp/quotamew-m4-acceptance.xcresult`，final full run 亦包含同 20 項及 exact 15-minute boundary assertion |
| All Claude／foundation | **123 passed／0 failed／0 skipped**，`quotamew-m4-foundation-activity.xcresult` 與 final full tree 均確認 |
| Account Activity／Insights／shared transport | **130 passed／0 failed／4 expected opt-in skips**；包含 scoped regression 與 final full run |
| Full deterministic XCTest | **608 total：601 passed／0 failed／7 expected opt-in skips**；`/private/tmp/quotamew-m4-complete.xcresult`，xcresulttool summary 及 test tree 確認非零 executed count |
| Expected opt-in skips | Codex provider live、Codex activity adapter／service／model／window live、development notification live、bounded synthetic reconnect resource opt-in；沒有執行 live Claude |
| QoS | Final full run **1** priority-inversion runtime warning；較早 full runs 2／3 筆，scoped foundation/activity 1 筆；targeted UI 無。未修改 QoS 或 transport |
| Clean Debug | **BUILD SUCCEEDED，exit 0**；`/private/tmp/quotamew-m4-debug-final.log`，獨立 derived data |
| Clean Release | **BUILD SUCCEEDED，exit 0**；`/private/tmp/quotamew-m4-release-final.log`，獨立 derived data |
| Build-tool warnings | Debug／Release 各 1 筆 AppIntents metadata extraction skipped（無 AppIntents.framework dependency）；無 Swift compiler warning/error，與 QoS 分開記錄 |
| String Catalog | JSON／unique keys／non-empty string units 驗證通過（296 keys）；新增 23 組 EN／zh-Hant parity tests 通過；Debug／Release catalog compilation 通過 |
| Native visual evidence | **144** individual synthetic images：9 states × 2 locales × 2 appearances × 4 widths；`/private/tmp/quotamew-m4-native-final/`；另以 contact sheets 檢視要求的 awaiting／fresh／stale／disabled 在 420／560／760 的所有語系與 appearance 組合，無文字裁切或重疊 |
| Accessibility | 有完整可本地化 state text、非 color-only semantics、無 raw enum/key/path；實際 VoiceOver 導覽／朗讀與鍵盤完整互動仍需人工驗收，不以 string 或 native bitmap tests 取代 |
| Scope／metadata | Xcode project、Info.plist、version 0.3.0／build 6 未變；Claude settings 完全未存取／修改，無 activation／renderer／real snapshot／auth；public README 支援宣稱未提升 |
| Hygiene | `git diff --check` 通過；來源、測試、String Catalog、本文與 ARCHITECTURE.md 分組 local commits；無 push／rebase／release |

M4 capability UI implementation／deterministic gates 完成。**CLAUDE M4 COMPLETE — MANUAL ACCESSIBILITY ACCEPTANCE REMAINS**。下一步是以這些合成狀態做產品人工驗收，特別是 VoiceOver 導覽及 Settings／onboarding 鍵盤操作。M2B 在正常 eligible session 自然可用、且另有明確授權後才恢復；M5 notifications 仍為獨立 gate，不能從 M4 自動開啟。

## 22. M4 複驗與 M2B 續作（2026-12-13）

僅重設時間與無用量資料各自呈現。系統改時、喚醒、狀態或偏好變動重新核對有效性，設定與初次使用畫面依目前狀態更新診斷。新增 snapshot 與命令同檔、命令過長／讀取不完整、阻塞及斷管測試。新矩陣含 10 個情境、兩個外觀、兩個語系、四種寬度，共 160 個原生元件畫面。舊表格保留當時數字。見[續作清單](PRODUCT_HANDOFF.md)，目前仍為 Experimental / Unverified。
