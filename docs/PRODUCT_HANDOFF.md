# QuotaMew 接手清單 · 2026-12-13

> 更新：App PR #2 已合併至 `287c54c`，[合併後 CI](https://github.com/YinCheng0106/QuotaMew/actions/runs/49072808767) 通過。請依[候選紀錄](V0_3_BETA_2_CANDIDATE.md)及[發行程序](RELEASE_MANIFEST.md)準備本次唯一的 ad hoc Preview 例外，另取發布核准。下文保留合併前交接與當時的散布政策。

**QUOTAMEW BETA.2 PRODUCT ACCEPTED — READY FOR MERGE APPROVAL**

[App PR #2](https://github.com/YinCheng0106/QuotaMew/pull/2) 仍為 Draft。分支 `review/beta-2-integration`，HEAD `520851985fdd952b4db38b0bb172986430d3d75c`，[Verify macOS #4](https://github.com/YinCheng0106/QuotaMew/actions/runs/49027314600) 成功。[網站 PR #2](https://github.com/YinCheng0106/QuotaMew-docs/pull/2) 已合併於 `6ddc9d632f10010dd157a5c700afe6d7c0553428`，無須再操作網站。開發版維持 0.3.0 (7)，未發布。

## 人工驗收已完成

[整合報告第 8 節](BETA_2_INTEGRATION_REPORT.md) 已記錄使用者確認通過的 VoiceOver 順序與數值／缺值、鍵盤焦點、窄窗捲動、設定三分頁、淺深色、自然睡眠喚醒、離線恢復與資料自然過期。另有 7 項隔離生命週期測試通過。沿用前次使用者確認看到的 Debug 通知橫幅，不重送。

使用者最終確認以下三組均通過。

- [x] 基本操作　滑鼠左右鍵、Provider Pin、Single／Overview、Remaining／Used、更新及退出。
- [x] 介面與狀態　英文與繁中、高對比、Onboarding、Activity／Insights 的等待及不可用狀態。
- [x] 快捷鍵與無障礙　⌘R、Esc、焦點返回、VoiceOver 控制項名稱與停用原因。

產品驗收已完成，下一步為另行取得合併核准。若 HEAD 變更，須重新核對差異與 CI。保留[工程紀錄](PRODUCT_COMPLETION_PROGRAM.md)與[來源決策](providers/2026-12-revalidation.md)供追溯。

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

## 獨立延後驗證（均未放行）

- Claude M2B 依上節另行授權。自然切換帳號須等待使用者自行切換，再手動刷新並核對 Activity 整批取代與停用清除。勿為驗收登入或登出。
- Intel 硬體、macOS 14 硬體、長時間 Release 剖析仍待驗證。先前隔離流程空閒 RSS 高於 50 MB，Allocations 附加失敗，短測不能證明長期表現。
- [發行程序](RELEASE_MANIFEST.md)列出身分、編號、失敗復原與套件驗證。需授權的 Developer ID、團隊與公證設定，並另取得上傳、發布與部署許可。不得覆蓋舊 tag、asset 或重用已保留的 build。完成 Developer ID 簽署、下載隔離與實際升級驗收前維持公開散布關閉。
- 不重做已否決的歷史、runway、推測週期或 Gemini 探測。僅在出現可驗證帳號與週期連續性，或正式免提示詞契約時重開研究。
