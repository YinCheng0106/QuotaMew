# QuotaMew — Road to Production 1.0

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
