# Romacs 專案 runtime 的效能、可追溯性與知識沉澱

日期 2027-01-02

## 研究問題與建議

當多個專案在同一個 Lisp editor 裡累積查詢、函式、工作計畫與 evidence，哪些能力值得由 Romacs 統一提供，哪些經驗值得留在專案裡？

**先做可解釋的重用，再做可重跑的專案交接。** 第一個切入點是 `project-files` 的驗新成本。第二個是讓一份交接能帶著規則版本、已查證結果與下一個待查問題離開原 session。用同一個實際工作流程驗證這兩件事，之後才決定是否擴充索引、跨程序儲存或整體快照。

## Romacs 現況

這是單一 Windows editor、單一時間點的觀察。當時公開 registry 有 5 個 report，記憶體內有 2 個已發布 object、2 筆專案 report cache、3 份邏輯契約、1 個 world、2 筆弱參照操作索引、95 筆 metadata events、1,089 筆 activity。兩個事件環上限為 1,024 與 2,048。這些是不同單位的全 editor 計數。本次查詢未取得歸屬到特定代理的 project session，因此 `my/skill-index` 回傳空值，無法據此判斷某個專案沒有已登錄操作。

[報表與物件](../../../lisp/agent-runtime.el#L7) · [專案歸屬與操作索引](../../../lisp/agent-runtime-work.el#L33) · [activity 記錄](../../../lisp/agent-runtime-work.el#L243)

| 已有機制 | 對下一步的意義 |
| --- | --- |
| Runtime tree 有 project、agent、session、model、turn 的導覽，以及活動、宣告、呼叫與 coverage 診斷 | 可以沿著同一棵樹呈現重用理由和瓶頸。歷史頁有上限，語法掃描會包含未執行分支，呼叫紀錄通常沒有輸入和結果。 |
| `project-files` 每次遞迴掃可見檔案、檔案 metadata 和 visiting buffer tick，再比對 revision。 `project-git` 每次執行 Git 身分查詢和 porcelain status | 命中主要省下重建已排序名稱或重新解析 status。可以先重用單次快照完成的多個投影，例如同時取得 docs、tests、build 設定的篩選結果。原本的 `runtime-batch` 逐筆呼叫 report，逐筆驗新。 |
| `my/project-read` 優先使用 visiting buffer，回傳來源和內容指紋。 `my/project-check` 跑磁碟內容，回報未儲存檔案及程序結果 | 交接和驗證應標示看到的是 buffer 或 disk。外部檢查還要另外綁定執行前後的相關輸入與工具版本，才適合拿來確認某個 generation。 |
| 邏輯 world 有 evidence、goal、source revision、lease 及 publication。 `logic-advance` 會讓舊 lease／publication 失效。局部更新依宣告順序掃描 claim，只重算受影響的節點 | 已有可採用的失效語意。先測量全掃成本，若要剪枝，等價判斷必須涵蓋使用者可見的來源與 evidence，包含真值相同但證據已換的情況。 |
| `logic-save` 可明確保存歷史 JSON。 `logic-archive` 讀取歷史資料。Runtime handle 有 editor ID 與 generation | 跨重啟可保留來源與歷史責任，當前結論要重驗。共用 editor 的 handle 是協作中的有效性檢查，強隔離需另有 host／程序邊界。 |

[Tree 診斷](../../../lisp/agent-runtime-tree.el#L804) · [Tree 覆蓋範圍](../../../docs/tractatus-runtime/EMACS_UI_DESIGN.md#L124) · [快照與驗新](../../../lisp/agent-project.el#L46) · [批次操作](../../../lisp/agent-runtime.el#L135) · [Buffer 與磁碟來源](../../../lisp/agent-project.el#L263) · [Claim 更新](../../../lisp/agent-logic.el#L257) · [Generation 與重用](../../../lisp/agent-logic.el#L346) · [歷史歸檔](../../../lisp/agent-logic.el#L454) · [既有 Roadmap](../../../docs/tractatus-runtime/IMPLEMENTATION_ROADMAP.md#L21)

### OpenRush 實測

用既有 `my/project-measure` 對同一個 OpenRush worktree 配對量測。每組以暫時的空 runtime cache 起跑，第二次呼叫帶第一次的 handle。三組都驗證 revision、handle、size 及回傳值一致。每組是 runtime cache 第一次建立與重複命中，作業系統的磁碟快取沒有清空。

| Report | 索引或摘要數 | 建立 | 重複命中 | 建立／命中輸出 |
| --- | ---: | ---: | ---: | ---: |
| `project-files` 第 1 組 | 901 | 3,907 ms | 2,814 ms | 258／256 bytes |
| `project-files` 第 2 組 | 901 | 2,632 ms | 1,970 ms | 258／256 bytes |
| `project-git` 第 1 組 | 1 | 171 ms | 149 ms | 385／383 bytes |

檔案量測使用 limit 0，只比較索引、驗新與極小回傳值。兩次重複命中仍花首次 72%／75% 的時間。每次全掃由程式路徑確認，個別操作的時間占比仍待分段量測。原先把多組配對塞在同一次 eval，超過 8.5 秒預算，改用短批次完成表內樣本。採用既有 `my/logic-eval` 核對「配對可比且兩次重複檔案查詢皆超過一秒、也超過首次一半」這個選題條件。樣本用來安排調查順序。還不足以估計穩定的加速幅度、模型 token、工作完成率或其他專案的表現。

[既有測量入口](../../../lisp/agent-project.el#L174) · [既有配對實驗設計](../../../docs/tractatus-runtime/TEST_PLAN.md#L140)

## 外部系統怎麼做

| 系統 | 已有做法 | Romacs 可以借什麼 |
| --- | --- | --- |
| Interlisp／Medley | Masterscope 維護程式分析資料庫，可查呼叫與引用。File Manager 管理活定義到原始碼檔案的關係。 | 每個重複出現的操作能反查定義、呼叫者、owner 與來源。要長久保留的活定義有明確落檔位置。 [Interlisp Reference Manual](https://interlisp.org/documentation/IRM.pdf#page=18) |
| Common Lisp 與 SLIME／LispWorks | 從 live object 進 Inspector、Debugger、原始碼。工具可提供適合物件的視圖。 | claim、report、failure 都能按進去看該類物件最重要的資訊。從結果走回來源、版本、重試入口。 [SLIME Inspector](https://slime.common-lisp.dev/doc/html/Inspector.html) · [LispWorks IDE](https://www.lispworks.com/products/ide.html) |
| SBCL、GNU Emacs | SBCL 提供取樣 profiler 與 core image。GNU Emacs 有 CPU／記憶體 profiler，portable dump 是相容執行檔的啟動快照。 | 先把 editor CPU／配置成本與 I/O、工具、provider 等待分開量。若之後量到重啟成本，才考慮預載穩定、可重建的資料。 [SBCL 手冊](https://www.sbcl.org/manual/index.html) · [GNU Emacs Lisp 手冊](https://www.gnu.org/s/emacs/manual/pdf/elisp.pdf#page=409) · [Portable dumper](https://www.gnu.org/s/emacs/manual/pdf/elisp.pdf#page=1433) |
| Common Lisp ASDF、Racket | ASDF 定義 operation、component、相依與完成條件。明確執行 `test-op` 預設會重跑。Racket 的 `raco make` 以 `.dep` 記錄依賴和來源指紋，Macro Stepper 可檢視展開。 | 各操作自己宣告輸入和重用條件。固定資料的純投影、明確要求重跑的驗證和外部動作各有自己的有效期。DSL 新增語法時同時讓宣告可檢查。 [ASDF Operations](https://asdf.common-lisp.dev/asdf/Operations.html) · [ASDF test-op](https://asdf.common-lisp.dev/asdf/Predefined-operations-of-ASDF.html) · [Racket dep](https://docs.racket-lang.org/raco/Dependency_Files.html) · [Macro Debugger](https://docs.racket-lang.org/macro-debugger/index.html) |
| Clojure REPL、tools.namespace、Babashka | `dev` namespace 放常用專案操作。 `refresh` 依相依順序重載。應用元件另有啟停生命週期。Babashka tasks 有顯式相依，可並行獨立工作。 | 替專案定義少量可重跑檢查。重算與程序生命週期各有入口。確有相依的外部檢查依序跑，獨立且資源相容的工作才並行。 [Clojure REPL 指南](https://clojure.org/guides/repl/enhancing_your_repl_workflow) · [tools.namespace](https://github.com/clojure/tools.namespace/blob/master/README.md) · [Babashka Book](https://book.babashka.org/index.html) |
| Clojure Clerk、re-frame | Clerk 依 Var 的相依圖重算，有 `no-cache` 出口和專用 viewer。re-frame 的訂閱按需要建立，輸出相等時停止往下傳播。 | 最接近 Romacs 的參照。按需算 project slices，只有影響相關投影的資料變動才重算。相等判斷依投影用途決定，例如稽核視圖要保留來源異動。 [Book of Clerk](https://book.clerk.vision/) · [re-frame 訂閱](https://day8.github.io/re-frame/subscriptions/) |
| Datomic、Guix／Guile | Datomic 可拿特定時間點的 database value 查詢歷史。Guix time-machine 可用 channel description 或 commit 選定工具版本。 | 查「當時知道什麼」時標明事件使用的快照。要「現在可用」時重新核對工作樹、外部資料版本、政策及環境。先用現有歸檔，跨程序要寫入時才評估交易型儲存。 [Datomic filters](https://docs.datomic.com/reference/filters.html) · [Guix 手冊](https://guix.gnu.org/manual/en/guix.pdf#page=71) |
| Org Babel、Clojure spec、Glamorous Toolkit | Org 讓報告和程式可共同保存，提供以明確輸入為基礎的選擇性快取。Spec 支援生成範例與屬性測試。Smalltalk 的 Glamorous Toolkit 用可回傳物件的測試範例與專用視圖記錄設計知識。 | 一條重要規則最好有理由、正例、邊界／反例、可呼叫的檢查，以及可直接打開的結果。 [Org Babel](https://orgmode.org/manual/Evaluating-Code-Blocks.html) · [Clojure spec](https://clojure.org/guides/spec) · [Glamorous Toolkit](https://book.gtoolkit.com/rules-for-moldable-development-for-glamoro-3bpjoc3wh9imftaigkvwdrvxy) |

## 可以沉澱的四種資產

1. **專案操作手冊。** 短的 Markdown 提供導航與入口。個人 checkout 特有的 helper 放在本機 `.romacs/`，由人檢視後明確載入。需要團隊共享的規則、測試與操作依各自 repo 規範入版控。可重複執行的操作標明 owner、輸入輸出、必要工具與副作用。
2. **規則、樣本與反例。** 例如「哪些 evidence 足以進 UAT」變成版本化的 goal 和檢查，附一筆通過結果，再附一筆來源改變或輸入缺漏時必須重新驗證的樣本。核心 domain 規則跟著各 repo 走，共用 runtime 負責註冊、檢查與展示。
3. **可以接手的任務快照。** 新 session 先看到目標、worktree／輸入版本、已確認結果的來源、未解項與下個安全動作。進一步調閱原資料由該專案決定。生效的 lease、process、buffer 及 closure 由當前 editor 重建，長期歸檔保存輸入和結果所需的最小引用。
4. **跨專案的工作模式。** 從活動記錄找反覆出現的查詢、失敗與交接成本。經人審核後，才把具備 owner、可重跑範例和失效條件的通用模式放進共用技能。先用重要操作、成功次數、失敗原因與付出的成本支持升級。缺失的 coverage 要一起呈現。

## 建議順序與驗收方式

| 優先順序 | 做法 | 驗收 |
| --- | --- | --- |
| 1. 一次驗新，多個投影 | 為一條常用流程拆出 probe、重建、投影、序列化及呼叫往返。在同一同步請求內對 OpenRush 的同一快照做 docs、tests、build 設定等投影。Runtime tree 顯示 operation、revision 與命中／重跑原因。 | 同快照逐欄等價，修改、刪檔、未存 buffer、branch／worktree 切換及重新啟動的行為符合宣告。用一個其他專案重複量，報首次／重複時間分布和 coverage。若分段量測確認驗新仍主導，再比較按目錄或版本拆分索引、檔案事件提示與必要時全掃。 |
| 2. 跑通一條 evidence 交接 | 選一條已有規格、明確受審證據的流程，例如 OpenRush 的 UAT 入口。備齊 source、policy、test command 與工具版本。完成外部檢查時再核對 revision。下一個 session 用目前來源驗證短 handoff，逐項展開。 | 原輸入下，新 session 得到等價決策。執行中改了輸入、取消或逾時，舊結果不能確認新版。重試及缺件能看出原因。對照組使用一般交接，做同模型同檢查的配對。 |
| 3. 按用途保留及發現知識 | 在現有 tree 加入最常問的三種查詢：「這個結果為何仍有效」「哪項輸入讓它失效」「哪個步驟值得固化」。兩個專案用過之後審核可共用的部分，保存審核過的契約、樣本和歷史引用。 | 新 session 可重跑、可找到來源。跨 worktree 的 cache 不混用。跨重啟有明確 revalidation。用實際重複需求決定是否增加 durable index、跨 editor store 或 bootstrap image。 |

後續比較用同一模型與推理設定、同一版本、同一驗收。交錯或隨機排列兩組，記錄總時間、首次到可驗證答案的時間、重跑次數、probe 時間、tool 呼叫與 bytes、每個參與 session 的 provider token 欄位。先要求判定一致、來源版本正確，再看時間與成本。檔案系統事件若只用來提示失效，漏失、watcher 溢出和重啟都要有重新驗證路徑。業務需要覆核的檢查維持明確的重新執行入口。

## 還待驗證

- 實際工作中，哪些 query family 重複最頻繁、哪個階段吃掉最多時間，以及短 handoff 是否減少 provider 使用量。
- 磁碟索引能在多少專案沿用同一策略。大型 repo、生成檔、遠端路徑及外部資料的 freshness 條件可能不同。
- 跨 editor／跨工作日的交接需求是否頻繁到值得建立共用儲存。現階段已有歷史 JSON、短引用與可重跑操作可供試驗。
