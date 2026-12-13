# Release manifest v1：App 端產物驗證

此工具只準備 release metadata，不建置、封裝、改版本、上傳、推送、建立 tag
或 Release。Manifest 是每次候選 DMG 驗證後產生的發行資產，不是 source metadata，
不提交 live manifest。App runtime、Activity、quota、UI 與網站均不依賴此工具。

## 權威契約與相容性清單

網站契約位於 `YinCheng0106/quotamew-docs`。初始檢查點為 `307c976728564fb440ade813594d20e797fa1d37`，beta.2 交叉測試使用 `0ff197bbfd94c187f84990fc6c01068a7eb6313c`。

- `scripts/releases/contract.ts`：`manifestFilename`、`mergeManifest`、`githubFacts`。
- `src/lib/release-metadata.ts`：型別、平台／build／signing 驗證。
- `src/lib/semver.ts`：支援的 tag 文法，不接受 build metadata。
- `docs/release-metadata.md`：Phase 2 來源責任、Stable bootstrap 與未來流程。

以下全部是必填，沒有 optional manifest fields；所有層級的未知欄位及未知
schemaVersion 都拒絕。此為合成 fixture（build `42` 不代表下一版 build 決策）：

```json
{
  "schemaVersion": 1,
  "tag": "v0.3.0-beta.1",
  "version": "0.3.0-beta.1",
  "build": 42,
  "channel": "preview",
  "minimumMacOS": "14.0",
  "bundleID": "dev.quotapulse.app",
  "artifact": { "filename": "QuotaMew-v0.3.0-beta.1.dmg" },
  "signing": {
    "type": "apple-development",
    "codesignVerified": true,
    "notarized": false,
    "stapled": false
  }
}
```

| 檢查 | v1 規則與 App 端實作 |
| --- | --- |
| 資產名稱 | 固定 `quotamew-release-manifest.json`，最多 64 KiB |
| Schema | 整數 `1`；精確九個 root fields、單一 artifact field、四個 signing fields |
| Tag/version | tag 必須是 `v` + 完整 SemVer；version 是去掉 `v` 的完整字串 |
| SemVer | core 三個非負十進位整數，不得前導零；prerelease 是 ASCII alphanumeric/hyphen dot-separated identifiers，純數字不得前導零；不接受 `+metadata` |
| Channel | `stable` 或 `preview`；final → stable，所有合法 prerelease → preview，包括 alpha/beta/RC |
| Build | JSON 非負 safe integer ≤ 9007199254740991；不接受 Bool、字串或浮點數 |
| 平台 | minimumMacOS 字串，1–3 段十進位數字，保留 artifact 中的 `14.0` 等原始形式 |
| Bundle | 固定 `dev.quotapulse.app`，拒絕 Debug identity |
| DMG | 只有 `QuotaMew-<tag>.dmg`，取自實際輸入 basename，不重新命名 |
| Signing | enum：`unsigned`、`apple-development`、`developer-id`；其餘三欄必須 Bool；stapled 必須 notarized；unsigned 不可 claim codesignVerified/notarized |

v1 的 `unsigned` 表示沒有可驗證的簽署身分。ad hoc 完整性檢查另記在本機驗收報告，不能把 `codesignVerified` 填成 true。未帶完整性簽章的執行檔仍拒收。
App 工具與網站分別依 [SemVer](https://semver.org/) 驗證順序。兩者都拒絕 build metadata、前導零與錯誤通道，數字型預覽序號以數值比較。

Manifest 擁有 schema、release identity、build、platform、bundle ID、filename 與
signing facts。GitHub 擁有 release URL、publishedAt、draft/prerelease、DMG
download URL、byte size 與 SHA256。Manifest 不重複後者，也不含文案、release notes、
機器資訊或時間戳。網站合併後的 snapshot 可有 optional `publishedAt`，這不表示
manifest 可有該欄。v0.2.0 的 bootstrap 例外只存在網站；不補上傳歷史 manifest。

## 版本不變量

沿用 `docs/V0_2_PLAN.md` 的既有政策：beta/RC 字尾存在 Git tag 與 DMG 名稱，
packaging script 不改 Info.plist。

- Release `vX.Y.Z[-prerelease]` → manifest version `X.Y.Z[-prerelease]`。
- 實際 `CFBundleShortVersionString` 必須等於 tag 的 core `X.Y.Z`，不含 prerelease。
- 實際 `CFBundleVersion` 必須為 canonical 非負整數字串，轉成 safe integer。
  不接受 Apple 在其他產品可使用的 dotted/suffixed build；未來變更此政策需明確
  修改工具及契約測試，不能截斷或猜測。

Apple 對 [CFBundleShortVersionString](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring)
要求三段整數；網站的 release SemVer 因而與 bundle version 分別驗證，無語意衝突。
Stage 1 當時保留 source `0.2.0` / build `5`。Stage 2 已採用 app core
`0.3.0` / build `6`，完整政策與候選 gates 見
[v0.3 beta 準備紀錄](V0_3_BETA_PREPARATION.md)。該版已於 2026-10-04 發行。beta.2 已發布，build 7 已使用。

## Beta.2 發布紀錄

2026-12-13 已發布 [v0.3.0-beta.2 Preview](https://github.com/YinCheng0106/QuotaMew/releases/tag/v0.3.0-beta.2)，來源 `5a36b5b6a9bc355e45defcb1a6f1b2d49f4699dc`，App 0.3.0 (7)，僅 arm64。Stable 維持 v0.2.0 (5)。

- [工程與人工驗收](BETA_2_INTEGRATION_REPORT.md)已完成，通知證據限隔離 Debug。
- 已從公開網址下載 DMG、manifest v1 與校驗檔，逐位元組比對凍結檔並核對 GitHub 摘要。DMG 共 3,159,343 位元組，SHA-256 為 `07fb255ae59aed2b3a9542180b8ace57441efdd8aa31c8033592a9a1071a28aa`。分類為 `unsigned`，ad hoc 僅檢查完整性，無法驗證發布者身分，未公證且無隨附票證。[網站同步](https://github.com/YinCheng0106/QuotaMew-docs/pull/4)後已核對英、繁中正式下載頁。
- 下載隔離後的首次啟動、安裝與升級仍延後。macOS 14 實機與長時間 Release 剖析尚未完成，閒置記憶體 50 MB 目標仍未達成。此版不支援 Intel。Claude 維持 Experimental / Unverified，未驗證實際訂閱帳號。
- 新候選的版本與 build 必須同時遞增。僅允許以原 tag、build 和 DMG SHA-256 重驗兩個歷史預覽版。beta.1 的舊套件不含 helper，beta.2 仍須明示 ad hoc 旗標並驗證 helper。CI 可比對同版號的本機建置，不能據此重新封裝。

## CLI 與 exact-artifact flow

需現有開發環境的 Python 3.9+ 與 Xcode Apple CLI tools；僅使用 Python 標準函式庫，
沒有新增 app runtime 或套件依賴。

```sh
python3 script/release_manifest.py \
  --tag v0.3.0-beta.1 --channel preview \
  --dmg /path/to/QuotaMew-v0.3.0-beta.1.dmg \
  --output /path/to/quotamew-release-manifest.json

python3 script/release_manifest.py \
  --tag v0.3.0-beta.1 --channel preview \
  --dmg /path/to/QuotaMew-v0.3.0-beta.1.dmg --dry-run
```

以上為歷史重驗範例，僅接受已發布 beta.1 的確切雜湊與 build。請在空白驗證目錄操作，勿寫入發行目錄。`--dry-run` 與 `--output`
互斥；前者仍執行全部檢查，只印出 sanitized candidate JSON，不寫檔。

1. 驗證 tag/channel/basename、候選為存在的 regular file（非 symlink）。
2. `hdiutil verify -nocache`：不寫 checksum cache xattr。唯讀 attach 加上
   `-noverify`，因為已獨立驗證，避免預設 verification cache 修改輸入。
3. 唯讀、隱藏且不自動開啟的私人暫存 mountpoint；root 必須有唯一
   `QuotaMew.app` 與指向 `/Applications` 的 shortcut。僅容許既有 packaging 的
   Finder/system metadata；其他 app/root items、nested 同名 app、symlink app 都拒絕。
   Layout traversal 限制 10000 entries。
4. 從該 app 的有界 Info.plist 讀取 `CFBundleShortVersionString`、`CFBundleVersion`、
   `CFBundleIdentifier`、`LSMinimumSystemVersion`。拒絕 symlink metadata/Contents。
5. 檢查簽章及 ticket，產生 candidate 並驗證 v1。
6. `finally` detach；一般 detach 失敗時嘗試 force detach。SIGINT/SIGTERM 會引發
   sanitized failure 並執行 cleanup；SIGKILL/系統崩潰不可能保證 cleanup。
   detach 仍失敗時不刪除掛載內容，保留 mountpoint 並失敗，需人工 detach。
7. 比對輸入檔案 device/inode/size/mtime/ctime，拒絕檢查期間被更換或修改的候選。
   所有 cleanup 成功後才允許寫 output。

每個 Apple subprocess timeout 30 秒、combined output 最多 64 KiB，有界暫存擷取，
終止/reap child process group。只讀取必要 signing coarse facts，不輸出 command
diagnostics、Authority 個人名稱、email、帳號、憑證、主機或路徑。不要在此流程
並行修改、staple 或重新封裝候選。

## Signing evidence policy

所有候選均須通過 `codesign --verify --deep --strict`。憑證路徑另以 `-R=anchor apple generic`
驗證 Apple trust anchor，再從有界 `codesign --display --verbose=4` 擷取 leaf
Authority 類型。Authority 是 artifact 證據，不讀 source `CODE_SIGN_IDENTITY`，
不持久化個人憑證名稱。`spctl` 不作本工具公證證據。

App 與 DMG 都執行 `xcrun stapler validate`。exit 0 是有效 ticket；exit 65
代表無可用 ticket（可含不存在或無效），不是一般性的「未公證」證明。
其他 exit、tool timeout、缺工具或未知簽章一律失敗。

| 已驗證簽章及 ticket | 產出／失敗政策 |
| --- | --- |
| Apple Development，app/DMG 均無有效 ticket | 僅供重驗已發布 beta.1 的 tag、build 與 digest，保留原始 `apple-development`、true、false、false。不得簽署新公開候選 |
| Apple Development 出現有效 ticket | 證據與 distribution model 不一致，失敗 |
| Developer ID Application，app 有有效 staple，DMG 有／無有效 ticket | `developer-id`、codesignVerified/notarized/stapled 全 true；manifest 的 signing/stapled 描述 packaged app，DMG ticket 另外驗證但不混用 |
| Developer ID Application，app 無有效 staple（即使 DMG 有） | 無法確定 installed app 的 notarization/stapling，失敗；先取得 release verification evidence 並為 exact app staple、重新封裝及驗證，再重跑 |
| ad hoc | 預設拒絕。只有下述明示 Preview 例外可用 |
| 無簽章、其他身分或完整性失敗 | 拒絕 |

### 維護者決策 · 2026-12-13

維護者未加入付費方案，本次不購買資格、不使用私鑰或建立憑證。僅准許 **v0.3.0-beta.2 arm64 Preview** 沿用 GitHub Releases 與下載式 DMG，須明示未公證及首次開啟的風險。新 Stable 與其他新候選維持 Developer ID Application、預期團隊、Hardened Runtime、時間戳記、無除錯權限、Apple 公證及有效 App staple 的要求。不能將 Preview 重新命名為 Stable。

[Xcode and Apple SDKs Agreement](https://www.apple.com/legal/sla/docs/xcode.pdf) §§2.2、2.4 允許遵守條款的 macOS 軟體在商店外散布，對開發用 provisioning profile 另有限制。[Apple 憑證用途](https://developer.apple.com/help/account/certificates/certificates-overview)將 Apple Development 列為開發測試用途，未找到可據以公開簽署本 Preview 的授權。舊版本不構成授權先例。此處的 ad hoc 是 macOS 本機完整性簽章，沒有 Apple 核准或開發者身分保證，與需註冊裝置的 Ad Hoc 方案無關。

App 與 helper 須同時符合 arm64、指定 ID、macOS 14.0、嚴格完整性驗證、無 get-task-allow、`Signature=adhoc`、`adhoc,runtime`、無團隊與 Authority。App 和 DMG 都檢查票證。兩者都需回報 65，配合此次無憑證且從未送公證的建置紀錄，v1 寫入 `unsigned`、false、false、false。不得僅靠 65 推斷公證狀態。安裝警告與 [Apple 逐件核准方式](https://support.apple.com/zh-tw/102445)見[雙語發行說明](V0_3_BETA_2_RELEASE_NOTES.md)。

封裝與重驗均須完整輸入 `--adhoc-preview`，不接受縮寫。升級檢查還需獨立選用 `--allow-previews`。工具只判斷是否可送審。此流程在登記 build 前會先唯讀掛載重驗一次，保留後不得重跑封裝或更換位元組。

建置採全新私人 DerivedData，使用 `scripts/verify-local.sh` 的 Release 指令，在同一次 `clean build` 加上 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO CLANG_ENABLE_CODE_COVERAGE=NO ENABLE_CODE_COVERAGE=NO GCC_GENERATE_DEBUGGING_SYMBOLS=NO DEBUG_INFORMATION_FORMAT=`。不要使用測試產物。App 僅允許九個預期檔案，每檔上限 16 MiB，檢查本機路徑與覆蓋率資料，複製前後及唯讀掛載時重驗。

```sh
# Historical packaging commands only. Do not recreate the published image.
./script/create-dmg.sh 0.3.0-beta.2 --adhoc-preview
python3 -B script/release_manifest.py --adhoc-preview --tag v0.3.0-beta.2 --channel preview \
  --dmg dist/QuotaMew-v0.3.0-beta.2.dmg --output dist/quotamew-release-manifest.json
python3 -B script/release_manifest.py --adhoc-preview --tag v0.3.0-beta.2 --channel preview \
  --dmg dist/QuotaMew-v0.3.0-beta.2.dmg --verify dist/quotamew-release-manifest.json
```

不接受手動 boolean override 或不綁定 exact artifact 的 notary receipt。未來
Developer ID unstapled 流程若需支援，必須另外定義強證據驗證，不能在 v1 猜測。
此保守政策依據 Apple 的
[notarization 前提](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
與 [ticket/stapler 工作流程](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)。
這不取代 downloaded/quarantined app、Gatekeeper 或 clean-user distribution acceptance。

## Determinism、atomicity 與驗證

固定 field ordering、兩格縮排、UTF-8、恰一個 trailing newline；無 timestamp、
machine path、username、host、email 或個人簽章 identity。保留 `minimumMacOS`
原始 artifact 值。相同 identity 與 artifact facts → byte-identical JSON。
先完整驗證，再在 output 同目錄建立 exclusive temporary file、flush/fsync、
再以 `os.link` 獨佔建立，清除 temporary file。既有檔案只接受完全相同的內容，異值或建立失敗時保留原檔。
Output 必須使用固定 manifest basename，不接受 output symlink。

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s script/tests -v

# Optional：用現有 Bun 直接讀取網站 parser；不寫網站，不呼叫網路。
QUOTAMEW_WEBSITE_REPO=/path/to/quotapulse-docs \
  BUN_BINARY=/path/to/bun PYTHONDONTWRITEBYTECODE=1 \
  python3 -m unittest discover -s script/tests -v
```

獨立 app-side contract 測試不依賴網站 checkout。Optional harness 直接執行
該 checkout 的 `mergeManifest`/`githubFacts`，使用生成的 beta/RC/stable/
Developer ID 合成 metadata 與合成 GitHub facts；包含 malformed/unknown fields
拒絕測試。未提供 checkout 時只 skip 該交叉測試，不影響 generator runtime。
網站 schema 升級時需刻意更新 App 端契約與測試；不得自動忽略 drift。

## 未來 release pipeline 接點

目前只有 packaging script，沒有 release-preparation/upload CI。
保留既有 `script/create-dmg.sh` 行為，以明確 invocation 作為未來必要 gate：

1. Stage 2 決定並檢查 source version/build 與 channel policy；再 clean Release build。
2. 將已驗證 app 放入 `release/v<release-version>/QuotaMew.app`。
3. 需要 Developer ID 時先簽章、公證、staple app，再 packaging；不在唯讀檢查中修補。
4. `./script/create-dmg.sh <release-version>`；如需 DMG staple，先完成它。
5. 對最終 `dist/QuotaMew-v<release-version>.dmg` 執行 generator dry-run，再生成
   `dist/quotamew-release-manifest.json`。從這一步之後不能再更改 candidate。
6. 完成獨立 candidate/distribution acceptance；未來取得發佈授權後，同一 Release
   上傳唯一 DMG 與唯一 manifest，並確認 GitHub asset SHA256。
7. 網站 Phase 2 將 GitHub facts 與 manifest 合併，在 review PR 驗證後更新
   checked-in snapshots；App 端不寫網站、不觸發部署。

本 Stage 1 不改 README、changelog、版本設定或歷史 release checklist。

## Stage 1 本機驗證紀錄（2026-10-04）

- 起始 app `main` / `origin/main` 都是
  `4e0b2c50931b6904ed66c64641279cf7256ac95d`，乾淨、ahead/behind 0/0。
- 工具測試 15 passed，含直接執行網站 v1 parser 的 optional cross-check；
  合成 future beta、RC、stable、Developer ID accepted，conflicts/unknown schema
  與欄位 rejected。合成 build `42` 不代表下一版 build。
- 既有 `BrandingRegressionTests`：3 passed。未修改 runtime，未重跑 live provider、
  全套 deterministic XCTest、UI 或效能量測。
- Clean Release build passed；唯一 warning 為沒有 AppIntents.framework 的 metadata
  extraction skipped。Built app 的產品版本 `0.2.0`、build `5`、bundle ID
  `dev.quotapulse.app`、minimum macOS `14.0`，實際 Apple Development 簽章 extractor passed。
- 既有 RC.2 DMG bytes 的 SHA256
  `6e4e11d5fb033943a38ed418415d2886771d9138a38efdddf808c29de8e66230`
  與 read-only GitHub `v0.2.0` 的唯一 DMG asset digest 相同，size 2663814。
  在 repository 外以 Stable basename 的暫存副本執行完整檢查。
- 歷史副本 `hdiutil verify`、唯讀 mount、layout、bundle metadata、codesign、
  trust anchor、stapler、detach 及網站 parser 全通過。Derived version/build/bundle/
  platform 是 `0.2.0` / `5` / `dev.quotapulse.app` / `14.0`；signing 為
  apple-development / verified true / notarized false / stapled false。
- 連續兩次生成 byte-identical；privacy scan 通過；錯誤 filename、損壞 DMG 與
  mock link/fsync 失敗保留既有 output；測試 interruption 與 detach retry cleanup。
  真實候選 bytes SHA256 未變，沒有遺留工具 mount。
- 歷史 manifest 僅存於 repository 外測試暫存位置；沒有 live manifest 提交或上傳。
  沒有 v0.3 beta DMG、版本/build bump、push、tag、Release mutation 或網站改動。
- 下一階段：審查本機 tooling commit，決定 v0.3 release core、build number 與
  distribution policy，才開始版本準備與候選建置。

## 新候選與故障復原（2026-12）

本次 `v0.3.0-beta.2`，bundle core `0.3.0`、build `7`。封裝前核對可取得的發行紀錄，衝突時停止。見[候選紀錄](V0_3_BETA_2_CANDIDATE.md)。下列為一般流程，已發布的 Preview 僅可依上節使用 --verify 重驗。

本機封裝在同一個 dist 目錄以非阻塞獨佔鎖核對保留檔並建立新紀錄。已有同號或更高編號，或保留檔名異常，均拒絕建立。公開 checksum 與保留紀錄採獨立 inode。驗證簽章時保留整體 strict 驗證，另以每個 Mach-O 架構分別擷取識別碼、團隊及類別證據，Developer ID 還須逐一確認 runtime 與 timestamp。簽署或公證門檻沒有放寬。

1. 比對 [GitHub Releases](https://docs.github.com/en/rest/releases/releases)、網站快照、所有未發布候選及本機 `dist/.quotamew-build-*.sha256`。選定嚴格較高且未用的 build。新工作環境若遺失本機紀錄須先復核其他發行機的候選清單。發布後一併推進 `LAST_TAG`、`LAST_BUILD`、`LAST_DIGEST` 和版本測試。本機排重無法替代跨機發行紀錄。
2. 用 `python3 -B script/check_builds.py <Debug.app路徑> <Release.app路徑>` 檢查兩份實際名為 QuotaMew.app 的產品、選單列屬性、ID、版本、執行權、主程式與 helper 每個 slice 的架構和 macOS 14.0 最低版本。允許 ad hoc 僅供本機完整性測試。獨立核對授權團隊後，透過該次程序的 `QUOTAMEW_EXPECTED_TEAM_ID` 提供預期 Team ID，禁止從待驗證檔案推導。
3. 正式散布需 Developer ID Application、授權的公證設定與明確上傳許可。依 [Apple 公證程序](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)與[自訂流程](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)先簽 helper（`dev.quotapulse.claude-bridge`）再簽 App（`dev.quotapulse.app`）。兩者都要 hardened runtime、可信 timestamp、無 get-task-allow。以 ditto 封存 App，經授權才以 `xcrun notarytool submit <zip> --keychain-profile <已核准設定> --wait` 送驗，取得 Accepted 後執行 `xcrun stapler staple <app>` 與 `validate`。不要把金鑰或完整紀錄寫進報告。
4. 只使用新目錄 `release/v<版本>/QuotaMew.app`。執行 `./script/create-dmg.sh <版本>`（不含 v），在私人資料夾複製與重驗，再產生 UDZO 映像和 SHA-256。包裝不操作 Finder、不移除共用路徑、不覆寫既有檔。打包前後均檢查簽章，Apple Development 僅供受限測試。簡化後不自動設定 Finder 圖示座標。任一保留檔已建立就視為該 build 已使用，即使只留下校驗檔也不得覆蓋或重試同號。
5. 工具輸出為本機準備檔。若要另外簽署或 staple 外層 DMG，需在定案前完成，並於新目錄保留最終檔與重新計算的校驗碼，勿將不同位元組當成同一散布候選。已定案的檔案有更動就升 build 重新走完整流程。用 `--output` 產生最終 manifest，改為 `--verify <manifest 路徑>` 重驗同一份 DMG、標準 JSON 位元組及相鄰的 `.dmg.sha256`（兩個空白、檔名、換行）。DMG 上限 512 MiB，metadata 64 KiB。摘要不是簽章。若簽章、公證或卸載失敗，停止散布，核對私人 mountpoint 後只卸載本次磁碟，保留失敗證據，不改歷史資產。
6. 可附加 `--upgrade-from v0.2.0 5 14.0` 及明示的 `--allow-previews`。使用完整已安裝 tag、build 及 macOS 版本。省略預覽選項時只接受 stable，不從 bundle core 推斷通道。exit 0 代表通過工具檢查、2 表示不符合升級條件、1 為驗證失敗。此為離線工具，App 不連線檢查或自動安裝。仍須獨立驗證 Gatekeeper、下載隔離、升級後偏好設定與 helper，以及 Intel／macOS 14 實機。
7. 在授權的未來發布後才做網站同步。先以 `bun run release:sync --check` 核對 GitHub asset digest、大小、通道與已發布 build，再審閱 stable.json 和 preview.ts。任一來源不符時保留已知快照，禁止自動回退、強推或部署。網站快照跨兩檔更新並非一個檔案系統交易，中斷後應重跑唯讀核對並逐檔檢查。
